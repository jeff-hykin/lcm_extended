{
  description = "LCM (Lightweight Communications and Marshalling) patched for macOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils, ... }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs { inherit system; };

        # On Linux, vanilla lcm works fine.
        # On Darwin, two fixes are needed:
        #   1. pkg-config can't find glib-2.0 without explicit PKG_CONFIG_PATH
        #   2. fdatasync doesn't exist — use fsync instead
        lcm = if pkgs.stdenv.isDarwin then
          pkgs.lcm.overrideAttrs (old:
            let
              # Packages whose /lib/pkgconfig needs to be on PKG_CONFIG_PATH
              pkgConfigDeps = with pkgs; [ pcre2 libsysprof-capture ];
              pkgConfigPath = builtins.concatStringsSep ":"
                (map (p: "${p}/lib/pkgconfig") pkgConfigDeps);
            in {
              buildInputs = (old.buildInputs or []) ++ pkgConfigDeps;
              nativeBuildInputs = (old.nativeBuildInputs or []) ++ [
                pkgs.pkg-config
                pkgs.python312
              ];

              # Fix 1: pkg-config discovery
              env.PKG_CONFIG_PATH = pkgConfigPath;

              # Remove upstream patches (the darwin-fsync patch causes
              # "out of memory" in the patch utility on some systems)
              patches = [];

              # Fix 2: fdatasync → fsync on Darwin
              postPatch = (old.postPatch or "") + ''
                substituteInPlace lcm-logger/lcm_logger.c \
                  --replace-fail 'fdatasync(fileno(logger->log->f));' \
                  '#ifdef __APPLE__
                fsync(fileno(logger->log->f));
                #else
                fdatasync(fileno(logger->log->f));
                #endif'
              '';
            }
          )
        else
          pkgs.lcm;
      in {
        packages.default = lcm;
        packages.lcm = lcm;
      }
    );
}
