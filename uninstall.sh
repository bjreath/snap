#!/bin/zsh
set -euo pipefail

launchctl bootout "gui/$(id -u)/local.snap" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/local.snap.plist"
rm -rf "$HOME/Applications/Snap.app"
echo "Snap stopped and removed. Your layouts stay in ~/.config/snap/layouts.json."
