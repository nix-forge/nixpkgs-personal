{
  lib,
  ccacheStdenv,
  callPackage,
  stdenv,
  noctalia,
  # Upstream's unit tests are about a quarter of the compile time, so a normal
  # build leaves them to `tests.unit`.
  withTests ? false,
}:
let
  symbols = callPackage ./symbols { };
  # The NixOS snowflake among the symbols.
  symbolLicenses = [ lib.licenses.cc-by-40 ];
  meta = {
    description = "Noctalia with a content-fitted launcher and compact quick controls";
    homepage = "https://github.com/noctalia-dev/noctalia";
    license =
      with lib.licenses;
      [
        mit
        asl20
      ]
      ++ symbolLicenses;
    platforms = lib.platforms.linux;
  };
  # Reuses unchanged object files across patch changes. It compiles as usual
  # where the sandbox has no writable cache directory (see programs.ccache).
  cachedStdenv = ccacheStdenv.override {
    inherit stdenv;
    extraConfig = ''
      export CCACHE_DIR=/var/cache/ccache
      export CCACHE_COMPILERCHECK=string:${stdenv.cc.cc}
      export CCACHE_SLOPPINESS=random_seed
      export CCACHE_COMPRESS=1
      export CCACHE_MAXSIZE=10G
      export CCACHE_UMASK=007
      if [ ! -w "$CCACHE_DIR" ]; then export CCACHE_DISABLE=1; fi
    '';
  };
  build =
    tests:
    (noctalia.override { stdenv = cachedStdenv; }).overrideAttrs (old: {
      pname = "noctalia-compact-controls";
      # Written against 5.8.0. Each file belongs to one patch, so an area can be
      # updated on its own; the shell only compiles with the whole series.
      patches =
        (old.patches or [ ])
        ++ [
          ./install-paths-header.patch
          # Metrics, colours, controls and shared parts that every surface uses.
          ./design-system.patch
          ./symbols.patch
          # One Liquid Glass contract: a surface names its role and paints a key.
          ./glass.patch
          # Panel placement, configuration keys and application wiring.
          ./panels.patch
        ]
        # One patch per surface area.
        ++ [
          ./launcher.patch
          ./control-center.patch
          ./notifications.patch
          ./osd.patch
          ./menu-bar.patch
          ./session.patch
          ./settings.patch
          ./desktop.patch
          # `noctalia-login`: the session lock and the login screen, a program of its own.
          ./login.patch
        ];
      doCheck = tests;
      mesonFlags = lib.filter (flag: !lib.hasPrefix "-Dtests=" flag) (old.mesonFlags or [ ]) ++ [
        (lib.mesonEnable "tests" tests)
      ];
      passthru = (old.passthru or { }) // {
        # The icon set, for other parts of the desktop: `icons` in its output is a
        # freedesktop symbolic theme, `install-symbol-font` patches a Tabler font.
        inherit symbols;
        tests = (old.passthru.tests or { }) // {
          unit = build true;
        };
      };
      postPatch = (old.postPatch or "") + ''
        ${lib.getExe symbols} lib/assets/fonts/noctalia-tabler.ttf lib/assets/fonts/tabler.json
        install -m644 ${symbols}/share/doc/noctalia-symbols/PHOSPHOR-LICENSE \
          lib/assets/fonts/phosphor-icons-license.txt
        install -m644 ${symbols}/share/doc/noctalia-symbols/NIXOS-SNOWFLAKE-ATTRIBUTION \
          lib/assets/fonts/nixos-snowflake-attribution.txt
      '';
      meta = (old.meta or { }) // {
        inherit (meta) description;
        license = lib.toList (old.meta.license or [ ]) ++ symbolLicenses;
        # Nixpkgs maintains the original package, not this variant.
        maintainers = [ ];
        teams = [ ];
      };
    });
in
if !stdenv.hostPlatform.isLinux then { inherit meta; } else build withTests
