{
  lib,
  nautilus,
  stdenv,
}:
let
  meta = {
    description = "Nautilus with a compact sidebar and grouped history controls";
    homepage = "https://apps.gnome.org/Nautilus/";
    license = lib.licenses.gpl3Plus;
    mainProgram = "nautilus";
    platforms = lib.platforms.linux;
  };
in
if !stdenv.hostPlatform.isLinux then
  { inherit meta; }
else
  nautilus.overrideAttrs (old: {
    pname = "nautilus-compact-sidebar";
    patches = (old.patches or [ ]) ++ [ ./compact-sidebar.patch ];
    meta = old.meta // {
      inherit (meta) description mainProgram;
      # Nixpkgs maintains the original package, not this variant.
      maintainers = [ ];
      teams = [ ];
    };
  })
