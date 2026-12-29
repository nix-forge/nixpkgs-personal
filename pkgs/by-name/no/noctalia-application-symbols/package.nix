# The desktop's symbols for applications that ship icons of their own: a VS Code
# extension with a product icon theme, `gecko`, a style sheet for one browser, and
# `resources`, a directory of icons for GNOME Resources.
{
  lib,
  stdenvNoCC,
  callPackage,
  python3,
  unzip,
  vscode-utils,
  # The icon set of the shell and the icon theme.
  symbols ? callPackage ../noctalia-compact-controls/symbols { },
}:
let
  scripts = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.fileFilter (file: file.hasExt "py" || file.hasExt "toml") ./.;
  };

  build =
    {
      name,
      command,
      tools ? [ ],
      passthru ? { },
    }:
    stdenvNoCC.mkDerivation {
      inherit name passthru;
      # Phosphor's stroke sources, at the revision the icon set uses.
      inherit (symbols) src;
      strictDeps = true;
      dontConfigure = true;
      nativeBuildInputs = tools ++ [
        (python3.withPackages (ps: [
          ps.defusedxml
          ps.fonttools
          ps.skia-pathops
        ]))
      ];
      env = {
        PYTHONPATH = "${symbols.scripts}";
        PYTHONDONTWRITEBYTECODE = "1";
      };
      buildPhase = ''
        runHook preBuild
        ${command}
        runHook postBuild
      '';
      installPhase = ''
        runHook preInstall
        install -m644 LICENSE "$out/PHOSPHOR-LICENSE"
        runHook postInstall
      '';
      meta = {
        description = "Noctalia's symbols for applications with icons of their own";
        homepage = "https://github.com/phosphor-icons/core";
        license = with lib.licenses; [
          mit
          # The style sheets repeat rules of Firefox and Zen.
          mpl20
        ];
        platforms = lib.platforms.linux;
      };
    };

  extension = build {
    name = "noctalia-symbols-vscode";
    command = ''python ${scripts}/build_vscode.py . "$out"'';
  };

  # `icons.css` for the userChrome.css of this browser package, made from the style
  # sheets inside the package. Import it by its absolute path: it names its pictures so.
  gecko =
    browser:
    build {
      name = "noctalia-symbols-${lib.getName browser}";
      tools = [ unzip ];
      # Mozilla's archives start with their index, which unzip reports as a warning.
      command = ''
        for part in browser toolkit; do
          case $part in browser) file=browser/omni.ja ;; *) file=omni.ja ;; esac
          unzip -q -d "$TMPDIR/$part" ${browser}/lib/*/$file || [ $? -le 2 ]
        done
        python ${scripts}/build_gecko.py . "$out" "$TMPDIR/browser" "$TMPDIR/toolkit"
      '';
    };

  resources = build {
    name = "noctalia-symbols-resources";
    command = ''
      mkdir -p "$out"
      python ${scripts}/build_resources.py . "$out/icons"
    '';
  };
in
vscode-utils.buildVscodeExtension {
  pname = "noctalia-symbols";
  version = "1.0.0";
  src = extension;
  sourceRoot = extension.name;
  vscodeExtPublisher = "local";
  vscodeExtName = "noctalia-symbols";
  vscodeExtUniqueId = "local.noctalia-symbols";
  passthru = { inherit gecko resources; };
  inherit (extension) meta;
}
