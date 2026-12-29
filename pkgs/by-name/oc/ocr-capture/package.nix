{
  apple-sdk_27,
  darwinMinVersionHook,
  lib,
  rcodesign,
  stdenv,
  swift,
  swiftpm,
  writeText,
}:
let
  executable = "ocr-capture";
  # Liquid Glass needs macOS 26. A newer Nixpkgs default takes over.
  minimumMacOS =
    if lib.versionOlder stdenv.hostPlatform.darwinMinVersion "26.0" then
      "26.0"
    else
      stdenv.hostPlatform.darwinMinVersion;
in
stdenv.mkDerivation (
  finalAttrs:
  let
    info = {
      CFBundleExecutable = executable;
      # The Screen Recording permission belongs to this identifier.
      CFBundleIdentifier = "dev.ianmh.OCRCapture";
      CFBundleName = "OCR Capture";
      CFBundlePackageType = "APPL";
      CFBundleShortVersionString = finalAttrs.version;
      CFBundleVersion = finalAttrs.version;
      LSMinimumSystemVersion = minimumMacOS;
      LSMultipleInstancesProhibited = true;
      LSUIElement = true;
    };
    bundleName = "${info.CFBundleName}.app";
    infoPlist = writeText "ocr-capture-Info.plist" (lib.generators.toPlist { escape = true; } info);
  in
  {
    pname = executable;
    version = "0.2.0";

    src = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [
        ./Package.swift
        ./Sources
      ];
    };
    strictDeps = true;
    buildInputs = [
      apple-sdk_27
      (darwinMinVersionHook minimumMacOS)
    ];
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
      # Without this, the linker records the SDK of stdenv, and macOS gives the
      # app the behavior of that older release.
      "-Xswiftc"
      "-Xclang-linker"
      "-Xswiftc"
      "-isysroot"
      "-Xswiftc"
      "-Xclang-linker"
      "-Xswiftc"
      apple-sdk_27.sdkroot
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
      inherit minimumMacOS;
      bundleId = info.CFBundleIdentifier;
    };

    meta = {
      description = "Copies the text in a part of the screen on macOS";
      homepage = "https://github.com/nix-forge/nixpkgs-personal/tree/main/pkgs/by-name/oc/ocr-capture";
      license = lib.licenses.mit;
      platforms = lib.platforms.darwin;
      mainDarwinApp = bundleName;
      sourceProvenance = [ lib.sourceTypes.fromSource ];
    };
  }
)
