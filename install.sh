#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLIST_TEMPLATE="${SCRIPT_DIR}/com.repo-updater.plist"
PLIST_NAME="com.repo-updater.plist"
PLIST_DEST="$HOME/Library/LaunchAgents/$PLIST_NAME"
UPDATE_SCRIPT="${SCRIPT_DIR}/update-repos.sh"

echo "=== repo-updater installer ==="
echo ""

if [ ! -f "$UPDATE_SCRIPT" ]; then
    echo "Error: update-repos.sh not found at $UPDATE_SCRIPT"
    exit 1
fi

default_repo_dir="$(cd "$SCRIPT_DIR/.." && pwd)"
read -rp "Repository directory [$default_repo_dir]: " repo_dir
repo_dir="${repo_dir:-$default_repo_dir}"

if [ ! -d "$repo_dir" ]; then
    echo "Error: Directory $repo_dir does not exist"
    exit 1
fi

read -rp "Update interval in seconds [7200]: " interval
interval="${interval:-7200}"

if ! [[ "$interval" =~ ^[0-9]+$ ]]; then
    echo "Error: Interval must be a number"
    exit 1
fi

log_file="${repo_dir}/.repo-update.log"

if launchctl list 2>/dev/null | grep -q "com.repo-updater"; then
    echo "Unloading existing agent..."
    launchctl unload "$PLIST_DEST" 2>/dev/null || true
fi

sed \
    -e "s|__SCRIPT_PATH__|${UPDATE_SCRIPT}|g" \
    -e "s|__HOME__|${HOME}|g" \
    -e "s|__REPO_DIR__|${repo_dir}|g" \
    -e "s|__INTERVAL__|${interval}|g" \
    -e "s|__LOG_FILE__|${log_file}|g" \
    "$PLIST_TEMPLATE" > "$PLIST_DEST"

launchctl load "$PLIST_DEST"

echo ""
echo "Installed successfully."
echo "  Plist: $PLIST_DEST"
echo "  Repo dir: $repo_dir"
echo "  Interval: ${interval}s ($(( interval / 3600 ))h $(( (interval % 3600) / 60 ))m)"
echo "  Log: $log_file"
echo ""
echo "Running initial update..."
REPO_DIR="$repo_dir" "$UPDATE_SCRIPT"
