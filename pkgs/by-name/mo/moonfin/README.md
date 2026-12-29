# Moonfin

The `moonfin` package preserves the signed upstream macOS app under
`Applications/Moonfin.app`. On Linux, use the `moonfin` that Nixpkgs builds from
source; this overlay leaves it unchanged.

Moonfin's Seerr feature uses the Moonbase plugin on the Jellyfin server. Each
user signs in once under Settings > Integrations > Seerr. Keep that session in
Moonfin's private application data rather than a Nix derivation. Package
updates follow the pin in `source.nix`, not an in-app download.

Run `python3 update.py --dry-run` from the development shell to preview a
stable release, then `python3 update.py` to refresh the version, asset URL and
hash together. The selected release must contain the expected macOS asset.
Build on macOS before accepting an update.

Upstream releases: <https://github.com/Moonfin-Client/Moonfin-Core/releases>
