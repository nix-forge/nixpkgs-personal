# shellcheck shell=bash
# Nix supplies builder variables and template rendering outputs.
# shellcheck disable=SC2154
runHook preInstall

icons="$out/share/icons/@iconThemeName@"
docs="$out/share/doc/@pname@"
mkdir -p "$icons/scalable/apps" "$icons/scalable/status" "$docs"
install -m644 @index_theme@ "$icons/index.theme"

python3 @render_app_icons@ "$icons/scalable/apps" "$icons/scalable/status" \
  @colloid_icon_theme@/share/icons/Colloid-Dark/apps/scalable \
  @papirus_icon_theme@/share/icons/Papirus/64x64/apps \
  src/apps/scalable/chat-gpt.svg @t3code_icon@ @vesktop_icon@ @feishin_icon@ @marks@ @native_artwork@

symbolicIcons="@symbolic_icons@"
if [[ -n "$symbolicIcons" ]]; then
  python3 @add_symbolic_icons@ "$icons" "$symbolicIcons" \
    @colloid_icon_theme@/share/icons/Colloid-Dark
  # The devices, trash and folders linked above, in this theme's own drawing.
  python3 @draw_objects@ "$icons" @marks@/phosphor \
    @colloid_icon_theme@/share/icons/Colloid-Dark/apps/scalable/nix-snowflake.svg
fi

install -m644 LICENSE "$docs/SEVI-LICENSE"
install -m644 AUTHORS "$docs/SEVI-AUTHORS"
install -m644 @colloid_icon_theme_src@/LICENSE "$docs/COLLOID-LICENSE"
install -m644 @papirus_icon_theme_src@/LICENSE "$docs/PAPIRUS-LICENSE"
install -m644 @t3code_license@ "$docs/T3CODE-LICENSE"
install -m644 @vesktop_license@ "$docs/VESKTOP-LICENSE"
install -m644 @feishin_license@ "$docs/FEISHIN-LICENSE"
install -m644 @marks@/phosphor/LICENSE "$docs/PHOSPHOR-LICENSE"
install -m644 @marks@/brands/GPL-3.0-LICENSE "$docs/GPL-3.0-LICENSE"
install -m644 @marks@/brands/HANDY-LICENSE "$docs/HANDY-LICENSE"
install -m644 @marks@/brands/SATTY-LICENSE "$docs/SATTY-LICENSE"
install -m644 @readme@ "$docs/README.md"
gtk-update-icon-cache --force "$icons"

runHook postInstall
