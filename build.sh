#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
kind="${1:-}"
plist() { /usr/libexec/PlistBuddy -c "$2" "$1"; }

make_app() {
    local binary=$1 name=$2 id=$3 app="build/$2.app"
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp "$binary" "$app/Contents/MacOS/"
    cp Resources/Info.plist "$app/Contents/"
    cp Resources/AppIcon.icns "$app/Contents/Resources/"
    plist "$app/Contents/Info.plist" "Set CFBundleIdentifier $id"
    plist "$app/Contents/Info.plist" "Set CFBundleExecutable $(basename "$binary")"
    plist "$app/Contents/Info.plist" "Set CFBundleName $name"
    plist "$app/Contents/Info.plist" "Set CFBundleDisplayName $name"
    codesign --force --sign - --identifier "$id" --requirements "=designated => identifier \"$id\"" "$app"
    echo "Built $app"
}

id=$(plist Resources/Info.plist "Print CFBundleIdentifier")
version=$(plist Resources/Info.plist "Print CFBundleShortVersionString")

case "$kind" in
"")
    swift build -c release --product Audly
    make_app .build/release/Audly Audly "$id"
    ;;
check)
    swift build -c release --product AudlyCheck
    make_app .build/release/AudlyCheck "Audly Check" "$id.check"
    ;;
universal | dmg)
    pids=()
    for chip in arm64 x86_64; do
        swift build -c release --product Audly --triple "$chip-apple-macosx14.0" --scratch-path ".build/$chip" & pids+=($!)
    done
    for pid in "${pids[@]}"; do wait "$pid"; done
    mkdir -p .build/universal
    lipo -create .build/{arm64,x86_64}/release/Audly -output .build/universal/Audly
    make_app .build/universal/Audly Audly "$id"
    ;;
*)
    echo "Usage: ./build.sh [universal | dmg | check]"
    exit 64
    ;;
esac

if [ "$kind" = dmg ]; then
    [ -n "$(plist Resources/Info.plist "Print AudlyRepository")" ] || echo "AudlyRepository in Resources/Info.plist is empty: this build can't check for updates"
    image="build/Audly-$version.dmg"
    folder=.build/dmg
    rm -rf "$folder" "$image"
    mkdir -p "$folder/.background"
    cp -R build/Audly.app "$folder/"
    ln -s /Applications "$folder/Applications"
    cp Resources/dmg/background.tiff "$folder/.background/"
    cp Resources/dmg/DS_Store "$folder/.DS_Store"
    hdiutil create -quiet -volname Audly -srcfolder "$folder" -fs HFS+ -format UDZO "$image"
    echo "Built $image"
fi
