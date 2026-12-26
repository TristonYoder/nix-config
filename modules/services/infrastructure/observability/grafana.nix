# Dashboards at https://grafana.<domain>, internal and tailnet only. Sign-in through Pocket ID;
# the local admin is the fallback.

{ config, lib, ... }:

with lib;

let
  obs = config.modules.services.infrastructure.observability;
  cfg = obs.grafana;
  oidc = obs.has.grafanaOidc;
  file = path: "$__file{${path}}";
  secret = name: file config.age.secrets.${name}.path;
in
{
  options.modules.services.infrastructure.observability.grafana = {
    domain = mkOption { type = types.str; default = "grafana.${config.networking.domain}"; };
    port = mkOption { type = types.port; default = 3031; };

    oidc = {
      issuer = mkOption {
        type = types.str;
        default = "https://id.${config.networking.domain}";
        description = "Pocket ID base URL";
      };

      clientId = mkOption {
        type = types.str;
        default = "grafana";
        description = ''
          Client ID of the Grafana OIDC client in Pocket ID. Its callback URL
          must be https://<domain>/login/generic_oauth.
        '';
      };

      clientSecretFile = mkOption {
        type = types.str;
        default = config.age.secrets.observability-grafana-oidc-secret.path;
        defaultText = literalExpression "config.age.secrets.observability-grafana-oidc-secret.path";
        description = "File containing the OIDC client secret";
      };

      adminGroup = mkOption {
        type = types.str;
        default = "grafana_admin";
        description = "Pocket ID group whose members are Grafana admins. Nobody else can sign in.";
      };
    };
  };

  config = mkIf (obs.enable && obs.has.grafana) {
    services.grafana = {
      enable = true;
      settings = {
        server = {
          http_addr = "127.0.0.1";
          http_port = cfg.port;
          domain = cfg.domain;
          root_url = "https://${cfg.domain}/";
        };
        security = {
          admin_user = "admin";
          # Read on first start only; later changes are made in Grafana.
          admin_password = secret "observability-grafana-admin-password";
          secret_key = secret "observability-grafana-secret-key";
          cookie_secure = true;
        };
        users.allow_sign_up = false;
        "auth.generic_oauth" = mkIf oidc {
          enabled = true;
          name = "Pocket ID";
          client_id = cfg.oidc.clientId;
          client_secret = file cfg.oidc.clientSecretFile;
          scopes = "openid email profile groups";
          auth_url = "${cfg.oidc.issuer}/authorize";
          token_url = "${cfg.oidc.issuer}/api/oidc/token";
          api_url = "${cfg.oidc.issuer}/api/oidc/userinfo";
          use_pkce = true;
          login_attribute_path = "preferred_username";
          # Logs are readable here, so no group means no access (strict).
          role_attribute_path = "contains(groups[*], '${cfg.oidc.adminGroup}') && 'GrafanaAdmin'";
          role_attribute_strict = true;
          allow_assign_grafana_admin = true;
          allow_sign_up = true;
        };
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

    modules.services.vHosts.hosts.${cfg.domain} = {
      reverseProxyPort = cfg.port;
      displayName = "Grafana";
      category = "infrastructure";
      icon = "grafana";
    };
  };
}
