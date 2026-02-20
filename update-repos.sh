#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="${REPO_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
STATUS_FILE="${STATUS_FILE:-${REPO_DIR}/.repo-status.json}"
LOG_FILE="${LOG_FILE:-${REPO_DIR}/.repo-update.log}"
PARALLEL_JOBS="${PARALLEL_JOBS:-8}"

get_default_branch() {
    local dir="$1"
    local ref
    ref=$(git -C "$dir" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null || true)
    if [ -n "$ref" ]; then
        echo "${ref##refs/remotes/origin/}"
        return
    fi
    for candidate in main master develop; do
        if git -C "$dir" rev-parse --verify "refs/remotes/origin/$candidate" &>/dev/null; then
            echo "$candidate"
            return
        fi
    done
    echo "main"
}

get_current_branch() {
    git -C "$1" branch --show-current 2>/dev/null || echo ""
}

is_dirty() {
    [ -n "$(git -C "$1" status --porcelain 2>/dev/null)" ]
}

collect_repos() {
    local repos=()
    for dir in "$REPO_DIR"/*/; do
        [ -d "$dir" ] || continue
        local name
        name=$(basename "$dir")
        [ "$name" = "worktrees" ] && continue
        [ "$name" = "repo-updater" ] && continue
        [ -d "$dir/.git" ] || [ -f "$dir/.git" ] || continue
        repos+=("$dir")
    done
    printf '%s\n' "${repos[@]}"
}

repos=()
while IFS= read -r repo; do
    repos+=("$repo")
done < <(collect_repos)

total=${#repos[@]}
if [ "$total" -eq 0 ]; then
    echo "No git repositories found in $REPO_DIR"
    exit 0
fi

echo "=== Repo Update: $(date '+%Y-%m-%d %H:%M') ==="
echo "Fetching $total repositories (${PARALLEL_JOBS} parallel)..."

running=0
for dir in "${repos[@]}"; do
    git -C "$dir" fetch --all --prune --quiet 2>/dev/null &
    running=$((running + 1))
    if [ "$running" -ge "$PARALLEL_JOBS" ]; then
        wait -n 2>/dev/null || true
        running=$((running - 1))
    fi
done
wait

up_to_date=0
feature_branch=0
dirty_count=0
error_count=0
json_repos=""
feature_list=""

for dir in "${repos[@]}"; do
    name=$(basename "$dir")
    default_branch=$(get_default_branch "$dir")
    current_branch=$(get_current_branch "$dir")
    repo_dirty=false
    behind=0
    status=""

    if is_dirty "$dir"; then
        repo_dirty=true
    fi

    if [ "$current_branch" = "$default_branch" ]; then
        if [ "$repo_dirty" = true ]; then
            status="DIRTY"
            dirty_count=$((dirty_count + 1))
        else
            if git -C "$dir" pull --ff-only --quiet 2>/dev/null; then
                local_head=$(git -C "$dir" rev-parse HEAD 2>/dev/null)
                remote_head=$(git -C "$dir" rev-parse "origin/$default_branch" 2>/dev/null)
                if [ "$local_head" = "$remote_head" ]; then
                    status="UP_TO_DATE"
                else
                    status="UPDATED"
                fi
                up_to_date=$((up_to_date + 1))
            else
                status="PULL_FAILED"
                error_count=$((error_count + 1))
            fi
        fi
    else
        git -C "$dir" fetch origin "${default_branch}:${default_branch}" 2>/dev/null || true
        behind=$(git -C "$dir" rev-list --count "HEAD..origin/${default_branch}" 2>/dev/null || echo "?")
        status="FEATURE_BRANCH"
        feature_branch=$((feature_branch + 1))
        feature_list="${feature_list}\n  ${name}  ${current_branch}  (${behind} behind ${default_branch})"
    fi

    repo_json=$(cat <<REPOEOF
    "$name": {
      "branch": "$current_branch",
      "default_branch": "$default_branch",
      "on_default": $([ "$current_branch" = "$default_branch" ] && echo "true" || echo "false"),
      "behind_default": $([ "$behind" = "?" ] && echo "0" || echo "$behind"),
      "dirty": $repo_dirty,
      "status": "$status"
    }
REPOEOF
)

    if [ -n "$json_repos" ]; then
        json_repos="${json_repos},
${repo_json}"
    else
        json_repos="$repo_json"
    fi
done

updated_at=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

cat > "$STATUS_FILE" <<EOF
{
  "updated_at": "$updated_at",
  "repos": {
$json_repos
  },
  "summary": {
    "total": $total,
    "up_to_date": $up_to_date,
    "feature_branch": $feature_branch,
    "dirty": $dirty_count,
    "errors": $error_count
  }
}
EOF

echo "Updated: $up_to_date | Feature branch: $feature_branch | Dirty: $dirty_count | Errors: $error_count"
if [ -n "$feature_list" ]; then
    echo -e "Feature branches:$feature_list"
fi
echo "Status written to $STATUS_FILE"
