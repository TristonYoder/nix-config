# Logs (30 days). Loki listens on loopback; other hosts push through Caddy on port 3110, over the
# tailnet, and can do nothing but push.

{ config, lib, ... }:

with lib;

let
  cfg = config.modules.services.infrastructure.observability;
  dir = config.services.loki.dataDir;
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
          ingestion_rate_mb = 4;
          ingestion_burst_size_mb = 8;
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
      extraConfig = ''
        @push {
          remote_ip 100.64.0.0/10 fd7a:115c:a1e0::/48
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
    networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 3110 ];
  };
}
