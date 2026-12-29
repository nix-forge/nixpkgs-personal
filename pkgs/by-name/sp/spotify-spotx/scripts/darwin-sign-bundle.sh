# shellcheck shell=bash
# Nix builder/activation callers and rendered fragments provide external variables.
# shellcheck disable=SC2154
runHook preSignSpotifyBundle

app="$out/Applications/Spotify.app"
# Re-signing drops Spotify's Team ID, so hardened-runtime library validation
# rejects the bundle's own libraries. rcodesign keeps each helper's vendor
# entitlements, which rely on that Team ID, unless overridden by path.
helper="Contents/Frameworks/Spotify Helper"
@rcodesign@ sign \
  --code-signature-flags runtime \
  --entitlements-xml-file @entitlements@ \
  --entitlements-xml-file "$helper (GPU).app:@helperJitEntitlements@" \
  --entitlements-xml-file "$helper (Plugin).app:@helperEntitlements@" \
  --entitlements-xml-file "$helper (Renderer).app:@helperJitEntitlements@" \
  "$app"
test -s "$app/Contents/_CodeSignature/CodeResources"
# A helper added by a later Spotify release must not silently crash at launch.
for bundle in "$app"/Contents/Frameworks/*.app; do
  name="${bundle##*/}"
  @rcodesign@ print-signature-info "$bundle/Contents/MacOS/${name%.app}" |
    grep -F com.apple.security.cs.disable-library-validation >/dev/null || {
      echo "$name cannot load Spotify's bundled libraries after re-signing" >&2
      exit 1
    }
done

runHook postSignSpotifyBundle
