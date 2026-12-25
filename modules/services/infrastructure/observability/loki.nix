# Logs (30 days). Loki listens on loopback, for the services that use it. Other hosts push through
# Caddy on port 3110: only the addresses in the scrape targets, and they can do nothing but push.

{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.modules.services.infrastructure.observability;
  dir = config.services.loki.dataDir;

  # Loki has no passwords, so the firewall says which local users may talk to it.
  users = [ "root" "loki" "caddy" "prometheus" ] ++ optional cfg.has.grafana "grafana";
  jump = "OUTPUT -o lo -p tcp -m multiport --dports 3100,9096 -j observability-loki";

  # The push allow list is the hosts Prometheus scrapes, so their addresses are written once.
  pushAllow = pkgs.writeShellScript "loki-push-allow" ''
    set -eu
    umask 022
    list=$(${lib.getExe pkgs.jq} -r '[.[] | select(.labels.job == "node") | .targets[]
      | sub(":[0-9]+$"; "") | select(test("^[0-9]+([.][0-9]+){3}$"))] | join(" ")' ${config.age.secrets."observability-targets.json".path})
    [ -z "$list" ] || echo "LOKI_PUSH_ALLOW=$list" > /run/loki-push/allow.env
  '';
  diskUse = pkgs.writeShellScript "loki-disk-use" ''
    set -eu
    file=/var/lib/node-exporter-textfile/loki.prom
    bytes=$(${pkgs.coreutils}/bin/du -sb ${dir} | ${pkgs.coreutils}/bin/cut -f1)
    echo "loki_data_bytes $bytes" > "$file.tmp"
    ${pkgs.coreutils}/bin/chmod 0644 "$file.tmp"
    ${pkgs.coreutils}/bin/mv "$file.tmp" "$file"
  '';
in
{
  config = mkIf cfg.enable {
    services.loki = {
      enable = true;
      configuration = {
        auth_enabled = false;
        analytics.reporting_enabled = false;
        server = {
          http_listen_address = "127.0.0.1";
          http_listen_port = 3100;
          grpc_listen_address = "127.0.0.1";
          grpc_listen_port = 9096;
        };
        # Every part is in this one process: without these it advertises a network address,
        # where nothing listens, and queries hang.
        frontend.address = "127.0.0.1";
        common = {
          instance_addr = "127.0.0.1";
          path_prefix = dir;
          replication_factor = 1;
          ring.kvstore.store = "inmemory";
          storage.filesystem = {
            chunks_directory = "${dir}/chunks";
            rules_directory = "${dir}/rules";
          };
        };
        schema_config.configs = [{
          from = "2026-01-01";
          store = "tsdb";
          object_store = "filesystem";
          schema = "v13";
          index = { prefix = "index_"; period = "24h"; };
        }];
        limits_config = {
          retention_period = "720h";
          ingestion_rate_mb = 0.5;
          ingestion_burst_size_mb = 2;
          per_stream_rate_limit = "512KB";
          per_stream_rate_limit_burst = "2MB";
          max_global_streams_per_user = 5000;
          reject_old_samples = true;
          reject_old_samples_max_age = "168h";
        };
        compactor = {
          working_directory = "${dir}/compactor";
          retention_enabled = true;
          delete_request_store = "filesystem";
        };
      };
    };
    systemd.services.loki.serviceConfig = {
      MemoryMax = "1G";
      CPUQuota = "100%";
    };

    services.caddy.virtualHosts."http://:3110" = {
      logFormat = "output discard";
      # Nothing but this host may push until the targets secret names the others.
      extraConfig = ''
        @push {
          remote_ip {$LOKI_PUSH_ALLOW:127.0.0.1}
          method POST
          path /loki/api/v1/push
        }
        handle @push {
          reverse_proxy 127.0.0.1:3100
        }
        handle {
          respond 403
        }
      '';
    };
    systemd.services.loki-push-allow = mkIf cfg.has.targets {
      # Wanted, not required: a bad secret must not take the websites down.
      wantedBy = [ "caddy.service" ];
      before = [ "caddy.service" ];
      restartTriggers = [ ../../../../secrets/observability-targets.age ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        RuntimeDirectory = "loki-push";
        RuntimeDirectoryMode = "0755";
        ExecStart = pushAllow;
      };
    };
    systemd.services.caddy = mkIf cfg.has.targets {
      serviceConfig.EnvironmentFile = [ "-/run/loki-push/allow.env" ];
      restartTriggers = [ ../../../../secrets/observability-targets.age ];
    };

    networking.firewall.extraCommands = ''
      iptables -N observability-loki 2>/dev/null || iptables -F observability-loki
      ${concatMapStrings (user: ''
        iptables -A observability-loki -m owner --uid-owner ${user} -j RETURN
      '') users}
      iptables -A observability-loki -j REJECT
      iptables -D ${jump} 2>/dev/null || true
      iptables -I ${jump}
    '';
    networking.firewall.extraStopCommands = ''
      iptables -D ${jump} 2>/dev/null || true
      iptables -F observability-loki 2>/dev/null || true
      iptables -X observability-loki 2>/dev/null || true
    '';

    systemd.services.loki-disk-use = {
      serviceConfig = { Type = "oneshot"; ExecStart = diskUse; };
    };
    systemd.timers.loki-disk-use = {
      wantedBy = [ "timers.target" ];
      timerConfig = { OnBootSec = "5min"; OnUnitActiveSec = "15min"; };
    };
    networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 3110 ];
  };
}
