# The signed macOS app. Nixpkgs builds Moonfin from source on Linux.
{
  callPackage,
  _7zz,
  fetchurl,
  lib,
  stdenvNoCC,
}:
let
  source = import ./source.nix;
in
stdenvNoCC.mkDerivation {
  pname = "moonfin";
  inherit (source) version;
  src = fetchurl { inherit (source) url hash; };

  nativeBuildInputs = [ _7zz ];
  strictDeps = true;
  dontPatch = true;
  dontConfigure = true;
  dontBuild = true;
  # Keep the upstream signature intact for macOS Gatekeeper and Keychain.
  dontFixup = true;

  unpackPhase = builtins.readFile ./scripts/darwin-unpack-phase.sh;

  installPhase = builtins.readFile ./scripts/darwin-install-phase.sh;

  passthru.updateScript = [
    (lib.getExe (callPackage ./update.nix { }))
    "--source-directory"
    (builtins.unsafeDiscardStringContext (toString ./.))
  ];

  meta = {
    description = "Jellyfin and Emby client with Seerr discovery and requests";
    homepage = "https://github.com/Moonfin-Client/Moonfin-Core";
    changelog = "https://github.com/Moonfin-Client/Moonfin-Core/releases/tag/${source.version}";
    # The app also bundles OFL fonts and the MIT/BSD archive runtime.
    license = [
      lib.licenses.gpl2Plus
      lib.licenses.ofl
      lib.licenses.mit
      lib.licenses.bsd3
    ];
    mainProgram = "moonfin";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  }
  // lib.optionalAttrs (
    stdenvNoCC.hostPlatform.isDarwin && lib.versionAtLeast (lib.versions.majorMinor lib.version) "26.11"
  ) { mainDarwinApp = "Moonfin.app"; };
}
