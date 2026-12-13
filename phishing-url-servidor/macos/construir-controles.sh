#!/bin/bash
set -euo pipefail
umask 077

source_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
repo_dir=$(CDPATH='' cd -- "$source_dir/../.." && pwd)
destination=${1:-"$HOME/Desktop"}
artwork="$repo_dir/phishing-url-app/assets/images/app_icon.png"
working_dir=$(mktemp -d)
trap 'find "$working_dir" -depth -delete' EXIT
mkdir -p "$destination"

xcrun swiftc -O -framework AppKit "$source_dir/Control.swift" -o "$working_dir/LinkShieldControl"
xcrun swiftc -O -framework AppKit "$source_dir/Icon.swift" -o "$working_dir/LinkShieldIcon"

for action in start stop; do
    if [[ "$action" == start ]]; then title='Iniciar demo LinkShield'; else title='Detener demo LinkShield'; fi
    app="$working_dir/$title.app"
    iconset="$working_dir/$action.iconset"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$iconset"
    "$working_dir/LinkShieldIcon" "$artwork" "$action" "$working_dir/$action.png"
    for points in 16 32 128 256 512; do
        sips -z "$points" "$points" "$working_dir/$action.png" \
            --out "$iconset/icon_${points}x${points}.png" >/dev/null
        doubled=$((points * 2))
        sips -z "$doubled" "$doubled" "$working_dir/$action.png" \
            --out "$iconset/icon_${points}x${points}@2x.png" >/dev/null
    done
    iconutil -c icns "$iconset" -o "$app/Contents/Resources/LinkShield.icns"
    install -m 755 "$working_dir/LinkShieldControl" "$app/Contents/MacOS/LinkShieldControl"
    /usr/bin/python3 - "$app/Contents/Info.plist" "$title" "$action" <<'PY'
import plistlib
import sys

path, title, action = sys.argv[1:]
with open(path, "wb") as output:
    plistlib.dump({
        "CFBundleName": title,
        "CFBundleDisplayName": title,
        "CFBundleIdentifier": f"cl.linkshield.demo.{action}",
        "CFBundleExecutable": "LinkShieldControl",
        "CFBundlePackageType": "APPL",
        "CFBundleIconFile": "LinkShield",
        "CFBundleVersion": "1",
        "CFBundleShortVersionString": "1.0",
        "LSUIElement": True,
        "LinkShieldAction": action,
        "NSLocalNetworkUsageDescription": "LinkShield verifica el acceso HTTPS de la máquina virtual Ubuntu.",
    }, output)
PY
    codesign --force --sign - "$app"
    ditto "$app" "$destination/$title.app"
    codesign --verify --strict "$destination/$title.app"
done
