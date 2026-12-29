# The desktop's icon set: Phosphor redrawn at one weight, plus the status symbols
# in drawn.py. Built once and shared by the shell font and the icon theme.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  python3,
}:
let
  python = python3.withPackages (ps: [
    ps.defusedxml
    ps.fonttools
    ps.skia-pathops
  ]);
in
stdenvNoCC.mkDerivation {
  pname = "noctalia-symbols";
  version = "1.0.0";

  # Phosphor's stroke sources; its fonts and packages ship outlined shapes only.
  src = fetchFromGitHub {
    owner = "phosphor-icons";
    repo = "core";
    # Main branch, 2026-01-06
    rev = "2b75f3ad12b420c9504ef05df8d2564a28f8500e";
    hash = "sha256-aasAz4rTllySAxSvYORu+jIKqbqPIFCDM6s8pkNiW2o=";
  };

  strictDeps = true;
  nativeBuildInputs = [
    makeWrapper
    python
  ];
  dontConfigure = true;

  scripts = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.fileFilter (file: file.hasExt "py" || file.hasExt "toml") ./.;
  };

  buildPhase = ''
    runHook preBuild
    PYTHONDONTWRITEBYTECODE=1 python "$scripts/build_symbols.py" . build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/noctalia-symbols"
    cp -r build/icons "$out/icons"
    install -m644 build/shell-glyphs.json "$out/share/noctalia-symbols/"
    install -D -m644 LICENSE "$out/share/doc/noctalia-symbols/PHOSPHOR-LICENSE"
    install -m644 ${./NIXOS-SNOWFLAKE-ATTRIBUTION} \
      "$out/share/doc/noctalia-symbols/NIXOS-SNOWFLAKE-ATTRIBUTION"
    makeWrapper ${lib.getExe python} "$out/bin/install-symbol-font" \
      --add-flags "$scripts/install_font.py $out/share/noctalia-symbols/shell-glyphs.json"
    runHook postInstall
  '';

  meta = {
    description = "Icon set shared by the Noctalia shell and the desktop icon theme";
    homepage = "https://github.com/phosphor-icons/core";
    # The system symbol is the NixOS logo.
    license = with lib.licenses; [
      mit
      cc-by-40
    ];
    mainProgram = "install-symbol-font";
    platforms = lib.platforms.linux;
  };
}
