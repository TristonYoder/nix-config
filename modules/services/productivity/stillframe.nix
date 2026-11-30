# Wrapper for the external stillframe flake (TristonYoder/stillframe),
# which owns the Rust server and the services.stillframe NixOS module.
# Imported directly in flake.nix for david, like b1church.nix.
#
# Data stays at the module default (/var/lib/private/stillframe, DynamicUser).
# A dataDir elsewhere would need a pre-created directory the dynamic UID can
# write, which the upstream module doesn't handle. Back up db.sqlite and
# blobs/ together; the DB is WAL, so stop the service or use sqlite3 .backup.
#
# Exposure: Caddy (LAN) and the cloudflared tunnel, bound to loopback. Apple ATS needs HTTPS for a
# non-.local name. Bonjour is off because it would advertise the loopback
# port; clients enter https://app.stillfra.me by hand.
{ config, lib, ... }:

with lib;

let
  cfg = config.services.stillframe;
  domain = "app.stillfra.me";
in
{
  config = mkIf cfg.enable {
    services.stillframe = {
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

    # Caddy proxies WebSockets (/v1/ws) and streams request bodies without a
    # size limit or read timeout by default, and the Caddy provider adds no
    # encode directive, so multi-GB PUT /v1/blobs/* uploads, the 20 s WS
    # pings, and Range / ETag headers all pass through untouched.
    modules.services.vHosts.hosts.${domain} = {
      reverseProxyPort = cfg.port;
      displayName = "Stillframe";
      category = "productivity";
      icon = "apple-tv";
    };
  };
}
