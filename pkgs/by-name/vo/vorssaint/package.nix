{
  callPackage,
  replaceVars,
  lib,
  stdenv,
  fetchFromGitHub,
  coreutils,
  findutils,
  imagemagick,
  makeWrapper,
  open-apple-macros ? null,
  python3,
  rcodesign,
  sqlite,
  swift,
}:

let
  pname = "vorssaint";
  source = import ./source.nix;
  # SDK 27 uses SwiftUI macros, provided separately from the Swift 6.4 toolchain.
  usesSwiftUIMacros = lib.versionAtLeast swift.version "6.4";
  openAppleMacros =
    if open-apple-macros == null then
      throw "Vorssaint requires Open Apple macros with this compiler"
    else
      open-apple-macros;
  macroFlags = lib.escapeShellArgs (
    lib.optionals usesSwiftUIMacros [
      "-external-plugin-path"
      "${openAppleMacros}/lib/swift/host/plugins#${openAppleMacros}/libexec/swift/plugins/OpenAppleMacrosServer"
      # Disable only Swift's nested plugin sandbox; the Nix build stays sandboxed.
      "-disable-sandbox"
    ]
  );
in
stdenv.mkDerivation (finalAttrs: {
  inherit pname;
  inherit (source) version;

  src = fetchFromGitHub source.src;

  patches = [ ];
  postPatch = ''
    source ${
      replaceVars ./scripts/post-patch.sh {
        rebrand_py = "${./rebrand.py}";
      }
    }
  '';
  patchFlags = [
    "-p1"
    "--fuzz=0"
  ];

  nativeBuildInputs = [
    coreutils
    findutils
    imagemagick
    makeWrapper
    python3
    rcodesign
    swift
  ];
  buildInputs = [ sqlite ];
  strictDeps = true;

  dontConfigure = true;

  buildPhase = ''
    source ${
      replaceVars ./scripts/build-phase.sh {
        menu_icon_svg = "${./menu-bar-icon.svg}";
        sqliteOverlay = ./write_sqlite_overlay.py;
        sqliteHeaders = "${lib.getDev sqlite}/include";
        sqliteLibraryPath = "${lib.getLib sqlite}/lib";
        sqliteCheck = ./check_sqlite.swift;
        deploymentTarget = ./scripts/read_deployment_target.py;
        swiftArch = stdenv.hostPlatform.swift.arch;
        inherit macroFlags;

      }
    }
  '';

  installPhase = ''
    source ${
      replaceVars ./scripts/install-phase.sh {
        inherit pname;
        readme = "${./README.md}";
        appIcons = ./compiled-icons;
      }
    }
  '';

  # ServiceManagement requires the main app, its privileged helper and their
  # resources to be sealed as a single bundle. rcodesign provides a reproducible
  # ad-hoc signature; a public Nix derivation cannot embed a private Developer ID.
  postFixup = ''
    source ${
      replaceVars ./scripts/post-fixup.sh {
        rcodesign = lib.getExe rcodesign;
      }
    }
  '';

  passthru = {
    appName = "PersonalMonitor";
    updateScript = [
      (lib.getExe (callPackage ./update.nix { }))
      "--source-directory"
      (builtins.unsafeDiscardStringContext (toString ./.))
    ];
  };

  meta = {
    description = "Unofficial macOS system monitoring toolkit built from Vorssaint";
    homepage = "https://vorssaint.com/";
    downloadPage = "https://github.com/vorssaint/vorssaint-utils/releases";
    changelog = "https://github.com/vorssaint/vorssaint-utils/releases/tag/v${finalAttrs.version}";
    license = [
      lib.licenses.gpl3Plus
      lib.licenses.mit
    ];
    mainProgram = "vorssaint";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.fromSource ];
  }
  // lib.optionalAttrs (
    stdenv.hostPlatform.isDarwin && lib.versionAtLeast (lib.versions.majorMinor lib.version) "26.11"
  ) { mainDarwinApp = "PersonalMonitor.app"; };
})
