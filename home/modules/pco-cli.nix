# pco-cli — Planning Center Services CLI (rubysworld/pco-cli, MIT)
#
# Upstream is a single TypeScript file run through tsx. Here it is bundled with
# esbuild (commander inlined) into one CommonJS file and run with plain node,
# so there is no tsx/pnpm at runtime.
#
# Credentials are NOT managed here (repo is public). Either run `pco auth setup`
# once per machine (writes ~/.config/pco-cli/config.json), or export
# PCO_APP_ID / PCO_SECRET. Tokens come from
# https://api.planningcenteronline.com/oauth/applications (Personal Access Token).
#
# Home Manager module:
#   imports = [ ./modules/pco-cli.nix ];
#   modules.pcoCli.enable = true;

{ config, lib, pkgs, ... }:

with lib;
let
  cfg = config.modules.pcoCli;

  # Only runtime dependency; version matches upstream pnpm-lock.yaml.
  commander = pkgs.fetchurl {
    url = "https://registry.npmjs.org/commander/-/commander-14.0.2.tgz";
    hash = "sha512-TywoWNNRbhoD0BXs1P3ZEScW8W5iKrnbithIl0YH+uCmBd0QpPOA8yc82DS3BIE5Ma6FnBVUsJ7wVUDz4dvOWQ==";
  };

  pco-cli = pkgs.stdenvNoCC.mkDerivation {
    pname = "pco-cli";
    version = "0.1.0-unstable-2026-01-08";

    src = pkgs.fetchFromGitHub {
      owner = "rubysworld";
      repo = "pco-cli";
      rev = "d1334c7742859de478553a3f5fe90904ff8e8330";
      hash = "sha256-WfNRuMAZw36tr8jKPgDnh+PMRkVk9EF1OZiv5neQxIY=";
    };

    nativeBuildInputs = [ pkgs.esbuild pkgs.makeWrapper ];

    buildPhase = ''
      runHook preBuild
      mkdir -p node_modules/commander
      tar -xzf ${commander} -C node_modules/commander --strip-components=1
      # Drop the tsx shebang; the wrapper invokes node directly.
      sed -i '1{/^#!/d}' pco.ts
      esbuild pco.ts --bundle --platform=node --format=cjs --target=node20 --outfile=pco.cjs
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm644 pco.cjs $out/lib/pco-cli/pco.cjs
      makeWrapper ${pkgs.nodejs}/bin/node $out/bin/pco --add-flags $out/lib/pco-cli/pco.cjs
      runHook postInstall
    '';

    meta = {
      description = "Planning Center Services CLI";
      homepage = "https://github.com/rubysworld/pco-cli";
      license = lib.licenses.mit;
      mainProgram = "pco";
    };
  };
in
{
  options.modules.pcoCli = {
    enable = mkEnableOption "pco-cli (Planning Center Services CLI)";

    package = mkOption {
      type = types.package;
      default = pco-cli;
      defaultText = literalExpression "pco-cli built from rubysworld/pco-cli";
      description = "The pco-cli package.";
    };
  };

  config = mkIf cfg.enable {
    home.packages = [ cfg.package ];
  };
}
