{
  lib,
  gnome-calendar,
  stdenv,
}:
let
  meta = {
    description = "GNOME Calendar with its view switcher and date controls at the top";
    homepage = "https://apps.gnome.org/Calendar/";
    license = lib.licenses.gpl3Plus;
    mainProgram = "gnome-calendar";
    platforms = lib.platforms.linux;
  };
in
if !stdenv.hostPlatform.isLinux then
  { inherit meta; }
else
  gnome-calendar.overrideAttrs (old: {
    pname = "gnome-calendar-toolbar";
    patches = (old.patches or [ ]) ++ [ ./toolbar.patch ];
    meta = old.meta // {
      inherit (meta) description mainProgram;
      # Nixpkgs maintains the original package, not this variant.
      maintainers = [ ];
      teams = [ ];
    };
  })
