# Workstation Profile
# Shared desktop applications and development tools for all workstations
# Imported by server.nix and individual workstation hosts

{ config, pkgs, lib, nixpkgs-unstable, iopenpod-flake, artcraft-nix, ... }:

{
  # Import the base desktop profile for KDE and core desktop functionality
  imports = [
    ./desktop.nix
  ];

  nixpkgs.overlays = [
    # Use rpi-imager from unstable to fix build issue
    (final: prev: {
      rpi-imager = nixpkgs-unstable.legacyPackages.${prev.stdenv.hostPlatform.system}.rpi-imager;
    })
    # iOpenPod — third-party flake, packaged separately at TristonYoder/iopenpod-flake
    iopenpod-flake.overlays.default
  ];

  # Point every user's RustDesk client at pits (home/modules/rustdesk.nix)
  home-manager.sharedModules = [
    ../home/modules/rustdesk.nix
    { modules.rustdesk.enable = lib.mkDefault true; }
  ];

  # =============================================================================
  # DESKTOP APPLICATIONS
  # =============================================================================
  
  environment.systemPackages = with pkgs; [
    # Web browsers
    firefox
    kdePackages.plasma-browser-integration
    kdePackages.discover

    # Media players
    vlc
    
    # Development tools
    vscode
    
    # Security & Password Management
    _1password-gui
    bitwarden-desktop

    # Remote desktop -- uses the self-hosted server on pits
    rustdesk-flutter
    
    # Terminal
    kitty  # Modern terminal (iterm2 alternative)
    # nixpkgs splits Ghostty by platform: `ghostty-bin` (upstream binary release)
    # is Darwin-only, `ghostty` (Zig source build) is Linux-only. NixOS hosts get
    # the source build; see profiles/darwin.nix for the macOS side. Both are 1.3.1.
    ghostty
    
    # 3D Printing & Hardware
    orca-slicer
    rpi-imager  # Raspberry Pi Imager
    
    # Crypto & Hardware Wallets
    trezor-suite
    
    # Communication
    element-desktop
    slack
    bluebubbles

    # Video Editing
    davinci-resolve

    # Virtualization
    quickemu

    # Notes & Knowledge Management
    obsidian

    # AI
    ollama
    cherry-studio
    # From unstable to match the opencode CLI in common/system.nix
    nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.opencode-desktop

    # iPod management (packaged via TristonYoder/iopenpod-flake)
    iopenpod

    # ArtCraft suite: CADCraft (applicative-systems/artcraft-nix)
    artcraft-nix.packages.${pkgs.stdenv.hostPlatform.system}.cadcraft
  ];
  
  # =============================================================================
  # FLATPAK
  # =============================================================================

  modules.system.flatpak.enable = true;

  # =============================================================================
  # GAMING
  # =============================================================================

  modules.services.gaming = {
    enable = lib.mkDefault true;
    steam.steamRomManager = true;
  };
}
