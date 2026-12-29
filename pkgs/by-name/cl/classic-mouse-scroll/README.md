# Classic Mouse Scroll app icon

The editable `AppIcon.icon` uses [Lucide's mouse symbol](https://github.com/lucide-icons/lucide/blob/bc3f40176b3c9a1a1a926652a1c4de414d8d6356/icons/mouse.svg).
The bundle's vector asset catalog lets macOS render the icon for its active
appearance. Older macOS releases can use the fallback from the same design.

Regenerate the archive with Xcode 27 or newer after editing the icon. Run
this from the package directory with `MACOSX_DEPLOYMENT_TARGET` set to the
package's deployment minimum and GNU tar and xz on `PATH`.

```sh
workdir=$(mktemp -d)
mkdir "$workdir/compiled"
xcrun actool AppIcon.icon --compile "$workdir/compiled" --platform macosx \
  --target-device mac --minimum-deployment-target "$MACOSX_DEPLOYMENT_TARGET" \
  --app-icon AppIcon --optimization space \
  --output-partial-info-plist "$workdir/icon-info.plist"
tar --format=ustar --sort=name --mtime=@1 --owner=0 --group=0 --numeric-owner \
  -C "$workdir/compiled" -cf - AppIcon.icns Assets.car | xz -T1 -9e \
  > compiled-app-icon.tar.xz
```
