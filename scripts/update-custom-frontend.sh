#!/usr/bin/env bash
# Keeps a local T3 Code custom frontend fork synced with the installed T3 Code desktop app.
#
# Usage:
#   scripts/update-custom-frontend.sh                    fetch, rebase onto installed T3 Code tag, rebuild apps/web
#   scripts/update-custom-frontend.sh --force            reinstall deps and rebuild even if already on the matching tag
#   scripts/update-custom-frontend.sh --check            show installed T3 Code version vs current branch (no changes)
#   scripts/update-custom-frontend.sh --status           show repo status, schedule status, and recent log lines
#   scripts/update-custom-frontend.sh --rollback         restore the pre-update commit and rebuild apps/web
#   scripts/update-custom-frontend.sh --install-schedule run at login and once a day in the background (no sudo)
#   scripts/update-custom-frontend.sh --remove-schedule  remove the background update schedule
#   scripts/update-custom-frontend.sh --version <ver>    target a specific T3 Code version instead of auto-detecting
#   scripts/update-custom-frontend.sh --help             show this help
#
# Environment (all optional):
#   T3CODE_DESKTOP_VERSION   override detected T3 Code desktop version (e.g. 0.1.17-nightly.20261215.6253)
#   T3CODE_APP_PATH          specific .app bundle to inspect on macOS
#   T3CODE_UPSTREAM_URL      upstream repo URL (default: https://github.com/pingdotgg/t3code.git)
#   T3CODE_SCHEDULE_LABEL    LaunchAgent label (default: local.t3code-custom-frontend.update)
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd -P)
SCRIPT_PATH="$REPO_ROOT/scripts/$(basename -- "${BASH_SOURCE[0]}")"
GIT_DIR=$(git -C "$REPO_ROOT" rev-parse --git-dir)
case $GIT_DIR in
  /*) ;;
  *) GIT_DIR="$REPO_ROOT/$GIT_DIR" ;;
esac

UPSTREAM_URL=${T3CODE_UPSTREAM_URL:-https://github.com/pingdotgg/t3code.git}
LABEL=${T3CODE_SCHEDULE_LABEL:-local.t3code-custom-frontend.update}
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOCK_DIR="$GIT_DIR/custom-frontend-update.lock"
PREV_FILE="$GIT_DIR/custom-frontend-previous"
LOG_FILE="$GIT_DIR/custom-frontend-update.log"
DIST_DIR="$REPO_ROOT/apps/web/dist"

# Ensure git, mise/node, and Vite+ (`vp`) are reachable even inside a LaunchAgent.
ensure_path() {
  local extra_front="$HOME/.local/share/vite-plus/bin:$HOME/.local/share/mise/shims:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin"
  local extra_back="$HOME/.local/share/vite-plus/fallback-bin"
  export PATH="$extra_front:$PATH:$extra_back"
}

say() { printf '[%s] custom-frontend-updater: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }
die() { say "ERROR: $*" >&2; exit 1; }

check_tools() {
  command -v git >/dev/null 2>&1 || die "git not found in PATH"
  command -v vp >/dev/null 2>&1 || die "vp (Vite+) not found in PATH (expected under ~/.local/share/vite-plus/bin)"
  [[ $LABEL =~ ^[A-Za-z0-9._-]+$ ]] || die "T3CODE_SCHEDULE_LABEL contains invalid characters: $LABEL"
}

LOCKED=0
TMP_DIR=""
cleanup() {
  if [ -n "$TMP_DIR" ] && [ -d "$TMP_DIR" ]; then rm -rf "$TMP_DIR"; fi
  if [ "$LOCKED" = 1 ]; then rmdir "$LOCK_DIR" 2>/dev/null || true; fi
}
trap cleanup EXIT

acquire_lock() {
  if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    if [ -n "$(find "$LOCK_DIR" -maxdepth 0 -mmin +60 2>/dev/null)" ]; then
      rmdir "$LOCK_DIR" 2>/dev/null || true
      mkdir "$LOCK_DIR" || die "could not acquire update lock at $LOCK_DIR"
    else
      die "another update is already running ($LOCK_DIR)"
    fi
  fi
  LOCKED=1
}

# Keep the schedule log bounded to ~1 MiB.
trim_log() {
  if [ -f "$LOG_FILE" ] && [ "$(wc -c <"$LOG_FILE")" -gt 1048576 ]; then
    local tmp="$GIT_DIR/custom-frontend-update.log.tmp"
    tail -n 300 "$LOG_FILE" >"$tmp" && mv -f "$tmp" "$LOG_FILE"
  fi
}

detect_desktop_version() {
  DETECTED_APP=""
  DETECTED_VERSION=""
  if [ -n "${VERSION_OVERRIDE:-}" ]; then
    DETECTED_VERSION="${VERSION_OVERRIDE#v}"
    return 0
  fi
  if [ -n "${T3CODE_DESKTOP_VERSION:-}" ]; then
    DETECTED_VERSION="${T3CODE_DESKTOP_VERSION#v}"
    return 0
  fi
  if [ "$(uname -s)" != "Darwin" ]; then
    die "cannot auto-detect T3 Code version on $(uname -s); pass --version <ver> or set T3CODE_DESKTOP_VERSION"
  fi

  local candidates=()
  if [ -n "${T3CODE_APP_PATH:-}" ]; then
    candidates=("$T3CODE_APP_PATH")
  else
    candidates=(
      "/Applications/T3 Code (Nightly).app"
      "$HOME/Applications/T3 Code (Nightly).app"
      "/Applications/T3 Code (Beta).app"
      "$HOME/Applications/T3 Code (Beta).app"
      "/Applications/T3 Code.app"
      "$HOME/Applications/T3 Code.app"
    )
  fi

  local app ver
  for app in "${candidates[@]}"; do
    if [ -f "$app/Contents/Info.plist" ]; then
      ver=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist" 2>/dev/null || true)
      if [ -n "$ver" ]; then
        DETECTED_APP="$app"
        DETECTED_VERSION="${ver#v}"
        return 0
      fi
    fi
  done

  die "could not find an installed T3 Code .app bundle; pass --version <ver> or set T3CODE_APP_PATH"
}

ensure_upstream_remote() {
  if ! git -C "$REPO_ROOT" remote get-url upstream >/dev/null 2>&1; then
    say "adding upstream remote: $UPSTREAM_URL"
    git -C "$REPO_ROOT" remote add upstream "$UPSTREAM_URL"
    git -C "$REPO_ROOT" remote set-url --push upstream no_push
  fi
}

require_clean_branch() {
  local branch
  branch=$(git -C "$REPO_ROOT" symbolic-ref --quiet --short HEAD 2>/dev/null || true)
  [ -n "$branch" ] || die "repository is on a detached HEAD; check out your custom branch first"

  if [ -d "$GIT_DIR/rebase-merge" ] || [ -d "$GIT_DIR/rebase-apply" ] || [ -f "$GIT_DIR/MERGE_HEAD" ] || [ -f "$GIT_DIR/CHERRY_PICK_HEAD" ]; then
    die "a git rebase/merge/cherry-pick is already in progress; finish or abort it first"
  fi

  if [ -n "$(git -C "$REPO_ROOT" status --porcelain)" ]; then
    die "working tree has uncommitted or untracked changes; commit or stash them before updating"
  fi

  CURRENT_BRANCH="$branch"
}

build_web() {
  local run_install=$1
  if [ "$run_install" = 1 ]; then
    say "running vp i"
    (cd "$REPO_ROOT" && vp i)
  fi
  say "building apps/web"
  (cd "$REPO_ROOT/apps/web" && vp build)
}

backup_dist() {
  if [ -d "$DIST_DIR" ]; then
    TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/t3code-custom-frontend.XXXXXX")
    cp -Rp "$DIST_DIR" "$TMP_DIR/dist-backup"
  fi
}

restore_dist_backup() {
  if [ -n "$TMP_DIR" ] && [ -d "$TMP_DIR/dist-backup" ]; then
    rm -rf "$DIST_DIR"
    cp -Rp "$TMP_DIR/dist-backup" "$DIST_DIR"
  fi
}

cmd_check() {
  local ver tag branch head_sha tag_sha
  detect_desktop_version
  ver="$DETECTED_VERSION"
  tag="v$ver"
  branch=$(git -C "$REPO_ROOT" symbolic-ref --quiet --short HEAD 2>/dev/null || echo "(detached)")
  head_sha=$(git -C "$REPO_ROOT" rev-parse --short HEAD)

  ensure_upstream_remote
  if ! git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$tag^{commit}" >/dev/null 2>&1; then
    say "fetching tags from upstream..."
    git -C "$REPO_ROOT" fetch upstream --tags --quiet || die "failed to fetch tags from upstream"
  fi

  say "repo: $REPO_ROOT (branch: $branch @ $head_sha)"
  if [ -n "$DETECTED_APP" ]; then
    say "installed app: $DETECTED_APP ($ver)"
  else
    say "target version: $ver"
  fi

  if ! tag_sha=$(git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null); then
    say "status: release tag $tag does not exist on upstream yet"
    return 1
  fi

  if git -C "$REPO_ROOT" merge-base --is-ancestor "$tag_sha" HEAD; then
    if [ -f "$DIST_DIR/index.html" ]; then
      say "status: up to date with $tag (dist present)"
    else
      say "status: git branch matches $tag, but apps/web/dist/index.html is missing (run without --check to build)"
    fi
  else
    say "status: update available -> rebase $branch onto $tag (${tag_sha:0:10})"
  fi
}

cmd_update() {
  local force=${1:-0}
  local ver tag prev_sha tag_sha need_install=0

  acquire_lock
  ensure_upstream_remote
  require_clean_branch

  detect_desktop_version
  ver="$DETECTED_VERSION"
  tag="v$ver"
  prev_sha=$(git -C "$REPO_ROOT" rev-parse HEAD)

  if ! git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$tag^{commit}" >/dev/null 2>&1; then
    say "fetching tags from upstream for $tag"
    git -C "$REPO_ROOT" fetch upstream --tags --quiet || die "failed to fetch tags from upstream"
  fi

  if ! tag_sha=$(git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null); then
    die "tag $tag not found on upstream (your installed T3 Code may be a local or preview build)"
  fi

  if git -C "$REPO_ROOT" merge-base --is-ancestor "$tag_sha" HEAD; then
    if [ "$force" = 0 ] && [ -f "$DIST_DIR/index.html" ]; then
      say "already up to date with $tag (${prev_sha:0:10})"
      return 0
    fi
    say "branch $CURRENT_BRANCH already includes $tag; rebuilding apps/web"
    [ "$force" = 1 ] || [ ! -d "$REPO_ROOT/node_modules" ] && need_install=1
    backup_dist
    if ! build_web "$need_install"; then
      restore_dist_backup
      die "apps/web build failed; restored previous dist"
    fi
    say "rebuilt apps/web/dist for $tag"
    return 0
  fi

  say "updating $CURRENT_BRANCH (${prev_sha:0:10}) -> $tag (${tag_sha:0:10})"
  printf '%s %s\n' "$CURRENT_BRANCH" "$prev_sha" >"$PREV_FILE"

  if ! git -C "$REPO_ROOT" rebase "$tag"; then
    git -C "$REPO_ROOT" rebase --abort >/dev/null 2>&1 || true
    die "rebase onto $tag had conflicts and was aborted cleanly. Resolve manually with: git rebase $tag"
  fi

  if [ "$force" = 1 ] || [ ! -d "$REPO_ROOT/node_modules" ] || \
     ! git -C "$REPO_ROOT" diff --quiet "$prev_sha" HEAD -- pnpm-lock.yaml package.json apps/web/package.json; then
    need_install=1
  fi

  backup_dist
  if ! build_web "$need_install"; then
    say "build failed after rebasing onto $tag; rolling back $CURRENT_BRANCH to ${prev_sha:0:10} and restoring dist"
    git -C "$REPO_ROOT" reset --hard "$prev_sha" >/dev/null
    restore_dist_backup
    die "update to $tag failed during apps/web build; rolled back cleanly"
  fi

  local new_sha
  new_sha=$(git -C "$REPO_ROOT" rev-parse --short HEAD)
  say "updated $CURRENT_BRANCH to $tag (HEAD now $new_sha) and rebuilt $DIST_DIR"
}

cmd_rollback() {
  acquire_lock
  require_clean_branch

  [ -f "$PREV_FILE" ] || die "no rollback state found ($PREV_FILE)"
  local prev_branch prev_sha current_sha need_install=0
  read -r prev_branch prev_sha <"$PREV_FILE"
  [ -n "$prev_sha" ] || die "invalid rollback state in $PREV_FILE"
  [ "$prev_branch" = "$CURRENT_BRANCH" ] || die "rollback was saved for branch '$prev_branch', but current branch is '$CURRENT_BRANCH'"
  git -C "$REPO_ROOT" cat-file -e "$prev_sha^{commit}" 2>/dev/null || die "saved commit $prev_sha no longer exists"

  current_sha=$(git -C "$REPO_ROOT" rev-parse HEAD)
  if [ "$current_sha" = "$prev_sha" ]; then
    say "already at saved commit ${prev_sha:0:10}; rebuilding apps/web"
  else
    say "rolling back $CURRENT_BRANCH from ${current_sha:0:10} to ${prev_sha:0:10}"
    git -C "$REPO_ROOT" reset --hard "$prev_sha"
  fi

  if [ ! -d "$REPO_ROOT/node_modules" ] || \
     ! git -C "$REPO_ROOT" diff --quiet "$current_sha" "$prev_sha" -- pnpm-lock.yaml package.json apps/web/package.json; then
    need_install=1
  fi

  build_web "$need_install"
  say "rolled back to ${prev_sha:0:10} and rebuilt $DIST_DIR. Run --remove-schedule if you don't want the schedule to re-update it."
}

cmd_install_schedule() {
  [ "$(uname -s)" = "Darwin" ] || die "--install-schedule currently supports macOS LaunchAgents only"
  case "$REPO_ROOT" in
    "$HOME/Desktop" | "$HOME/Desktop/"* | "$HOME/Documents" | "$HOME/Documents/"* | "$HOME/Downloads" | "$HOME/Downloads/"*)
      die "macOS blocks LaunchAgents from accessing $REPO_ROOT (Desktop/Documents/Downloads are TCC-protected). Move the repo outside those folders (for example ~/projects/t3code-custom-frontend) to use --install-schedule, or run this script manually."
      ;;
  esac
  cmd_remove_schedule quiet
  mkdir -p "$(dirname "$PLIST")"

  local schedule_path="$HOME/.local/share/vite-plus/bin:$HOME/.local/share/mise/shims:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$HOME/.local/share/vite-plus/fallback-bin"

  cat >"$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$SCRIPT_PATH</string>
  </array>
  <key>WorkingDirectory</key>
  <string>$REPO_ROOT</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>$schedule_path</string>
  </dict>
  <key>StartInterval</key>
  <integer>86400</integer>
  <key>RunAtLoad</key>
  <true/>
  <key>ProcessType</key>
  <string>Background</string>
  <key>LowPriorityIO</key>
  <true/>
  <key>StandardOutPath</key>
  <string>$LOG_FILE</string>
  <key>StandardErrorPath</key>
  <string>$LOG_FILE</string>
</dict>
</plist>
EOF

  launchctl bootstrap "gui/$(id -u)" "$PLIST" || die "launchctl could not load $PLIST"
  say "daily check installed: $PLIST (log: $LOG_FILE)"
}

cmd_remove_schedule() {
  local quiet=${1:-}
  local removed=0
  if [ "$(uname -s)" = "Darwin" ]; then
    if launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null; then removed=1; fi
    if [ -f "$PLIST" ]; then rm -f "$PLIST"; removed=1; fi
  fi
  [ "$quiet" = "quiet" ] && return 0
  if [ "$removed" = 1 ]; then
    say "schedule $LABEL removed"
  else
    say "no schedule $LABEL found"
  fi
}

cmd_status() {
  cmd_check || true
  if [ -f "$PLIST" ]; then
    say "schedule: installed ($PLIST)"
  else
    say "schedule: not installed"
  fi
  if [ -f "$PREV_FILE" ]; then
    say "rollback target: $(cat "$PREV_FILE")"
  fi
  if [ -f "$LOG_FILE" ]; then
    say "recent log ($LOG_FILE):"
    tail -n 10 "$LOG_FILE"
  fi
}

show_help() {
  sed -n '2,19p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

# --- main ---------------------------------------------------------------------
ensure_path
check_tools
trim_log

MODE="update"
FORCE=0
VERSION_OVERRIDE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --force) FORCE=1 ;;
    --check) MODE="check" ;;
    --status) MODE="status" ;;
    --rollback) MODE="rollback" ;;
    --install-schedule) MODE="install-schedule" ;;
    --remove-schedule) MODE="remove-schedule" ;;
    --version)
      shift
      [ $# -gt 0 ] || die "--version requires a value"
      VERSION_OVERRIDE="$1"
      ;;
    -h | --help)
      show_help
      exit 0
      ;;
    *)
      die "unknown option: $1 (try --help)"
      ;;
  esac
  shift
done

case "$MODE" in
  update) cmd_update "$FORCE" ;;
  check) cmd_check ;;
  status) cmd_status ;;
  rollback) cmd_rollback ;;
  install-schedule) cmd_install_schedule ;;
  remove-schedule) cmd_remove_schedule ;;
esac
