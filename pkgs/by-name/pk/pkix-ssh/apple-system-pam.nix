{
  fetchurl,
  runCommand,
  writeTextDir,
}:
let
  src = fetchurl {
    url = "https://codeload.github.com/apple-oss-distributions/OpenPAM/tar.gz/4109ed3e83de0ff27e0e5b8a2be9cf911ffda483";
    name = "apple-openpam-35.tar.gz";
    hash = "sha256-pqZeyjrGxWlVaim9F0HsgysqqocAXRjHbJBTQ35gzpM=";
  };
in
{
  headers = runCommand "apple-openpam-35-headers" { inherit src; } ''
    mkdir -p "$out"
    tar -xzf "$src" --wildcards --strip-components=2 -C "$out" '*/openpam/include/security/*.h'
    test -f "$out/include/security/pam_appl.h"
  '';
  # Nixpkgs' Apple SDK omits PAM. Link the daemon to the Apple system
  # library so macOS Remote Login account and session policy applies.
  linkerStub = writeTextDir "lib/libpam.tbd" ''
    --- !tapi-tbd
    tbd-version: 4
    targets: [ arm64-macos, x86_64-macos ]
    install-name: '/usr/lib/libpam.2.dylib'
    current-version: 3
    compatibility-version: 3
    exports:
      - targets: [ arm64-macos, x86_64-macos ]
        symbols: [ _pam_acct_mgmt, _pam_authenticate, _pam_chauthtok,
            _pam_close_session, _pam_end, _pam_get_item, _pam_getenvlist,
            _pam_open_session, _pam_putenv, _pam_set_item, _pam_setcred,
            _pam_start, _pam_strerror ]
    ...
  '';
}
