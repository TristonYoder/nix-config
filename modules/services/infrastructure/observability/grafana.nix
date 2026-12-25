# Dashboards at http://<david's tailnet name>:3030. Grafana listens on loopback; Caddy passes
# tailnet clients to it, and the port is open on the tailnet only.

{ config, lib, ... }:

with lib;

let
  cfg = config.modules.services.infrastructure.observability;
  secret = name: "$__file{${config.age.secrets.${name}.path}}";
in
{
  config = mkIf (cfg.enable && cfg.has.grafana) {
    services.grafana = {
      enable = true;
      settings = {
        server = {
          http_addr = "127.0.0.1";
          http_port = 3031;
          domain = "david";
        };
        security = {
          admin_user = "admin";
          # Read on first start only; later changes are made in Grafana.
          admin_password = secret "observability-grafana-admin-password";
          secret_key = secret "observability-grafana-secret-key";
        };
        users.allow_sign_up = false;
        analytics = {
          reporting_enabled = false;
          check_for_updates = false;
          check_for_plugin_updates = false;
        };
        dashboards.default_home_dashboard_path = "${./dashboards}/stillframe-overview.json";
      };
      provision = {
        enable = true;
        datasources.settings.datasources = [
          {
            name = "Prometheus";
            uid = "prometheus";
            type = "prometheus";
            url = "http://127.0.0.1:9090";
            isDefault = true;
            jsonData.timeInterval = "60s";
          }
          {
            name = "Loki";
            uid = "loki";
            type = "loki";
            url = "http://127.0.0.1:3100";
          }
        ];
        dashboards.settings.providers = [{
          name = "code";
          allowUiUpdates = false;
          options.path = ./dashboards;
        }];
      };
    };
    systemd.services.grafana.serviceConfig = {
      MemoryMax = "512M";
      CPUQuota = "100%";
    };
    services.caddy.virtualHosts."http://:3030" = {
      logFormat = "output discard";
      extraConfig = ''
        @tailnet remote_ip 100.64.0.0/10 fd7a:115c:a1e0::/48
        handle @tailnet {
          reverse_proxy 127.0.0.1:3031
        }
        handle {
          respond 403
        }
      '';
    };
    networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 3030 ];
  };
}
