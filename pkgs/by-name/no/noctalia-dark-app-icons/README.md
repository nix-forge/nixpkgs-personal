# Noctalia dark application icons

An application icon overlay with a shared charcoal tile and individually sized
app marks. The vector tiles use the same silhouette and subtle rim at dock and
launcher sizes. The theme inherits Colloid, Papirus and hicolor. It also draws the
devices, the trash and the folder symbols, and one-colour tray logos. Any
freedesktop icon-theme consumer can use it.

Select `Noctalia-Apps-Dark` as the icon theme wherever this artwork is wanted.
The desktop configuration owns theme selection. The package does not modify
desktop entries, user settings or system services.

## Artwork and licenses

- [Colloid](https://github.com/vinceliuice/Colloid-icon-theme) follows the
  consumer's pinned Nixpkgs. The package extracts selected foreground artwork
  for the dark tiles, and its plain folder and blank page for the folder and file
  icons listed below. Zen uses ivory rings, matching its app identity. The license
  is installed as `COLLOID-LICENSE`.
- ChatGPT comes from
  [Sevi](https://github.com/TaylanTatli/Sevi/tree/73bcbd5991ed7b9270fbe7d3944ac24208e6b726).
  Sevi credits Taylan Tatli, Reversal by yeyushengfan258 and Luv by Uri Herrera.
  Its license is CC-BY-SA-4.0; its README also identifies the Reversal base as
  GPL-3.0. `SEVI-LICENSE` and `SEVI-AUTHORS` accompany the installed artwork.
  The ChatGPT knot sits on the shared tile.
- The NixOS snowflake is by Tim Cuthbertson and the NixOS contributors
  ([nixos-artwork](https://github.com/NixOS/nixos-artwork), CC-BY-4.0). The tile
  keeps its colours; the system symbol is redrawn in one colour.
- [T3 Code's MIT-licensed artwork](https://github.com/pingdotgg/t3code/tree/v0.1.8/assets/prod)
  keeps its original wordmark on the standard charcoal tile. The license is
  installed as `T3CODE-LICENSE`.
- [Vesktop](https://github.com/Vencord/Vesktop/blob/v1.6.9/build/icon.svg) uses
  its upstream pink VC mark. The license is installed as `VESKTOP-LICENSE`.
- [Feishin](https://github.com/jeffvli/feishin/blob/v1.17.0/media/feishin.icon/Assets/feishin.svg)
  uses its upstream mark in a light fill. The license is installed as
  `FEISHIN-LICENSE`.
- Calendar, Papers, Calculator, and Blueman use original vector marks from
  `marks/`. Papers keeps its folded pages and reading glasses, and Calendar uses a
  date grid.
- `marks/brands/` holds application marks with their source noted in each file:
  Bitwarden, Jellyfin, OBS Studio, Signal, Spotify and Steam from
  [Simple Icons](https://github.com/simple-icons/simple-icons) 15.22.0 (CC0-1.0);
  the hand of [Handy](https://github.com/cjpais/Handy) (MIT, `HANDY-LICENSE`);
  [Satty](https://github.com/gabm/Satty) (MPL-2.0, `SATTY-LICENSE`);
  [CoolerControl](https://gitlab.com/coolercontrol/coolercontrol), Vesktop and
  LizardByte Sunshine (GPL-3.0, `GPL-3.0-LICENSE`). OBS has a heavier ring and arms than the original,
  so that they survive at dock and tray size.
- Settings, viewers, GNOME utilities and other apps whose artwork is a full tile
  or a light sheet show one [Phosphor](https://github.com/phosphor-icons/core)
  symbol in a single colour, from `marks/phosphor/`. The table is
  `SYMBOL_ICONS` in `scripts/render_app_icons.py`. The MIT license is installed
  as `PHOSPHOR-LICENSE`.
- The [Papirus Development Team](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme)
  supplies the Bitwarden shield, the Steam and Helium marks and the disk usage
  chart. Its GPL-3.0 license is installed as `PAPIRUS-LICENSE`.

`APP_ALIASES` in `scripts/render_app_icons.py` gives a tile the other names that
desktop entries, window classes and older themes use for the same application.

## Size of the marks

No mark has a size of its own. The build measures the solid shape of each one,
centres it on the tile and scales it to the same optical size: a full disc or
square takes 64.5% of the tile face, open drawings up to a tenth more, and no side
more than 76%. Change these in `render_app_icons.py` for all of them.

## Tray logos

`TRAY_SYMBOLS` in the same script draws one-colour logos as
`<icon name>-symbolic`. Noctalia's `icon_type = "symbolic"` prefers that name for
any tray item that it can match to a desktop entry, also when the application sends
pixels. It hides changes of the application's own icon; list applications whose
icon shows a state in `icon_override_blacklist`. For OBS the theme then has
`obs-tray`, `obs-tray-active` and `obs-tray-paused`.

A workstation can supply `nativeArtwork` as a mapping from icon names to PNG or
SVG files in its application packages. The build removes transparent margins and
centers the unchanged mark on the tile; artwork that already fills its own tile
is clipped to the shared silhouette instead. This follows the workstation's browser package
updates. The software vendor's terms apply to its icon.

## Symbolic icons

`symbolicIcons` takes a directory of `<context>/<name>-symbolic.svg` files. The
theme then serves them to GTK and Qt applications ahead of the inherited themes'
symbols, so toolbars and sidebars can match the desktop shell. It also links
Colloid's coloured folders, file types and devices, because GTK would otherwise
prefer an outline here to a coloured icon in an inherited theme.
`scripts/draw_objects.py` then replaces the devices, the trash and the server with
original drawings in one style and without vendor hardware or logos, presses
Phosphor symbols into the folders, and adds pages for Nix and TOML files. A device
that Colloid adds later stops the build until the script has a drawing for it. The
symbols'
license is the supplier's. Without the argument the theme has no general symbolic icons of
its own.

## Maintenance

`source.nix` pins Sevi and the independent upstream artwork and license files.
Colloid and Papirus follow the consumer's Nixpkgs revision. The local package
version tracks changes to this composition. New sources need an artwork and
license review. The build fails if a selected SVG layer is missing or ambiguous.

Compute Sevi's unpacked source hash on a case-sensitive filesystem using the
package's fetcher. Its icon aliases include names differing only by case.
Case-insensitive extraction loses aliases and produces a different hash; that
hash does not describe the complete upstream source. The pinned hash retains
every alias, as required by the Linux build.

The build creates the icon cache after installing the artwork and aliases.
Recheck the silhouettes, mark identities, and contrast at dock size when
updating the source artwork or paint.
