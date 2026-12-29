{
  lib,
  stdenv,
  callPackage,
  fetchurl,
  pkg-config,
  openssl,
  zlib,
  pam,
  libxcrypt,
}:

let
  applePam = callPackage ./apple-system-pam.nix { };
in
stdenv.mkDerivation (
  finalAttrs:
  {
    pname = "pkix-ssh";
    version = "20.1";

    src = fetchurl {
      urls = [
        "https://roumenpetrov.info/secsh/src/pkixssh-${finalAttrs.version}.tar.xz"
        "https://distfiles.gentoo.org/distfiles/16/pkixssh-${finalAttrs.version}.tar.xz"
      ];
      hash = "sha256-uYRBKzPAMyduu+Ne2KlKqQIiPl6jU0mftnxXztW5lFc=";
    };

    nativeBuildInputs = [ pkg-config ];
    buildInputs = [
      openssl
      zlib
    ]
    ++ lib.optionals stdenv.hostPlatform.isLinux [
      pam
      libxcrypt
    ];

    configureFlags = [
      "--disable-strip"
      "--with-privsep-path=/var/empty"
      "--with-privsep-user=${if stdenv.hostPlatform.isDarwin then "_sshd" else "sshd"}"
      "--with-default-path=/run/current-system/sw/bin:/usr/bin:/bin:/usr/sbin:/sbin"
      "--with-pam"
    ];

    postPatch = ''
      substituteInPlace Makefile.in \
        --replace-fail '$(MKDIR_P) -m 0755 $(DESTDIR)$(PRIVSEP_PATH)' '@:' \
        --replace-fail '-m 4711 $(STRIP_OPT) ssh-keysign' '-m 0711 $(STRIP_OPT) ssh-keysign'
    '';

    installTargets = [ "install-nokeys" ];
    enableParallelBuilding = true;
    doCheck = true;
    nativeCheckInputs = [ openssl ];
    # Login and certificate integration checks require a populated system account
    # database and an SSH test listener. Run portable upstream tests in the build.
    checkTarget = [
      "unit"
      "file-tests"
    ];

    meta = {
      description = "SSH client and server with X.509 and ML-DSA support";
      homepage = "https://roumenpetrov.info/secsh/";
      changelog = "https://roumenpetrov.info/secsh/#news";
      license = with lib.licenses; [
        bsd2
        bsd3
        isc
      ];
      mainProgram = "ssh";
      platforms = lib.platforms.linux ++ lib.platforms.darwin;
    };
  }
  // lib.optionalAttrs stdenv.hostPlatform.isDarwin {
    CPPFLAGS = "-I${applePam.headers}/include";
    LDFLAGS = "-L${applePam.linkerStub}/lib";
  }
)
