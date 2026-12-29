{
  noctalia-greeter,
  mesa,
  lib,
  # Program that gives a Tabler font and its catalog the desktop's own icons.
  # Without it the greeter keeps its stock icons.
  symbolFontInstaller ? null,
}:
noctalia-greeter.overrideAttrs (old: {
  pname = "noctalia-greeter-personal";
  patches = (old.patches or [ ]) ++ [ ./authentication-ux.patch ];
  doCheck = true;
  # The headless frame-loop test needs an explicit EGL vendor in the sandbox.
  preCheck = (old.preCheck or "") + ''
    export __EGL_VENDOR_LIBRARY_FILENAMES="${mesa}/share/glvnd/egl_vendor.d/50_mesa.json"
  '';
  prePatch = (old.prePatch or "") + (builtins.readFile ./scripts/pre-patch.sh);
  postPatch =
    (old.postPatch or "")
    + lib.optionalString (symbolFontInstaller != null) ''
      ${symbolFontInstaller} assets/fonts/tabler.ttf assets/fonts/tabler.json
    '';
  # Review and rebase the UX patch with each upstream update.
  passthru = removeAttrs (old.passthru or { }) [ "updateScript" ];
  meta = old.meta // {
    maintainers = [ ];
    sourceProvenance = [ lib.sourceTypes.fromSource ];
    description = "Login greeter with keyboard status, clock and confirmed power actions";
  };
})
