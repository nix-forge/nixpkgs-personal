{ pkgs }:
let
  # Oxlint 1.95 enables rules added in tsgolint 7.0.2008. Drop this
  # override once the development Nixpkgs provides a compatible pair.
  tsgolint = pkgs.tsgolint.overrideAttrs (
    finalAttrs: previous: {
      version = "7.0.2008";
      src = pkgs.runCommand "tsgolint-${finalAttrs.version}-source" { } ''
        mkdir -p "$out"
        cp -R ${
          pkgs.fetchFromGitHub {
            owner = "oxc-project";
            repo = "tsgolint";
            rev = "eac99bdcc87d40667bcb68bcd746c99e8943731a";
            hash = "sha256-Ee+3HJdMf9efUCFIVz2bhHW6gkTM+TTvox80NFCgGRQ=";
          }
        }/. "$out/"
        chmod u+w "$out" "$out/typescript-go"
        cp -R ${
          pkgs.fetchFromGitHub {
            owner = "microsoft";
            repo = "typescript-go";
            rev = "2bd066d87f5bafd315be9f40889d0a60b9e58e0b";
            hash = "sha256-fRejdQSwaxSS2pjHrbJO2CQgZS5lWJmBNEM/TgbJTJ8=";
          }
        }/. "$out/typescript-go/"
      '';
      patches = previous.patches ++ [
        (finalAttrs.src + "/patches/0007-perf-batch-selected-file-declaration-diagnostics.patch")
      ];
    }
  );
  oxlint = pkgs.writeShellScriptBin "oxlint" ''
    export OXLINT_TSGOLINT_PATH=${pkgs.lib.getExe tsgolint}
    exec ${pkgs.lib.getExe pkgs.oxlint} "$@"
  '';
  # Declaration archives are fixed Nix inputs, unpacked without npm or lifecycle scripts.
  typings =
    pkgs.runCommand "repository-typescript-declarations"
      {
        nativeBuildInputs = [
          pkgs.gnutar
          pkgs.gzip
        ];
        node = pkgs.fetchurl {
          url = "https://registry.npmjs.org/@types/node/-/node-24.13.6.tgz";
          hash = "sha512-SGrw/h3KPFshy3OE6ZL53LMBG5vGQQ8/gIpiqz/kRZhPJ7HgwCEs8LBuNtWLa8dvGZVpSF7+Bf+c11HUrCb/yg==";
        };
        undiciArchive = pkgs.fetchurl {
          url = "https://registry.npmjs.org/undici-types/-/undici-types-7.18.2.tgz";
          hash = "sha512-AsuCzffGHJybSaRrmr5eHr81mwJU3kjw6M+uprWvCXiNeN9SOGwQ3Jn8jb8m3Z6izVgknn1R0FTCEAP2QrLY/w==";
        };
      }
      ''
        mkdir -p "$out/node" "$out/undici-types"
        tar -xzf "$node" --strip-components=1 -C "$out/node"
        tar -xzf "$undiciArchive" --strip-components=1 -C "$out/undici-types"
      '';
  compiler = pkgs.writeShellScriptBin "tsc" ''
    exec ${pkgs.lib.getExe' pkgs.typescript "tsc"} --typeRoots ${typings} "$@"
  '';
  check = pkgs.writeShellApplication {
    name = "javascript-check";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.jq
      compiler
      pkgs.nodejs-slim_24
      oxlint
      pkgs.prettier
    ];
    text = (import ../../lib/render-text.nix) ./scripts/javascript-lint.sh.in { inherit typings; };
  };
in
pkgs.symlinkJoin {
  name = "repository-javascript-tools";
  paths = [
    compiler
    check
    pkgs.nodejs-slim_24
    oxlint
    pkgs.prettier
  ];
  meta.mainProgram = "javascript-check";
}
