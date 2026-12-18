# Darwin (macOS) Profile
# Configuration for macOS machines using nix-darwin

{ config, pkgs, lib, artcraft-nix, ... }:

{
  # =============================================================================
  # NIX-DARWIN SYSTEM SETTINGS
  # =============================================================================
  
  # macOS system packages
  environment.systemPackages = with pkgs; [
    feishin
    tidal
    # Terminal
    ghostty-bin  # Upstream Ghostty binary release (unfree)

    # CLI tools shared with every host (git, gh, nano, htop, nmap, ...) are in
    # common/system.nix.

    # Storage & Sync
    syncthing

    # AI
    ollama
    cherry-studio

    # ArtCraft suite: CADCraft (applicative-systems/artcraft-nix)
    artcraft-nix.packages.${pkgs.stdenv.hostPlatform.system}.cadcraft
  ];

  # =============================================================================
  # PRINTERS (declared by IP; mDNS does not cross VLANs)
  # =============================================================================

  # nix-darwin has no printer option, so (re)create the CUPS queues on activation.
  # lpadmin -p is idempotent: it updates an existing queue in place.
  system.activationScripts.postActivation.text = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (name: p: ''
      /usr/sbin/lpadmin -p ${name} -E -v ${lib.escapeShellArg p.uri} -m everywhere \
        -D ${lib.escapeShellArg p.description} -L ${lib.escapeShellArg p.location} \
        || echo "warning: could not configure printer ${name}" >&2
    '') (import ../common/printers.nix)
  );

  # =============================================================================
  # HOMEBREW INTEGRATION
  # =============================================================================
  
  # Enable Homebrew integration (managed via home-manager)
  # This allows GUI apps that aren't available in nixpkgs
  
  # =============================================================================
  # SYSTEM PREFERENCES
  # =============================================================================
  
  # nix-daemon is now managed unconditionally by nix-darwin when nix.enable is on

  # Prompt when a new CI-approved build is available (modules/darwin/auto-update.nix)
  modules.system.auto-update.enable = lib.mkDefault true;

  # Enable Touch ID for sudo
  security.pam.services.sudo_local.touchIdAuth = true;
  
  # Note: system.primaryUser is set in individual host configurations
  # (hosts/tristons-mbp/configuration.nix)
  
  # =============================================================================
  # NIX OPTIMIZATION (Darwin-safe method)
  # =============================================================================
  
  # Use automatic optimization instead of auto-optimise-store (which corrupts store on Darwin)
  nix.optimise.automatic = true;

  # Automatic garbage collection for macOS (nix-darwin)
  nix.gc = {
    automatic = true;
    interval = { Weekday = 0; Hour = 3; Minute = 0; };
    options = "--delete-older-than 30d";
  };
  
  # =============================================================================
  # SHELL CONFIGURATION
  # =============================================================================
  
  # Use zsh as default shell
  programs.zsh.enable = true;
  
  # Set up zsh to work with nix-darwin
  environment.shells = [ pkgs.zsh ];
  
  # =============================================================================
  # FONTS
  # =============================================================================
  
  fonts.packages = import ../common/nerd-fonts.nix pkgs;
  
  # =============================================================================
  # SYNCTHING AUTO-START SERVICE
  # =============================================================================
  
  # Configure Syncthing to start automatically at login using launchd
  # This ensures Syncthing runs in the background after user login
  #
  # environment.launchAgents installs into /Library/LaunchAgents (system-wide,
  # root-owned). Despite running in the logged-in user's GUI session, launchd
  # does NOT populate $HOME for these — syncthing panics on startup
  # ("Failed to get user home dir") and crash-loops indefinitely under
  # KeepAlive without it. HOME/USER must be set explicitly per primary user.
  #
  # syncthing 2.x also moved to a subcommand CLI (kong-based) — the old
  # single-dash flags with no subcommand ("-no-browser", "-logflags=0") no
  # longer parse at all ("unknown flag -n"). Needs the explicit "serve"
  # subcommand and double-dash long flags; "-logflags" has no 2.x equivalent.
  environment.launchAgents."com.syncthing.syncthing" = {
    enable = true;
    target = "com.syncthing.syncthing.plist";
    text = ''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.syncthing.syncthing</string>

  <key>ProgramArguments</key>
  <array>
    <string>${pkgs.syncthing}/bin/syncthing</string>
    <string>serve</string>
    <string>--no-browser</string>
    <string>--no-restart</string>
  </array>

  <key>RunAtLoad</key>
  <true/>

  <key>KeepAlive</key>
  <dict>
    <key>SuccessfulExit</key>
    <false/>
    <key>Crashed</key>
    <true/>
  </dict>

  <key>ProcessType</key>
  <string>Background</string>

  <key>StandardErrorPath</key>
  <string>/tmp/syncthing.err.log</string>

  <key>StandardOutPath</key>
  <string>/tmp/syncthing.out.log</string>

  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>${lib.concatStringsSep ":" [ "/usr/bin" "/bin" "/usr/sbin" "/sbin" "${pkgs.syncthing}/bin" ]}</string>
    <key>HOME</key>
    <string>${config.users.users.${config.system.primaryUser}.home}</string>
    <key>USER</key>
    <string>${config.system.primaryUser}</string>
  </dict>
</dict>
</plist>
'';
  };
  
}

