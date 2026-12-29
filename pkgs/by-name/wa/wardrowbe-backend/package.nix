{
  callPackage,
  replaceVars,
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  fetchPypi,
  python3,
  makeWrapper,
}:
let
  source = import ./source.nix;
  # ARQ is not yet in nixpkgs and requires Redis below version 6. Keep both
  # recipes out of the Python package set: overriding its Redis client changes
  # pip, and with it every package built from source, so none of them could come
  # from the binary cache. Retire both when nixpkgs provides ARQ.
  queueClient =
    ps:
    if ps ? arq then
      [
        ps.arq
        ps.redis
      ]
    else
      let
        redis = ps.buildPythonPackage rec {
          pname = "redis";
          version = source.redisVersion;
          pyproject = true;
          src = fetchPypi {
            inherit pname version;
            hash = source.redisHash;
          };
          build-system = [ ps.setuptools ];
          dependencies = [ ps.pyjwt ];
          pythonImportsCheck = [
            "redis"
            "redis.asyncio"
          ];
          doCheck = false; # PyPI source omits the integration test suite.
        };
        arq = ps.buildPythonPackage rec {
          pname = "arq";
          version = source.arqVersion;
          pyproject = true;
          src = fetchPypi {
            inherit pname version;
            hash = source.arqHash;
          };
          build-system = [ ps.hatchling ];
          dependencies = [
            ps.click
            ps.hiredis
            redis
          ];
          pythonImportsCheck = [
            "arq"
            "arq.cli"
            "arq.worker"
          ];
          doCheck = false; # Integration suite needs a running Redis server.
        };
      in
      [
        arq
        redis
      ];
  pythonEnv = python3.withPackages (
    ps:
    (with ps; [
      fastapi
      uvicorn
      python-multipart
      sqlalchemy
      asyncpg
      alembic
      pydantic
      pydantic-settings
      email-validator
      pyjwt
      cryptography
      httpx
      certifi
      pillow
      pillow-heif
      apscheduler
      aiosmtplib
      tenacity
      python-dateutil
      imagehash
      rembg
    ])
    ++ queueClient ps
    ++ ps.uvicorn.optional-dependencies.standard
    ++ ps.sqlalchemy.optional-dependencies.asyncio
  );
in
assert lib.assertMsg (lib.versionAtLeast python3.pkgs.certifi.version "2026.10.23")
  "Wardrowbe requires Nixpkgs Certifi 2026.10.23+";
assert lib.assertMsg (lib.versionAtLeast python3.pkgs.sqlalchemy.version "2.1.9")
  "Wardrowbe requires Nixpkgs SQLAlchemy 2.1.9+";
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "wardrowbe-backend";
  inherit (source) version;
  strictDeps = true;
  src = fetchFromGitHub {
    owner = "Anyesh";
    repo = "wardrowbe";
    inherit (source) rev;
    inherit (source) hash;
  };
  patches = [
    ./ai-providers.patch
    ./planning.patch
  ];
  nativeBuildInputs = [ makeWrapper ];
  passthru.pythonEnvironment = pythonEnv;
  dontBuild = true;
  installPhase = ''
    source ${replaceVars ./scripts/install-phase.sh { inherit pythonEnv; }}
  '';
  passthru.updateScript = [
    (lib.getExe (callPackage ./update.nix { }))
    "--source-directory"
    (builtins.unsafeDiscardStringContext (toString ./.))
  ];
  meta = {
    description = "Wardrowbe wardrobe planner API and background workers";
    homepage = "https://github.com/Anyesh/wardrowbe";
    changelog = "https://github.com/Anyesh/wardrowbe/releases/tag/wardrowbe-v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "wardrowbe-backend";
    platforms = lib.platforms.linux;
    sourceProvenance = [ lib.sourceTypes.fromSource ];
  };
})
