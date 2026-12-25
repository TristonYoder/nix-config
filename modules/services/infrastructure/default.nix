{ ... }:
{
  # Import infrastructure service modules
  imports = [
    ./caddy.nix
    ./cloudflared.nix
    ./observability
    ./cortendesk.nix
    ./rustdesk-agent.nix
    ./headscale.nix
    ./nix-cache-server.nix
    ./postgresql.nix
    ./scrutiny.nix
    ./tailscale.nix
    ./technitium.nix
  ];
}
