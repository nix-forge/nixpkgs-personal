{
  replaceVars,
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  fetchurl,
  colloid-icon-theme,
  papirus-icon-theme,
  gtk3,
  librsvg,
  python3,
  writeText,
  nativeArtwork ? { },
  # Directory of `<context>/<name>-symbolic.svg` files to use for the theme's
  # monochrome icons. Without it they come from the inherited themes.
  symbolicIcons ? null,
}:
let
  source = import ./source.nix;
  iconThemeName = "Noctalia-Apps-Dark";
  fallbackIconThemes = [
    colloid-icon-theme
    papirus-icon-theme
  ];
  artwork = lib.mapAttrs (_: item: {
    icon = fetchurl {
      url = "${item.baseUrl}/${item.iconPath}";
      hash = item.iconHash;
    };
    license = fetchurl {
      url = "${item.baseUrl}/${item.licensePath}";
      hash = item.licenseHash;
    };
  }) source.artwork;
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "noctalia-dark-app-icons";
  inherit (source) version;

  src = fetchFromGitHub {
    owner = "TaylanTatli";
    repo = "Sevi";
    inherit (source.sevi) rev hash;
  };

  strictDeps = true;
  dontConfigure = true;
  dontBuild = true;
  nativeBuildInputs = [
    gtk3
    librsvg
    (python3.withPackages (ps: [
      ps.defusedxml
      ps.pillow
    ]))
  ];
  propagatedBuildInputs = fallbackIconThemes;
  # Papirus propagates Breeze/Qt; this package contains only icon data.
  dontWrapQtApps = true;
  dontDropIconThemeCache = true;

  installPhase = ''
    source ${
      replaceVars ./scripts/install-phase.sh {
        inherit iconThemeName;
        inherit (finalAttrs) pname;
        index_theme = "${./index.theme}";
        colloid_icon_theme = colloid-icon-theme;
        colloid_icon_theme_src = colloid-icon-theme.src;
        papirus_icon_theme = papirus-icon-theme;
        papirus_icon_theme_src = papirus-icon-theme.src;
        t3code_icon = artwork.t3code.icon;
        t3code_license = artwork.t3code.license;
        vesktop_icon = artwork.vesktop.icon;
        vesktop_license = artwork.vesktop.license;
        feishin_icon = artwork.feishin.icon;
        feishin_license = artwork.feishin.license;
        marks = "${./marks}";
        native_artwork = writeText "native-app-artwork.json" (builtins.toJSON nativeArtwork);
        render_app_icons = "${./scripts/render_app_icons.py}";
        readme = "${./README.md}";
        add_symbolic_icons = "${./scripts/add_symbolic_icons.py}";
        draw_objects = "${./scripts/draw_objects.py}";
        symbolic_icons = lib.optionalString (symbolicIcons != null) "${symbolicIcons}";
      }
    }
  '';

  # This is a locally versioned composition, not a Sevi release. Source and
  # color changes need artwork/license review rather than unattended updates.
  passthru = {
    inherit iconThemeName fallbackIconThemes;
    seviRevision = source.sevi.rev;
  };

  meta = {
    sourceProvenance = [ lib.sourceTypes.fromSource ];
    description = "Rounded-square application icons, device and folder icons, and symbolic tray logos";
    homepage = "https://github.com/nix-forge/nixpkgs-personal";
    license =
      with lib.licenses;
      [
        cc-by-40
        cc-by-sa-40
        cc0
        gpl3Only
        mit
        mpl20
      ]
      ++ lib.optional (nativeArtwork != { }) lib.licenses.unfree;
    platforms = lib.platforms.linux;
  };
})
