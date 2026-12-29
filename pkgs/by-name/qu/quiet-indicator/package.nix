{
  lib,
  rcodesign,
  stdenv,
  swift,
  swiftpm,
  writeText,
}:
let
  executable = "quiet-indicator";
  # The log messages and preference layouts are those of this release, so it
  # is the floor. A newer Nixpkgs default takes over.
  minimumMacOS =
    if lib.versionOlder stdenv.hostPlatform.darwinMinVersion "27.3" then
      "27.3"
    else
      stdenv.hostPlatform.darwinMinVersion;
in
stdenv.mkDerivation (
  finalAttrs:
  let
    info = {
      CFBundleExecutable = executable;
      CFBundleIdentifier = "dev.ianmh.QuietIndicator";
      CFBundleName = "Quiet Indicator";
      CFBundlePackageType = "APPL";
      CFBundleShortVersionString = finalAttrs.version;
      CFBundleVersion = finalAttrs.version;
      LSMinimumSystemVersion = minimumMacOS;
      LSUIElement = true;
    };
    bundleName = "${info.CFBundleName}.app";
    infoPlist = writeText "quiet-indicator-Info.plist" (lib.generators.toPlist { escape = true; } info);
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
    nativeBuildInputs = [
      swift
      swiftpm
      rcodesign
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
      # SwiftPM rejects a minimum newer than its SDK supports, and Nixpkgs has
      # no 27.3 SDK yet, so name the target to the compiler and linker.
      "-Xswiftc"
      "-target"
      "-Xswiftc"
      "${stdenv.hostPlatform.swift.arch}-apple-macosx${minimumMacOS}"
    ];

    installPhase = ''
      runHook preInstall
      bundle="$out/Applications/${bundleName}/Contents"
      install -Dm755 "$(swiftpmBinPath)/${executable}" "$bundle/MacOS/${executable}"
      install -Dm644 ${infoPlist} "$bundle/Info.plist"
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
      description = "Hides the macOS accessibility indicator for trusted applications";
      homepage = "https://github.com/nix-forge/nixpkgs-personal/tree/main/pkgs/by-name/qu/quiet-indicator";
      license = lib.licenses.mit;
      platforms = lib.platforms.darwin;
      mainDarwinApp = bundleName;
      sourceProvenance = [ lib.sourceTypes.fromSource ];
    };
  }
)
