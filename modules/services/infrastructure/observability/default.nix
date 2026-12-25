# Metrics, logs, dashboards and alerts for david and the hosts that report to it.
# Runbook: README.md in this folder.

{ config, lib, ... }:

with lib;

let
  cfg = config.modules.services.infrastructure.observability;
  secretFile = name: ../../../../secrets + "/${name}.age";
in
{
  imports = [
    ./prometheus.nix
    ./loki.nix
    ./grafana.nix
    ./status-page.nix
  ];

  options.modules.services.infrastructure.observability = {
    enable = mkEnableOption "Prometheus, Loki, Grafana and Alertmanager";

    has = mkOption {
      type = types.attrsOf types.bool;
      readOnly = true;
      internal = true;
      default = {
        targets = pathExists (secretFile "observability-targets");
        slack = pathExists (secretFile "observability-slack-token");
        grafana = pathExists (secretFile "observability-grafana-admin-password")
          && pathExists (secretFile "observability-grafana-secret-key");
      };
      description = "Which parts have their secrets.";
    };
  };

  config = mkIf cfg.enable {
    warnings =
      optional (!cfg.has.targets)
        "observability: secrets/observability-targets.age is missing (or not git-added), so only david is scraped."
      ++ optional (!cfg.has.slack)
        "observability: secrets/observability-slack-token.age is missing, so alerts are not sent."
      ++ optional (!cfg.has.grafana)
        "observability: the Grafana secrets are missing, so Grafana is off.";

    # This host's own metrics, for Prometheus next to it.
    services.prometheus.exporters.node = {
      enable = true;
      listenAddress = "127.0.0.1";
      port = 9100;
      enabledCollectors = [ "systemd" ];
    };
    systemd.services.prometheus-node-exporter.serviceConfig.MemoryMax = "128M";
  };
}
