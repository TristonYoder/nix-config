# Wrapper for the external stillframe flake (TristonYoder/stillframe),
# which owns the Rust server and the services.stillframe NixOS module.
# Imported directly in flake.nix for david, like b1church.nix.
#
# Data stays at the module default (/var/lib/private/stillframe, DynamicUser).
# A dataDir elsewhere would need a pre-created directory the dynamic UID can
# write, which the upstream module doesn't handle. Back up db.sqlite (it is
# WAL: stop the service or use sqlite3 .backup) and the R2 bucket together.
#
# Media lives in the R2 bucket "stillframe-app"; devices fetch and upload directly.
#
# Exposure: Caddy (LAN) and the cloudflared tunnel, bound to loopback. Apple ATS needs HTTPS for a
# non-.local name. Bonjour is off because it would advertise the loopback
# port; clients enter https://app.stillfra.me by hand.
{ config, lib, ... }:

with lib;

let
  cfg = config.services.stillframe;
  domain = "app.stillfra.me";
  hasR2Secrets = builtins.pathExists ../../../secrets/stillframe-s3-secret.age
    && builtins.pathExists ../../../secrets/stillframe-s3-env.age;
in
{
  config = mkIf cfg.enable {
    warnings = optional (!hasR2Secrets)
      "stillframe: secrets/stillframe-s3-secret.age and stillframe-s3-env.age are missing (or not yet git-added), so it starts without storage and refuses uploads.";

    services.stillframe = {
      # The endpoint and access key id come from the environment file, so the
      # account id stays out of this public repo.
      storage = mkIf hasR2Secrets {
        bucket = mkDefault "stillframe-app";
        secretAccessKeyFile = config.age.secrets.stillframe-s3-secret.path;
        environmentFile = config.age.secrets.stillframe-s3-env.path;
      };

      bind = mkDefault "127.0.0.1";
      openFirewall = mkDefault false;
      publicUrl = mkDefault "https://${domain}";
      # Loopback only, so the last X-Forwarded-For hop comes from Caddy or cloudflared.
      trustForwardedFor = mkDefault true;
      bonjour = mkDefault false;
      # Break-glass admin; day-to-day sign-in is OIDC below.
      bootstrapTokenFile = config.age.secrets.stillframe-bootstrap-token.path;

      # Pocket ID public client "simplescreen" (PKCE, redirect
      # stillframe://oauth/callback), restricted to the simplescreen_admin
      # and simplescreen_editor groups. Bind simplescreen_editor (or any
      # other group) to a Stillframe group in Studio to grant access.
      # id_token, not access_token: the ID token is where Pocket ID carries the
      # groups claim. Issuer has no trailing slash and must match iss exactly.
      oidc = {
        issuer = mkDefault "https://id.${config.networking.domain}";
        clientId = mkDefault "simplescreen";
        adminGroups = mkDefault [ "simplescreen_admin" ];
        tokenType = mkDefault "id_token";
      };
    };

    # Caddy proxies WebSockets (/v1/ws); media does not pass through it.
    modules.services.vHosts.hosts.${domain} = {
      reverseProxyPort = cfg.port;
      displayName = "Stillframe";
      category = "productivity";
      icon = "apple-tv";
    };
  };
}
