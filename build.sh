#!/bin/bash
# Compila sem projeto do Xcode: build.sh appletvos | appletvsimulator
set -euo pipefail
sdk=${1:-appletvos}; out=build/$sdk/KaraokeTV.app; rm -rf "$out"; mkdir -p "$out"
if [ "$sdk" = appletvos ]; then target=arm64-apple-tvos16.0; platform=AppleTVOS; else target=$(uname -m)-apple-tvos16.0-simulator; platform=AppleTVSimulator; fi
xcrun -sdk "$sdk" clang -target "$target" -fobjc-arc -O2 -Wall -Wno-objc-method-access -framework UIKit -framework Foundation -framework AVFoundation -framework CoreGraphics App/main.m -o "$out/KaraokeTV"
cp App/teste.js "$out/"; cp App/Info.plist "$out/Info.plist"; pb=/usr/libexec/PlistBuddy; v=$(xcrun -sdk "$sdk" --show-sdk-version); b=$(xcrun -sdk "$sdk" --show-sdk-build-version)
for kv in "CFBundleSupportedPlatforms array" "CFBundleSupportedPlatforms:0 string $platform" "DTPlatformName string $sdk" "DTPlatformVersion string $v" "DTSDKName string $sdk$v" "DTSDKBuild string $b" "DTPlatformBuild string $b"; do $pb -c "Add :$kv" "$out/Info.plist"; done
# Ícone em camadas e imagem de topo.
xcrun actool App/Assets.xcassets --compile "$out" --platform "$sdk" --minimum-deployment-target 16.0 --target-device tv --app-icon Marca --output-partial-info-plist "build/$sdk/icone.plist" --errors --warnings --output-format human-readable-text
$pb -c "Merge build/$sdk/icone.plist" "$out/Info.plist"; $pb -c "Print" "$out/Info.plist"; ls "$out"; test -f "$out/Assets.car"
printf 'APPL????' > "$out/PkgInfo"
if [ "$sdk" = appletvos ]; then rm -rf build/ipa; mkdir -p build/ipa/Payload; cp -R "$out" build/ipa/Payload/; (cd build/ipa && zip -qr ../KaraokeTV.ipa Payload); else codesign -s - --force "$out"; fi
