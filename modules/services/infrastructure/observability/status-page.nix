# The public Stillframe status page (status.stillfra.me): a Gatus of its own, apart from the
# homelab's status page, probing hosted Stillframe from outside its hosts.

{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.modules.services.infrastructure.stillframeStatus;

  check = name: url: extra: recursiveUpdate
    {
      inherit name url;
      interval = "1m";
      client.timeout = "10s";
      ui = {
        hide-hostname = true;
        hide-url = true;
        hide-conditions = true;
        hide-errors = true;
      };
    }
    (extra // { conditions = extra.conditions ++ [ "[CERTIFICATE_EXPIRATION] > 48h" ]; });

  settings = {
    web = { address = "127.0.0.1"; port = cfg.port; };
    metrics = true;
    # 90 days of one-minute checks. Prometheus scrapes this page too and keeps a year.
    storage = {
      type = "sqlite";
      path = "/var/lib/gatus-stillframe/data.db";
      maximum-number-of-results = 130000;
      maximum-number-of-events = 1000;
    };
    # When david itself is offline, skip the checks instead of reporting an outage.
    connectivity.checker = { target = "1.1.1.1:53"; interval = "1m"; };
    ui = {
      title = "Stillframe status";
      header = "Stillframe status";
      description = "Live status of Stillframe.";
      dashboard-heading = "Stillframe status";
      dashboard-subheading = "Each part is checked every minute. Questions: support@stillfra.me";
      link = "https://stillfra.me";
      dark-mode = true;
      # One dark look in either theme, without the theme switch or the source link. The page
      # loads this before its own styles, hence the extra specificity.
      custom-css = ''
        html:root, html:root.dark {
          --background: 270 7% 11%; --foreground: 34 100% 94%;
          --card: 270 8% 14%; --card-foreground: 34 100% 94%;
          --popover: 270 8% 14%; --popover-foreground: 34 100% 94%;
          --primary: 47 100% 56%; --primary-foreground: 270 7% 11%;
          --secondary: 270 8% 20%; --muted: 270 8% 20%; --muted-foreground: 33 17% 75%;
          --accent: 270 8% 20%; --accent-foreground: 34 100% 94%;
          --border: 270 8% 24%; --input: 270 8% 24%;
        }
        #social, button[aria-label$="mode"] { display: none; }
        html .bg-gray-200 { background-color: #3a3540; }
      '';
    };
    endpoints = [
      (check "Website" "https://stillfra.me/" {
        conditions = [ "[STATUS] == 200" ];
      })
      (check "Sign-in" "https://id.7andco.studio/.well-known/openid-configuration" {
        conditions = [ "[STATUS] == 200" "[BODY].issuer == https://id.7andco.studio" ];
      })
      (check "Studio & Remote" "https://app.stillfra.me/healthz" {
        conditions = [ "[STATUS] == 200" "[BODY].status == ok" ];
      })
      # The live connection screens hold. A refusal of a made-up credential shows that the
      # request reached the service and was checked.
      (check "Screens" "https://app.stillfra.me/v1/ws" {
        headers.Authorization = "Bearer status-check";
        conditions = [ "[STATUS] == 401" ];
      })
    ];
  };

  # The icon travels inside the page, so it shows while the website is down.
  configFile = pkgs.runCommand "gatus-stillframe.json" { nativeBuildInputs = [ pkgs.jq ]; } ''
    printf 'data:image/png;base64,%s' "$(base64 -w0 ${./brand/icon.png})" > icon
    jq --rawfile icon icon \
      '.ui.logo = $icon | .ui.favicon = {default: $icon, size16x16: $icon, size32x32: $icon}' \
      ${pkgs.writeText "gatus-stillframe-base.json" (builtins.toJSON settings)} > $out
  '';
in
{
  options.modules.services.infrastructure.stillframeStatus = {
    enable = mkEnableOption "the public Stillframe status page";
    domain = mkOption { type = types.str; default = "status.stillfra.me"; };
    port = mkOption { type = types.port; default = 8190; };
  };

  config = mkIf cfg.enable {
    systemd.services.gatus-stillframe = {
      description = "Stillframe status page";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      environment.GATUS_CONFIG_PATH = configFile;
      serviceConfig = {
        ExecStart = lib.getExe pkgs.gatus;
        DynamicUser = true;
        StateDirectory = "gatus-stillframe";
        Restart = "always";
        RestartSec = 5;
        MemoryMax = "256M";
        CPUQuota = "50%";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        CapabilityBoundingSet = "";
      };
    };

    modules.services.vHosts.hosts.${cfg.domain} = {
      reverseProxyPort = cfg.port;
      public = true;
      displayName = "Stillframe status";
      category = "public";
      monitor = false;
      shortcut = false;
      # Visitors get what the page itself loads and the badges, nothing else: no metrics, no
      # pushing results in. Gatus matches paths loosely, so this lists what is allowed.
      extraConfig = ''
        @method not method GET HEAD
        respond @method 404
        @other not path / /endpoints/* /css/* /js/* /img/* /fonts/* /favicon.ico /favicon-* /apple-touch-icon.png /logo-* /manifest.json /api/v1/config /api/v1/endpoints/statuses /api/v1/endpoints/*/statuses /api/v1/endpoints/*/health/badge.svg /api/v1/endpoints/*/uptimes/*/badge.svg /api/v1/endpoints/*/response-times/*/badge.svg /api/v1/endpoints/*/response-times/*/history /api/v1/suites/statuses
        respond @other 404
      '';
    };
  };
}
