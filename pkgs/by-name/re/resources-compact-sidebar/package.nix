{
  lib,
  fetchpatch2,
  resources,
  stdenv,
}:
let
  meta = {
    description = "Resources with a compact sidebar and one palette for its graphs";
    homepage = "https://gitlab.gnome.org/GNOME/Incubator/resources";
    license = lib.licenses.gpl3Plus;
    mainProgram = "resources";
    platforms = lib.platforms.linux;
  };
in
if !stdenv.hostPlatform.isLinux then
  { inherit meta; }
else
  resources.overrideAttrs (old: {
    pname = "resources-compact-sidebar";
    patches = (old.patches or [ ]) ++ [
      # Groups processes by application on NixOS. Merged after 51.0.
      (fetchpatch2 {
        url = "https://gitlab.gnome.org/GNOME/Incubator/resources/-/commit/cd78ad44490dc5241135ebdd3625fcee8281930b.patch";
        hash = "sha256-TD9Z6ynFLQl0SPvKk+18xpBzL+fLk+AAjIhiXTuqsEM=";
      })
      ./compact-sidebar.patch
    ];
    meta = old.meta // {
      inherit (meta) description mainProgram;
      # Nixpkgs maintains the original package, not this variant.
      maintainers = [ ];
      teams = [ ];
    };
  })
