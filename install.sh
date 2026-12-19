#!/bin/sh
set -eu
cd "$(dirname "$0")"

name='Helium Profile Helper'
label=com.dev.Helium-Profile-Helper
domain="gui/$(id -u)"
app="$HOME/Applications/$name.app"
agent="$HOME/Library/LaunchAgents/$label.plist"
revision=$(git rev-parse --verify HEAD)

xcodebuild -quiet -project "$name.xcodeproj" -scheme "$name" -configuration Release \
    SOURCE_REVISION="$revision" \
    -destination "platform=macOS,arch=$(uname -m)" DSTROOT="$HOME" INSTALL_PATH=/Applications \
    INSTALL_OWNER="$(id -un)" INSTALL_GROUP="$(id -gn)" install
codesign --verify "$app"
mkdir -p "$HOME/Library/LaunchAgents"
if launchctl print "$domain/$label" >/dev/null 2>&1; then
    launchctl bootout "$domain/$label"
fi
plutil -create xml1 "$agent"
plutil -insert Label -string "$label" "$agent"
plutil -insert ProgramArguments -array "$agent"
plutil -insert ProgramArguments.0 -string "$app/Contents/MacOS/$name" "$agent"
plutil -insert KeepAlive -bool YES "$agent"
plutil -insert LimitLoadToSessionType -string Aqua "$agent"
launchctl bootstrap "$domain" "$agent"
echo "Started $name. Allow it in System Settings > Privacy & Security > Accessibility."
