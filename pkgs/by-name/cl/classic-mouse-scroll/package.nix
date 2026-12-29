{
  darwinMinVersionHook,
  lib,
  rcodesign,
  stdenv,
  swift,
  swiftpm,
  writeText,
  xz,
}:
let
  executable = "classic-mouse-scroll";
  appIconName = "AppIcon";
  # The floor matches Package.swift. A newer Nixpkgs default takes over.
  minimumMacOS =
    if lib.versionOlder stdenv.hostPlatform.darwinMinVersion "14.0" then
      "14.0"
    else
      stdenv.hostPlatform.darwinMinVersion;
in
stdenv.mkDerivation (
  finalAttrs:
  let
    info = {
      CFBundleExecutable = executable;
      CFBundleIconFile = appIconName;
      CFBundleIconName = appIconName;
      CFBundleIdentifier = "dev.ianmh.ClassicMouseScroll";
      CFBundleName = "Classic Mouse Scroll";
      CFBundlePackageType = "APPL";
      CFBundleShortVersionString = finalAttrs.version;
      CFBundleVersion = finalAttrs.version;
      LSMinimumSystemVersion = minimumMacOS;
      LSUIElement = true;
    };
    bundleName = "${info.CFBundleName}.app";
    infoPlist = writeText "classic-mouse-scroll-Info.plist" (
      lib.generators.toPlist { escape = true; } info
    );
  in
  {
    pname = executable;
    version = "0.1.0";

    src = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [
        ./Package.swift
        ./Sources
      ];
    };
    strictDeps = true;
    buildInputs = [ (darwinMinVersionHook minimumMacOS) ];
    nativeBuildInputs = [
      swift
      swiftpm
      rcodesign
      xz
    ];
    env = {
      # Honor the caller's Swift override when SwiftPM invokes the compiler.
      SWIFT_EXEC = lib.getExe' swift "swiftc";
      # SwiftPM's versioned macOS target matches the architecture of stdenv.
      NIX_CC_WRAPPER_SUPPRESS_TARGET_WARNING = 1;
    };
    swiftpmFlags = [
      "-Xswiftc"
      "-warnings-as-errors"
    ];

    installPhase = ''
      runHook preInstall
      bundle="$out/Applications/${bundleName}/Contents"
      resources="$bundle/Resources"
      binPath="$(swiftpmBinPath)"
      install -Dm755 "$binPath/${executable}" "$bundle/MacOS/${executable}"
      install -Dm644 ${infoPlist} "$bundle/Info.plist"
      # The catalog provides macOS's layered appearances and the ICNS is the
      # older system fallback. Xcode is only needed to regenerate the artwork.
      mkdir -p "$resources"
      tar -xJf ${./compiled-app-icon.tar.xz} -C "$resources" Assets.car "${appIconName}.icns"
      install -m644 ${./LICENSE-lucide} "$resources/LICENSE-lucide"
      runHook postInstall
    '';

    postFixup = ''
      ${lib.getExe rcodesign} sign --code-signature-flags runtime "$out/Applications/${bundleName}"
    '';

    passthru = {
      inherit executable minimumMacOS;
      bundleId = info.CFBundleIdentifier;
    };

    meta = {
      description = "Classic vertical wheel scrolling for macOS mouse devices";
      homepage = "https://github.com/nix-forge/nixpkgs-personal/tree/main/pkgs/by-name/cl/classic-mouse-scroll";
      license = with lib.licenses; [
        mit
        isc
      ];
      platforms = lib.platforms.darwin;
      mainDarwinApp = bundleName;
      sourceProvenance = [ lib.sourceTypes.fromSource ];
    };
  }
)
