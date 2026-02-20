# repo-updater

Keeps a directory of git repositories up to date for AI agent context. Designed for teams using Claude Code (or similar tools) that reference local repositories as source of truth.

## What it does

- **Repos on default branch (clean):** `git fetch --all --prune && git pull --ff-only`
- **Repos on default branch (dirty):** `git fetch` only — never discards uncommitted work
- **Repos on feature branch:** `git fetch` + updates the local default branch ref without touching the working tree

Generates a `.repo-status.json` file that agents can check to understand which repos are on feature branches, how far behind they are, and when data was last refreshed.

## Quick start

```bash
git clone https://github.com/pospon/repo-updater.git
cd repo-updater
./install.sh
```

The installer will ask for:
- **Repository directory** — the parent directory containing your git repos (defaults to `../`)
- **Update interval** — how often to fetch/pull, in seconds (default: 7200 = 2 hours)

It sets up a macOS launchd agent that runs the update automatically in the background.

## Manual usage

```bash
# Run once, using the parent directory
./update-repos.sh

# Point at a specific directory
REPO_DIR=/path/to/repos ./update-repos.sh

# Control parallelism
PARALLEL_JOBS=4 ./update-repos.sh
```

## Configuration

Environment variables:

| Variable | Default | Description |
|----------|---------|-------------|
| `REPO_DIR` | Parent dir of script | Directory containing git repos |
| `STATUS_FILE` | `$REPO_DIR/.repo-status.json` | Output status file path |
| `LOG_FILE` | `$REPO_DIR/.repo-update.log` | Log file path |
| `PARALLEL_JOBS` | `8` | Number of parallel fetch operations |

## Output format

The `.repo-status.json` file:

```json
{
  "updated_at": "2026-02-20T10:30:00Z",
  "repos": {
    "my-service": {
      "branch": "feature-xyz",
      "default_branch": "master",
      "on_default": false,
      "behind_default": 12,
      "dirty": false,
      "status": "FEATURE_BRANCH"
    }
  },
  "summary": {
    "total": 49,
    "up_to_date": 40,
    "feature_branch": 8,
    "dirty": 1,
    "errors": 0
  }
}
```

Status values: `UP_TO_DATE`, `UPDATED`, `DIRTY`, `FEATURE_BRANCH`, `PULL_FAILED`

## Claude Code integration

Add this to your project's `AGENTS.md` or `CLAUDE.md`:

```markdown
## Repository Freshness

Before using code from any repository as source of truth, check `/path/to/repos/.repo-status.json`.
If a repo has `"on_default": false`, warn the user that the code is from a feature branch
and may not reflect the latest default branch state.
```

## Uninstall

```bash
./uninstall.sh
```

Removes the launchd agent. Leaves `.repo-status.json` and `.repo-update.log` in place.

## Safety

- `git pull --ff-only` — never creates merge commits, fails if branches diverged
- Never touches the working tree of repos on feature branches
- Never force-pushes, resets, or discards changes
- Skips pull on repos with uncommitted changes
- All fetch/pull failures are captured and reported, never halt the script
