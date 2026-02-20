#!/usr/bin/env bash
set -euo pipefail

PLIST_NAME="com.repo-updater.plist"
PLIST_DEST="$HOME/Library/LaunchAgents/$PLIST_NAME"

echo "=== repo-updater uninstaller ==="
echo ""

if launchctl list 2>/dev/null | grep -q "com.repo-updater"; then
    echo "Unloading agent..."
    launchctl unload "$PLIST_DEST" 2>/dev/null || true
    echo "Agent unloaded."
else
    echo "Agent not currently loaded."
fi

if [ -f "$PLIST_DEST" ]; then
    rm "$PLIST_DEST"
    echo "Removed $PLIST_DEST"
else
    echo "Plist not found at $PLIST_DEST"
fi

echo ""
echo "Uninstalled. The .repo-status.json and .repo-update.log files were left in place."
echo "Remove them manually if desired."
