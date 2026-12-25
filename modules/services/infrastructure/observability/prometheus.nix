# Metrics (1 year) and alerts to Slack. Listens on loopback only.

{ config, lib, ... }:

with lib;

let
  cfg = config.modules.services.infrastructure.observability;
  status = config.modules.services.infrastructure.stillframeStatus;

  local = job: port: {
    job_name = job;
    static_configs = [{ targets = [ "127.0.0.1:${toString port}" ]; labels.host = "david"; }];
  };
in
{
  config = mkIf cfg.enable {
    services.prometheus = {
      enable = true;
      listenAddress = "127.0.0.1";
      port = 9090;
      retentionTime = "1y";
      # The disk bound: oldest blocks go first if a year would not fit.
      extraFlags = [ "--storage.tsdb.retention.size=20GB" ];
      # The targets secret exists only on the running host.
      checkConfig = "syntax-only";
      globalConfig = {
        scrape_interval = "60s";
        evaluation_interval = "60s";
      };
      ruleFiles = [ ./rules.yml ];

      scrapeConfigs = [
        (local "node" 9100)
        (local "prometheus" 9090)
        (local "alertmanager" 9093)
        (local "loki" 3100)
        (local "caddy" 2019)
        (local "cloudflared" 20241)
      ]
      ++ optional cfg.has.grafana (local "grafana" 3030)
      ++ optional status.enable (local "stillframe-status" status.port)
      # Other hosts over the tailnet. Their addresses stay out of this public repo: each entry of
      # the secret names its own job and host labels (see README.md).
      ++ optional cfg.has.targets {
        job_name = "remote";
        file_sd_configs = [{ files = [ config.age.secrets."observability-targets.json".path ]; }];
      };

      alertmanagers = optional cfg.has.slack {
        static_configs = [{ targets = [ "127.0.0.1:9093" ]; }];
      };

      alertmanager = mkIf cfg.has.slack {
        enable = true;
        listenAddress = "127.0.0.1";
        port = 9093;
        # One instance: no cluster port.
        extraFlags = [ "--cluster.listen-address=" ];
        configuration = {
          route = {
            receiver = "slack";
            group_by = [ "alertname" "host" ];
            group_wait = "1m";
            group_interval = "10m";
            repeat_interval = "12h";
          };
          # A host that is down explains its other alerts.
          inhibit_rules = [{
            source_matchers = [ ''alertname="HostDown"'' ];
            target_matchers = [ ''alertname!="HostDown"'' ];
            equal = [ "host" ];
          }];
          receivers = [{
            name = "slack";
            slack_configs = [{
              api_url = "https://slack.com/api/chat.postMessage";
              channel = "#stillframe-infra";
              send_resolved = true;
              http_config.authorization.credentials_file =
                "/run/credentials/alertmanager.service/slack-token";
              title = ''{{ if eq .Status "firing" }}Alert{{ else }}Resolved{{ end }}: {{ .CommonLabels.alertname }}'';
              text = ''{{ range .Alerts }}{{ .Annotations.summary }}{{ "\n" }}{{ end }}'';
            }];
          }];
        };
      };
    };

    systemd.services.prometheus.serviceConfig = {
      MemoryMax = "1G";
      CPUQuota = "100%";
    };

    systemd.services.alertmanager = mkIf cfg.has.slack {
      serviceConfig = {
        LoadCredential = [ "slack-token:${config.age.secrets.observability-slack-token.path}" ];
        MemoryMax = "128M";
      };
    };
  };
}
