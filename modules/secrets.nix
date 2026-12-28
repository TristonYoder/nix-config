{ config, lib, pkgs, ... }:

with lib;
{
  # =============================================================================
  # AGENIX SECRETS CONFIGURATION
  # =============================================================================
  # This module declares all agenix-managed secrets and their ownership/permissions
  # The actual encrypted files are in /secrets/*.age
  # Decrypted secrets are available at runtime in /run/agenix/
  
  # Explicitly configure age identity paths for decryption
  age.identityPaths = [
    "/etc/ssh/ssh_host_ed25519_key"
    "/etc/ssh/ssh_host_rsa_key"
  ];
  
  # Note: Not specifying ageBin to let agenix use its default implementation
  # which has proper SSH key handling built-in
  
  # Ensure age and ssh-to-age are available system-wide
  environment.systemPackages = with pkgs; [
    age
    ssh-to-age
  ];
  
  age.secrets =
    (optionalAttrs config.services.caddy.enable {
      "cloudflare-api-token" = {
        file = ../secrets/cloudflare-api-token.age;
        owner = "caddy";
        group = "caddy";
        mode = "0400";
      };
    })

    // (optionalAttrs (config.modules.system.krdp.enable && !config.services.caddy.enable) {
      "cloudflare-api-token" = {
        file = ../secrets/cloudflare-api-token.age;
        owner = "root";
        mode = "0400";
      };
    })

    // (optionalAttrs config.modules.services.providers.dns-technitium.enable {
      "technitium-api-token" = { file = ../secrets/technitium-api-token.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    // (optionalAttrs (config.networking.hostName == "david") {
      # Docker-compose services loaded directly in flake.nix for david have no
      # NixOS module enable option, so hostname is the only available gate here.
      # Encryption in secrets/secrets.nix (davidKeys) is the real access control;
      # this guard just avoids deploying unused secrets to other hosts.
      "babybuddy-secrets" = { file = ../secrets/babybuddy-secrets.age; owner = "root"; group = "docker"; mode = "0440"; };
      "outline-google-secret" = { file = ../secrets/outline-google-secret.age; owner = "root"; group = "docker"; mode = "0440"; };
      "affine-db-password" = { file = ../secrets/affine-db-password.age; owner = "root"; group = "docker"; mode = "0440"; };
      "affine-postgres-password" = { file = ../secrets/affine-postgres-password.age; owner = "root"; group = "docker"; mode = "0440"; };
      "affine-oidc-secret" = { file = ../secrets/affine-oidc-secret.age; owner = "root"; group = "docker"; mode = "0440"; };
      "tandoor-secrets" = { file = ../secrets/tandoor-secrets.age; owner = "root"; group = "docker"; mode = "0440"; };
      "docmost-secrets" = { file = ../secrets/docmost-secrets.age; owner = "root"; group = "docker"; mode = "0440"; };
      "wordpress-studio-mysql" = { file = ../secrets/wordpress-studio-mysql.age; owner = "root"; group = "docker"; mode = "0440"; };
      "wordpress-studio-wp" = { file = ../secrets/wordpress-studio-wp.age; owner = "root"; group = "docker"; mode = "0440"; };
      "wordpress-photography-mysql" = { file = ../secrets/wordpress-photography-mysql.age; owner = "root"; group = "docker"; mode = "0440"; };
      "wordpress-photography-wp" = { file = ../secrets/wordpress-photography-wp.age; owner = "root"; group = "docker"; mode = "0440"; };
      "wordpress-carolineyoder-mysql" = { file = ../secrets/wordpress-carolineyoder-mysql.age; owner = "root"; group = "docker"; mode = "0440"; };
      "wordpress-carolineyoder-wp" = { file = ../secrets/wordpress-carolineyoder-wp.age; owner = "root"; group = "docker"; mode = "0440"; };
      "outline-secrets" = { file = ../secrets/outline-secrets.age; owner = "root"; group = "docker"; mode = "0440"; };
      "nextdns-link" = { file = ../secrets/nextdns-link.age; owner = "root"; group = "root"; mode = "0400"; };
      # Classic PAT, read:packages only — lets david's docker daemon pull the
      # private ghcr.io/tristonyoder/stageplotifer image (repo is private,
      # staying that way for now). Raw token value only, no KEY=VALUE wrapping.
      "ghcr-pull-token" = { file = ../secrets/ghcr-pull-token.age; owner = "root"; group = "root"; mode = "0400"; };
      "pocket-id-encryption-key" = { file = ../secrets/pocket-id-encryption-key.age; owner = "root"; group = "docker"; mode = "0440"; };
      "actual-http-api-secrets" = { file = ../secrets/actual-http-api-secrets.age; owner = "root"; group = "docker"; mode = "0440"; };
      "actual-mcp-secrets" = { file = ../secrets/actual-mcp-secrets.age; owner = "root"; group = "docker"; mode = "0440"; };
      # tidarr: docker-only service (docker/media/media-aq.nix), no NixOS module enable
      "tidarr-oidc-secret" = { file = ../secrets/tidarr-oidc-secret.age; mode = "0400"; };
      # gluetun: WIREGUARD_PRIVATE_KEY=... for the Mullvad tunnel in media-aq.nix
      "gluetun-wireguard-secrets" = { file = ../secrets/gluetun-wireguard-secrets.age; mode = "0400"; };
      # stageplotifer: docker-only service (docker/productivity/stageplotifer.nix), no NixOS module enable.
      # KEY=VALUE file (OIDC_ISSUER_URL/OIDC_CLIENT_ID/OIDC_CLIENT_SECRET) loaded via environmentFiles.
      "stageplotifer-oidc-secrets" = { file = ../secrets/stageplotifer-oidc-secrets.age; mode = "0400"; };
      # stageplotiphar-db + stageplotiphar: KEY=VALUE file (POSTGRES_PASSWORD/
      # DATABASE_URL) shared via environmentFiles by both containers in
      # docker/productivity/stageplotiphar.nix.
      "stageplotiphar-postgres-secrets" = { file = ../secrets/stageplotiphar-postgres-secrets.age; mode = "0400"; };
      # stageplotiphar billing add-on: KEY=VALUE file (STRIPE_SECRET_KEY/
      # STRIPE_WEBHOOK_SECRET) loaded via environmentFiles. Test-mode demo
      # credentials, rotated before real launch.
      "stageplotiphar-stripe-secrets" = { file = ../secrets/stageplotiphar-stripe-secrets.age; mode = "0400"; };
      # stageplotiphar admin server: KEY=VALUE file (ADMIN_TOKEN) loaded via
      # environmentFiles. Only present in images built with the private
      # billing submodule; the app disables the admin server entirely if
      # ADMIN_PORT is unset and refuses to start it without this token.
      "stageplotiphar-admin-secrets" = { file = ../secrets/stageplotiphar-admin-secrets.age; mode = "0400"; };
      # stageplotiphar erasure key: KEY=VALUE file (ERASURE_KEY_SECRET) loaded via
      # environmentFiles. Never rotate — existing roster-erasure markers stop matching.
      "stageplotiphar-erasure-secrets" = { file = ../secrets/stageplotiphar-erasure-secrets.age; mode = "0400"; };
      # stageplotiphar deletion-log offsite push: raw ed25519 private key used by
      # stageplotiphar-deletion-log-offsite (root service) to rsync to pits.
      "stageplotiphar-offsite-key" = { file = ../secrets/stageplotiphar-offsite-key.age; owner = "root"; group = "root"; mode = "0400"; };
      # hermes-agent: NixOS module loaded only on david (external flake dep), no universal enable option
      "hermes-env" = { file = ../secrets/hermes-env.age; mode = "0400"; };
      # Deploy key (write access) for the private TristonYoder/hermes-brain repo —
      # the vault git-sync timer pushes Hermes's brain (SOUL.md/memory/skills) there.
      "hermes-brain-deploy-key" = { file = ../secrets/hermes-brain-deploy-key.age; mode = "0400"; };
      # API token for pits's OWN separate Technitium instance (dns02) — a
      # completely independent server from david's dns01, so the shared
      # "technitium-api-token" above doesn't authenticate against it. Lets
      # david's dns-sync job dual-write every vHost record to dns02 too, so
      # pits keeps a working local copy of DNS for redundancy.
      "technitium-api-token-dns02" = { file = ../secrets/technitium-api-token-dns02.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    // (optionalAttrs (config.networking.hostName == "david") {
      # b1church: the module comes from an external flake imported only in
      # david's module list, so services.b1church.enable does not exist on
      # other hosts and cannot be the gate here. Same as hermes-env above.
      #
      # b1church-mysql + b1church-api: KEY=VALUE file shared via
      # environmentFiles by both containers. Holds MYSQL_ROOT_PASSWORD and the
      # seven *_CONNECTION_STRING values, which embed that same password —
      # keeping them in one file means they cannot drift apart.
      "b1church-db-secrets" = { file = ../secrets/b1church-db-secrets.age; owner = "root"; group = "docker"; mode = "0440"; };
      # b1church-api: KEY=VALUE file with JWT_SECRET and ENCRYPTION_KEY. Add
      # SMTP_USER/SMTP_PASS here when turning on b1church.smtp.enable — mail
      # is deliberately unconfigured for now. Use 32 chars for ENCRYPTION_KEY —
      # upstream's own default is exactly that length, and the Api only
      # checks that it is set, not that it is valid. Changing it after first
      # boot makes existing encrypted columns unreadable, so treat it as
      # permanent once the stack holds data.
      "b1church-api-secrets" = { file = ../secrets/b1church-api-secrets.age; owner = "root"; group = "docker"; mode = "0440"; };
      # stillframe: external-flake module, david-only (same gating as b1church).
      # Read by systemd as root for LoadCredential, so root-only is enough.
      "stillframe-bootstrap-token" = { file = ../secrets/stillframe-bootstrap-token.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    # stillframe's R2 storage. Declared once both files exist (see stillframe.nix).
    // (optionalAttrs ((config.services.stillframe.enable or false) && pathExists ../secrets/stillframe-s3-secret.age && pathExists ../secrets/stillframe-s3-env.age) {
      "stillframe-s3-secret" = { file = ../secrets/stillframe-s3-secret.age; owner = "root"; group = "root"; mode = "0400"; };
      "stillframe-s3-env" = { file = ../secrets/stillframe-s3-env.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.gaming.romm.enable {
      # Encrypted to davidKeys only — enabling romm on another host requires
      # re-encrypting these secrets to that host's key first.
      "romm-auth-secret-key" = { file = ../secrets/romm-auth-secret-key.age; owner = "root"; group = "docker"; mode = "0440"; };
      "romm-db-password" = { file = ../secrets/romm-db-password.age; owner = "root"; group = "docker"; mode = "0440"; };
      "romm-oidc-secret" = { file = ../secrets/romm-oidc-secret.age; owner = "root"; group = "docker"; mode = "0440"; };
      "romm-steamgriddb-key" = { file = ../secrets/romm-steamgriddb-key.age; owner = "root"; group = "docker"; mode = "0440"; };
      "romm-igdb-client-id" = { file = ../secrets/romm-igdb-client-id.age; owner = "root"; group = "docker"; mode = "0440"; };
      "romm-igdb-client-secret" = { file = ../secrets/romm-igdb-client-secret.age; owner = "root"; group = "docker"; mode = "0440"; };
    })

    // (optionalAttrs config.modules.services.media.immich.oauth.enable {
      # Encrypted to davidKeys only. Read via systemd LoadCredential, so root-owned is fine.
      "immich-oidc-secret" = { file = ../secrets/immich-oidc-secret.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.productivity.outline.enable {
      # Encrypted to davidKeys only
      "outline-oidc-secret" = { file = ../secrets/outline-oidc-secret.age; owner = "outline"; group = "outline"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.productivity.outlineVaultSync.active {
      # Encrypted to davidKeys only. Read via systemd LoadCredential, so root-owned is fine.
      "outline-vault-sync-token" = { file = ../secrets/outline-vault-sync-token.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.infrastructure.nixCacheServer.enable {
      # Encrypted to davidKeys only
      "nix-cache-signing-key" = { file = ../secrets/nix-cache-signing-key.age; owner = "github-actions"; group = "github-actions"; mode = "0400"; };
    })

    // (let
      obs = config.modules.services.infrastructure.observability;
    in
    optionalAttrs (obs.enable && obs.has.targets) {
      # Scrape targets on other hosts (JSON, so Prometheus reads it by its extension).
      "observability-targets.json" = { file = ../secrets/observability-targets.age; owner = "prometheus"; group = "prometheus"; mode = "0400"; };
    } // optionalAttrs (obs.enable && obs.has.slack) {
      "observability-slack-env" = { file = ../secrets/observability-slack-env.age; owner = "root"; group = "root"; mode = "0400"; };
    } // optionalAttrs (obs.enable && obs.has.slack && obs.has.slackAlerts) {
      "observability-slack-alerts-env" = { file = ../secrets/observability-slack-alerts-env.age; owner = "root"; group = "root"; mode = "0400"; };
    } // optionalAttrs (obs.enable && obs.has.grafana) {
      "observability-grafana-admin-password" = { file = ../secrets/observability-grafana-admin-password.age; owner = "grafana"; group = "grafana"; mode = "0400"; };
      "observability-grafana-secret-key" = { file = ../secrets/observability-grafana-secret-key.age; owner = "grafana"; group = "grafana"; mode = "0400"; };
    } // optionalAttrs (obs.enable && obs.has.grafana && obs.has.grafanaOidc) {
      "observability-grafana-oidc-secret" = { file = ../secrets/observability-grafana-oidc-secret.age; owner = "grafana"; group = "grafana"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.infrastructure.cloudflared.enable {
      # Encrypted to davidKeys only
      "cloudflared-token-current" = { file = ../secrets/cloudflared-token-current.age; owner = "cloudflared"; group = "cloudflared"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.infrastructure.headscale.enable {
      # Encrypted to pitsKeys only
      "headscale-api-key" = { file = ../secrets/headscale-api-key.age; owner = "headscale"; group = "headscale"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.infrastructure.headscale.oidc.enable {
      # Encrypted to pitsKeys only
      "headscale-oidc-secret" = { file = ../secrets/headscale-oidc-secret.age; owner = "headscale"; group = "headscale"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.communication.matrix-synapse.enable {
      # Encrypted to davidKeys only
      "matrix-registration-secret" = { file = ../secrets/matrix-registration-secret.age; owner = "matrix-synapse"; group = "matrix-synapse"; mode = "0400"; };
    })

    // (optionalAttrs config.services.nextcloud.enable {
      # Encrypted to davidKeys only
      "nextcloud-admin-password" = { file = ../secrets/nextcloud-admin-password.age; owner = "nextcloud"; group = "nextcloud"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.media.jellyplexWatched.enable {
      # Encrypted to davidKeys only
      "plex-token" = { file = ../secrets/plex-token.age; owner = "jellyplex-watched"; group = "jellyplex-watched"; mode = "0400"; };
      "jellyfin-token" = { file = ../secrets/jellyfin-token.age; owner = "jellyplex-watched"; group = "jellyplex-watched"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.storage.mp3PlayerSync.enable {
      # Encrypted to davidKeys only
      "jellyfin-api-key" = { file = ../secrets/jellyfin-api-key.age; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.media.azuracastPlaylistStations.active {
      # Encrypted to davidKeys only
      "azuracast-api-key" = { file = ../secrets/azuracast-api-key.age; mode = "0400"; };
    })

    // (optionalAttrs (config.modules.services.media.azuracastPlaylistStations.active
        && config.modules.services.media.azuracastPlaylistStations.navidromeSync.enable) {
      # Encrypted to davidKeys only
      "navidrome-api-password" = { file = ../secrets/navidrome-api-password.age; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.infrastructure.cortendesk.enable {
      # Encrypted to pits only. CORTENDESK_ADMIN_PASSWORD=..., read by the
      # container on first boot only; changing it later means changing it in
      # the console too.
      "cortendesk-env" = { file = ../secrets/cortendesk-env.age; owner = "root"; group = "root"; mode = "0400"; };
      # RustDesk server private key (id_ed25519). Pins the server identity so a
      # lost /var/lib/cortendesk doesn't invalidate the key every client holds.
      "cortendesk-private-key" = { file = ../secrets/cortendesk-private-key.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.infrastructure.cortendesk.oidc.enable {
      # Encrypted to pits only. Pocket ID client secret for CortenDesk SSO.
      "cortendesk-oidc-secret" = { file = ../secrets/cortendesk-oidc-secret.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.infrastructure.rustdeskAgent.enable {
      # Encrypted to david, pits, tristons-workstation, tristons-nixbook,
      # tristons-nixbook-pro, stage-plotiphar. Fleet permanent password, and a
      # CortenDesk API token (device + address_book rw) for enrollment.
      "rustdesk-fleet-password" = { file = ../secrets/rustdesk-fleet-password.age; owner = "root"; group = "root"; mode = "0400"; };
      "rustdesk-enroll-token" = { file = ../secrets/rustdesk-enroll-token.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    // (optionalAttrs config.modules.services.development.githubRunner.enable {
      # Fine-grained PAT with read/write "Administration" access, all repos.
      # Shared across every runner instance on this host — read only by the
      # root-context configure/preStart scripts, never by the runner
      # service/container itself.
      "github-runner-token" = { file = ../secrets/github-runner-token.age; owner = "root"; group = "root"; mode = "0400"; };
    })

    ;
}
