# Metrics (1 year) and alerts to Slack. Listens on loopback only.

{ config, lib, ... }:

with lib;

let
  cfg = config.modules.services.infrastructure.observability;
  status = config.modules.services.infrastructure.stillframeStatus;

  # One Slack receiver. Each incident is posted once, and once more when it resolves.
  slack = name: channel: mention: {
    inherit name;
    slack_configs = [({
      api_url = "https://slack.com/api/chat.postMessage";
      inherit channel;
      send_resolved = true;
      http_config.authorization.credentials = "$SLACK_TOKEN";
      title = ''{{ if eq .Status "firing" }}Alert{{ else }}Resolved{{ end }}: {{ .CommonLabels.alertname }}'';
      text = ''{{ range .Alerts }}{{ .Annotations.summary }}{{ "\n" }}{{ end }}'';
    } // optionalAttrs mention {
      message_text = ''{{ if eq .Status "firing" }}<!channel>{{ end }}'';
    })];
  };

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
      ++ optional cfg.has.grafana (local "grafana" cfg.grafana.port)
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
        # SLACK_TOKEN and SLACK_CHANNEL, filled into the configuration at start.
        environmentFile = config.age.secrets.observability-slack-env.path;
        # One instance: no cluster port. What was sent is remembered for a year, so an open
        # incident is not posted again.
        extraFlags = [ "--cluster.listen-address=" "--data.retention=8760h" ];
        configuration = {
          # severity="critical" (rules.yml) needs a person; the rest are notices.
          route = {
            receiver = "notices";
            group_by = [ "alertname" "host" ];
            group_wait = "1m";
            group_interval = "10m";
            repeat_interval = "8760h";
            routes = [{
              matchers = [ ''severity="critical"'' ];
              receiver = "alerts";
              # One message per incident: nothing already said is listed again.
              group_by = [ "..." ];
            }];
          };
          # A host that is down explains its other alerts, and a failed unit its not running.
          inhibit_rules = [
            {
              source_matchers = [ ''alertname="HostDown"'' ];
              target_matchers = [ ''alertname!="HostDown"'' ];
              equal = [ "host" ];
            }
            {
              source_matchers = [ ''alertname="UnitFailed"'' ];
              target_matchers = [ ''alertname=~"ServiceNotRunning|ReplicationNotRunning|UnitRestarting"'' ];
              equal = [ "host" "name" ];
            }
          ];
          receivers = [
            (slack "notices" "$SLACK_CHANNEL" false)
            (if cfg.has.slackAlerts then slack "alerts" "$SLACK_ALERTS_CHANNEL" true
             else slack "alerts" "$SLACK_CHANNEL" false)
          ];
        };
      };
    };

    systemd.services.prometheus.serviceConfig = {
      MemoryMax = "1G";
      CPUQuota = "100%";
    };

    systemd.services.alertmanager = mkIf cfg.has.slack {
      serviceConfig.MemoryMax = "128M";
      # SLACK_ALERTS_CHANNEL, read next to environmentFile.
      serviceConfig.EnvironmentFile = optional cfg.has.slackAlerts
        config.age.secrets.observability-slack-alerts-env.path;
    };
  };
}
