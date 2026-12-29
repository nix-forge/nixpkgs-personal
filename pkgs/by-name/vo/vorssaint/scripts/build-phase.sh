# shellcheck shell=bash
# Nix supplies builder variables and template rendering outputs.
# shellcheck disable=SC2154
runHook preBuild

buildDir="$PWD/build"
mkdir -p "$buildDir"
mkdir -p "$buildDir/swift-modules/sqlite" \
  "$buildDir/swift-modules/fan-helper" \
  "$buildDir/swift-modules/now-playing"
# The higher of upstream's minimum and the Nixpkgs default. The script writes
# it back so the installed property list states what the binaries need.
minimumMacOS=$(python3 @deploymentTarget@ Resources/Info.plist "$MACOSX_DEPLOYMENT_TARGET")
export MACOSX_DEPLOYMENT_TARGET="$minimumMacOS"
swiftTarget="@swiftArch@-apple-macosx$minimumMacOS"

# Preserve the SDK module identity and supply only its omitted SQLite headers.
sqliteOverlay="$buildDir/sqlite-headers.json"
python3 @sqliteOverlay@ "$SDKROOT" "@sqliteHeaders@" "$sqliteOverlay"
# Framework, helper and adapter compilations own separate module caches.
sqliteFlags=(
  -module-cache-path "$buildDir/swift-modules/sqlite"
  -Xcc -ivfsoverlay -Xcc "$sqliteOverlay"
  -L "@sqliteLibraryPath@" -lsqlite3
  -Xlinker -rpath -Xlinker "@sqliteLibraryPath@"
)
swiftc -target "$swiftTarget" \
  "${sqliteFlags[@]}" @sqliteCheck@ -o "$buildDir/check-sqlite"
"$buildDir/check-sqlite"

# Compile the same C targets as the pinned upstream build before linking Swift.
mkdir -p "$buildDir/recorder-gif-codec"
"$CC" -O3 -std=c99 -target "$swiftTarget" -isysroot "$SDKROOT" \
  -c Sources/RecorderGIFCodec/RecorderGIFCodec.c -o "$buildDir/recorder-gif-codec/RecorderGIFCodec.o"
"$CC" -O3 -std=c99 -target "$swiftTarget" -isysroot "$SDKROOT" \
  -c Sources/RecorderGIFCodec/vendor/cgif/cgif_raw.c -o "$buildDir/recorder-gif-codec/cgif_raw.o"

macroFlags=(@macroFlags@)

# Upstream deliberately builds with a plain swiftc invocation. Keep the
# source discovery explicit and deterministic, while excluding no sources:
# every file under Sources/Vorssaint belongs to the app target.
appSources=()
while IFS= read -r sourceFile; do
  appSources+=("$sourceFile")
done < <(find Sources/Vorssaint -type f -name '*.swift' | sort)
swiftc -O -target "$swiftTarget" \
  -I Sources/VMStatisticsCompat -I Sources/HIDEventSystem \
  -I Sources/CoreAudioTapCompat -I Sources/RecorderGIFCodec "${macroFlags[@]}" \
  "${sqliteFlags[@]}" "${appSources[@]}" \
  "$buildDir/recorder-gif-codec/RecorderGIFCodec.o" "$buildDir/recorder-gif-codec/cgif_raw.o" \
  -o "$buildDir/PersonalMonitor"

# Native 5.10 and 6.3 checks found a smaller helper with WMO.
swiftc -O -whole-module-optimization -target "$swiftTarget" \
  -module-cache-path "$buildDir/swift-modules/fan-helper" \
  Sources/Vorssaint/Services/FanControl/FanControlSupport.swift \
  Sources/Vorssaint/Services/FanControl/FanControlXPC.swift \
  Sources/Vorssaint/Services/SystemMonitor/SMCClient.swift \
  Sources/Vorssaint/Services/Metrics/TemperatureSensorSelector.swift \
  Sources/Vorssaint/Services/FanControl/FanControlHardware.swift \
  Sources/FanControlHelper/main.swift \
  -o "$buildDir/io.github.ianhollow.personalmonitor.fan-control"
"$buildDir/io.github.ianhollow.personalmonitor.fan-control" --selftest

swiftc -O -target "$swiftTarget" \
  -module-cache-path "$buildDir/swift-modules/now-playing" \
  -emit-library -module-name PersonalMonitorNowPlaying \
  -Xlinker -install_name \
  -Xlinker "$out/Applications/PersonalMonitor.app/Contents/Frameworks/libPersonalMonitorNowPlaying.dylib" \
  Sources/NowPlayingAdapter/NowPlayingAdapter.swift \
  Sources/NowPlayingAdapter/NowPlayingQueue.swift \
  Sources/NowPlayingAdapter/NowPlayingSelection.swift \
  Sources/Vorssaint/Services/Notch/NotchPlaybackSource.swift \
  Sources/Vorssaint/Services/Notch/NotchPlaybackCommand.swift \
  -o "$buildDir/libPersonalMonitorNowPlaying.dylib"

# AppKit templates discard RGB, so never derive these from the opaque app tile.
magick -background none @menu_icon_svg@ -resize 26x20 \
  "$buildDir/MenuBarIcon.png"
magick -background none @menu_icon_svg@ -resize 52x40 \
  "$buildDir/MenuBarIcon@2x.png"
# SwiftUI renders BrandMark as a tinted template, using only its alpha channel.
# Share the unbacked monitor glyph, rather than the solid application tile.
# Rasterize the small menu SVG at header resolution before resizing it.
magick -density 2400 -background none @menu_icon_svg@ -resize 640x "$buildDir/BrandMark.png"

runHook postBuild
