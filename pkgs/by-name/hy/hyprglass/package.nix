{
  lib,
  fetchFromGitHub,
  hyprland,
  hyprlandPlugins,
  stdenv,
  wayland-scanner,
}:

let
  meta = {
    description = "Refraction and glass effects for Hyprland surfaces";
    homepage = "https://github.com/hyprnux/hyprglass";
    license = lib.licenses.bsd3;
    maintainers = [ ];
    platforms = lib.platforms.linux;
    sourceProvenance = [ lib.sourceTypes.fromSource ];
  };
in
# The overlay inspects metadata even on non-Linux targets, where Hyprland's
# compiler environment is unavailable.
if !stdenv.hostPlatform.isLinux then
  { inherit meta; }
else
  hyprlandPlugins.mkHyprlandPlugin (finalAttrs: {
    pluginName = "hyprglass";
    version = "1.3.0";
    inherit hyprland;

    src = fetchFromGitHub {
      owner = "hyprnux";
      repo = "hyprglass";
      # v1.3.0 is the upstream release built against Hyprland 0.57.2.
      rev = "11c0dd6a3f8ce7ecfb22471a67931244b24ce367";
      hash = "sha256-io8Tm/A4i+tY7ayospLF2LNRbu+k1BP/E/YE76xaXEs=";
    };

    patches = [
      ./adaptive-layer-foreground.patch
      ./layer-materials.patch
      ./window-materials.patch
    ];

    nativeBuildInputs = [ wayland-scanner ];
    makeFlags = [ "HYPRGLASS_VERSION=${finalAttrs.version}" ];
    enableParallelBuilding = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 hyprglass.so "$out/lib/libhyprglass.so"
      runHook postInstall
    '';

    inherit meta;
  })
