#!/usr/bin/env bash
# Regenerates every platform's app icon from tool/app_icon/render_icon.swift.
# Needs macOS (Swift + AppKit), Ruby and Flutter.
set -euo pipefail
cd "$(dirname "$0")/../.."

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
swiftc -O tool/app_icon/render_icon.swift -o "$tmp/render"
r() { "$tmp/render" "$@"; }

# Sources for flutter_launcher_icons (iOS, Android).
r square 1024 assets/icon/icon.png
r foreground 1024 assets/icon/icon_foreground.png
launch=ios/Runner/Assets.xcassets/LaunchImage.imageset
r launch 72 "$launch/LaunchImage.png"
r launch 144 "$launch/LaunchImage@2x.png"
r launch 216 "$launch/LaunchImage@3x.png"

# macOS: drawn per size so small sizes stay crisp.
mac=macos/Runner/Assets.xcassets/AppIcon.appiconset
for s in 16 32 64 128 256 512 1024; do r macos "$s" "$mac/app_icon_$s.png"; done

# Windows.
for s in 16 24 32 48 64 128 256; do r rounded "$s" "$tmp/win_$s.png"; done
# Store the original PNGs in a single ICO with a 16-byte directory entry per size.
/usr/bin/ruby - "$tmp"/win_{16,24,32,48,64,128,256}.png <<'RUBY'
images = ARGV.map { |path| File.binread(path) }
directory = [0, 1, images.size].pack('v3')
offset = 6 + 16 * images.size
images.each do |png|
  size = png[16, 4].unpack1('N') % 256 # ICO uses 0 for 256px.
  directory << [size, size, 0, 0, 1, 32, png.size, offset].pack('C4v2V2')
  offset += png.size
end
File.binwrite('windows/runner/resources/app_icon.ico', directory + images.join)
RUBY

# Web.
r rounded 32 web/favicon.png
r square 192 web/icons/Icon-192.png
r square 512 web/icons/Icon-512.png
r maskable 192 web/icons/Icon-maskable-192.png
r maskable 512 web/icons/Icon-maskable-512.png

dart run flutter_launcher_icons
