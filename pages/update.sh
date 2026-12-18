#!/usr/bin/env bash
# t3code-islands updater. Unofficial; not affiliated with T3 Tools, Inc.
# Source: https://github.com/mfanselmo/t3code-islands
#
# Installs and updates the T3 Code Islands custom frontend in ONE folder.
# It never writes outside that folder, except for the optional per-user
# schedule file (macOS LaunchAgent, Linux systemd user timer, or crontab line).
#
#   bash update.sh                     install or update once
#   bash update.sh --rollback          restore the previous installed version
#   bash update.sh --install-schedule  check at login and once a day (no sudo)
#   bash update.sh --remove-schedule   remove the background update schedule
#   bash update.sh --uninstall         remove the schedule and the install folder
#
# Environment (all optional):
#   ISLANDS_CHANNEL_URL      channel base URL (default: https://mfanselmo.github.io/t3code-islands)
#   ISLANDS_FRONTEND_DIR     install folder (default: ~/.local/share/t3code-islands)
#   ISLANDS_DESKTOP_VERSION  your T3 Code version, when it cannot be detected
#   ISLANDS_SCHEDULE_LABEL   schedule name (default: local.t3code-islands.update)
#
# Needs bash, curl, tar, and sha256sum or shasum.
set -euo pipefail
umask 022

UPDATER=1
CHANNEL=${ISLANDS_CHANNEL_URL:-https://mfanselmo.github.io/t3code-islands}
CHANNEL=${CHANNEL%/}
DEST=${ISLANDS_FRONTEND_DIR:-$HOME/.local/share/t3code-islands}
DEST=${DEST%/}
LABEL=${ISLANDS_SCHEDULE_LABEL:-local.t3code-islands.update}
STATE=$DEST/.islands
MARKER=$STATE/created-by-islands-updater

say() { printf 't3code-islands: %s\n' "$*"; }
die() { say "$*" >&2; exit 1; }

allowed_url() {
  case $1 in *@* | *[[:space:]]* | *[\"\\\'\<\>\&%]*) return 1 ;; esac
  case $1 in
    https://?*) return 0 ;;
    http://localhost[:/]* | http://127.0.0.1[:/]* | 'http://[::1]'[:/]*) return 0 ;;
  esac
  return 1
}

fetch() { # url output
  local proto='=https'
  case $1 in http://*) proto='=http' ;; esac
  rm -f "$2"
  curl -fsSL --proto "$proto" --proto-redir "$proto" --max-redirs 5 \
    --connect-timeout 20 --max-time 300 -A "t3code-islands-updater/$UPDATER" -o "$2" "$1" && [ -s "$2" ]
}

sha256_file() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    die "needs sha256sum or shasum"
  fi
}

command -v curl >/dev/null 2>&1 || die "needs curl"
command -v tar >/dev/null 2>&1 || die "needs tar"

check_settings() {
  allowed_url "$CHANNEL" || die "ISLANDS_CHANNEL_URL must be https (http only for localhost): $CHANNEL"
  case $DEST in /?*) ;; *) die "ISLANDS_FRONTEND_DIR must be an absolute path" ;; esac
  case $DEST in *[\"\\\'%\&\<\>$'\n']*) die "ISLANDS_FRONTEND_DIR contains unsupported characters" ;; esac
  case $DEST in "$HOME" | / | */.. | */../* | */. | */./*) die "refusing to use $DEST" ;; esac
  [[ $LABEL =~ ^[A-Za-z0-9._-]+$ ]] || die "ISLANDS_SCHEDULE_LABEL may use letters, digits, dots, underscores and dashes"
}

owned() { [ -d "$DEST" ] && [ ! -L "$DEST" ] && [ -f "$MARKER" ] && [ ! -L "$STATE" ]; }

claim_dest() {
  if [ -e "$DEST" ] || [ -L "$DEST" ]; then
    owned || die "$DEST exists but was not created by this updater; not touching it. Pick another folder with ISLANDS_FRONTEND_DIR."
  else
    mkdir -p "$STATE"
    echo "This folder is managed by the t3code-islands updater. It may replace files here." >"$MARKER"
  fi
  [ -z "$(find "$DEST" -type l -print | head -n 1)" ] || die "$DEST contains symlinks; refusing to update it"
}

LOCKED=0
lock() {
  if ! mkdir "$STATE/lock" 2>/dev/null; then
    [ -n "$(find "$STATE/lock" -maxdepth 0 -mmin +60 2>/dev/null)" ] || die "another update is running"
    rmdir "$STATE/lock" 2>/dev/null || true
    mkdir "$STATE/lock"
  fi
  LOCKED=1
}

field() { sed -nE 's/^  "'"$2"'": "?([^",]*)"?,?$/\1/p' "$1" | head -n 1; }

parse_manifest() {
  local m=$1
  [ "$(field "$m" schema)" = 1 ] || die "unknown manifest format"
  PUBLISHED=$(field "$m" published)
  VERSION=$(field "$m" version)
  [ "$PUBLISHED" = true ] || return 0
  [ "$(field "$m" updater)" -le "$UPDATER" ] 2>/dev/null ||
    die "this updater is too old for the channel; download it again from $CHANNEL/update.sh"
  ARCHIVE=$(field "$m" archive)
  ARCHIVE_SHA=$(field "$m" sha256)
  ARCHIVE_SIZE=$(field "$m" size)
  allowed_url "$ARCHIVE" || die "manifest has an invalid archive URL"
  [[ $ARCHIVE_SHA =~ ^[0-9a-f]{64}$ ]] || die "manifest has an invalid sha256"
  [[ $VERSION =~ ^[A-Za-z0-9._+-]+$ ]] || die "manifest has an invalid version"
  DESKTOP=$(sed -nE 's/^  "desktopVersions": \[(.*)\],?$/\1/p' "$m" | tr -d '" ' | tr ',' ' ')
}

detect_desktop() {
  if [ -n "${ISLANDS_DESKTOP_VERSION:-}" ]; then echo "$ISLANDS_DESKTOP_VERSION"; return; fi
  [ "$(uname -s)" = Darwin ] || return 0
  local app
  for app in "/Applications/T3 Code (Nightly).app" "/Applications/T3 Code (Beta).app" "/Applications/T3 Code.app" \
    "$HOME/Applications/T3 Code (Nightly).app" "$HOME/Applications/T3 Code (Beta).app" "$HOME/Applications/T3 Code.app"; do
    [ -f "$app/Contents/Info.plist" ] &&
      /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist" 2>/dev/null
  done
  return 0
}

check_desktop() {
  local found want have
  found=$(detect_desktop | tr '\n' ' ')
  if [ -z "${found// /}" ]; then
    say "could not detect your T3 Code version; this build is for: $DESKTOP" >&2
    return 0
  fi
  for want in $DESKTOP; do
    # shellcheck disable=SC2254
    for have in $found; do case $have in $want) return 0 ;; esac; done
  done
  die "not updating: build $VERSION is for T3 Code $DESKTOP, found ${found% }. Update T3 Code or wait for a matching build."
}

validate_staged() {
  local stage=$1
  [ -f "$stage/index.html" ] || die "archive is missing index.html"
  [ -z "$(find "$stage" -type l -print | head -n 1)" ] || die "archive contains symlinks; refusing to install"
  [ ! -e "$stage/.islands" ] || die "archive contains reserved .islands path"
}

swap_in() { # stage_dir manifest_file
  local stage=$1 manifest=$2
  # Save current build (excluding .islands) for --rollback.
  rm -rf "$STATE/previous.new"
  mkdir -p "$STATE/previous.new"
  if [ -f "$DEST/index.html" ]; then
    (cd "$DEST" && find . -mindepth 1 -maxdepth 1 ! -name '.islands' -exec cp -Rp {} "$STATE/previous.new/" \;)
  fi

  # Remove old frontend entries except .islands and index.html (index.html is swapped last).
  (cd "$DEST" && find . -mindepth 1 -maxdepth 1 ! -name '.islands' ! -name 'index.html' -exec rm -rf {} +)

  # Copy new entries except index.html first, then atomically replace index.html last.
  (cd "$stage" && find . -mindepth 1 -maxdepth 1 ! -name 'index.html' -exec cp -Rp {} "$DEST/" \;)
  cp "$stage/index.html" "$DEST/.islands-index.html.tmp"
  mv -f "$DEST/.islands-index.html.tmp" "$DEST/index.html"

  if [ -f "$STATE/current.json" ]; then mv -f "$STATE/current.json" "$STATE/previous.json"; fi
  cp "$manifest" "$STATE/current.json.tmp" && mv -f "$STATE/current.json.tmp" "$STATE/current.json"
  rm -rf "$STATE/previous" && mv "$STATE/previous.new" "$STATE/previous"
}

show_next_step() {
  say "first install. In T3 Code choose View > Use Custom Frontend… > Browse…, pick $(cd "$DEST" && pwd -P) and choose Trust and Use."
}

update() {
  fetch "$CHANNEL/manifest.json" "$TMP/manifest.json" || die "could not download $CHANNEL/manifest.json"
  parse_manifest "$TMP/manifest.json"
  if [ "$PUBLISHED" != true ]; then say "no build is published yet; nothing to do"; return 0; fi
  check_desktop
  claim_dest
  lock

  local first=0
  [ -f "$STATE/current.json" ] || first=1
  if [ -f "$STATE/current.json" ] && cmp -s "$TMP/manifest.json" "$STATE/current.json" && [ -f "$DEST/index.html" ]; then
    say "already up to date ($VERSION)"
    return 0
  fi

  say "downloading build $VERSION..."
  fetch "$ARCHIVE" "$TMP/archive.tar.gz" || die "could not download $ARCHIVE"
  local actual_sha
  actual_sha=$(sha256_file "$TMP/archive.tar.gz")
  [ "$actual_sha" = "$ARCHIVE_SHA" ] || die "sha256 mismatch for $ARCHIVE (expected $ARCHIVE_SHA, got $actual_sha)"

  mkdir -p "$TMP/stage"
  tar -xzf "$TMP/archive.tar.gz" -C "$TMP/stage"
  validate_staged "$TMP/stage"
  swap_in "$TMP/stage" "$TMP/manifest.json"

  local self=${BASH_SOURCE[0]}
  if [ -f "$self" ] && [ "$self" != "$STATE/update.sh" ]; then
    cp "$self" "$STATE/update.sh.tmp" && mv -f "$STATE/update.sh.tmp" "$STATE/update.sh"
    chmod +x "$STATE/update.sh"
  fi

  local mb
  mb=$(awk -v b="${ARCHIVE_SIZE:-0}" 'BEGIN { printf "%.1f", b / 1048576 }')
  say "updated to $VERSION (${mb} MB archive) in $DEST"
  [ $first = 0 ] || show_next_step
}

rollback() {
  owned || die "$DEST is not an install made by this updater"
  [ -f "$STATE/previous.json" ] && [ -f "$STATE/previous/index.html" ] || die "no previous version to roll back to"
  lock
  parse_manifest "$STATE/previous.json"
  mkdir -p "$TMP/rollback-stage"
  cp -Rp "$STATE/previous/." "$TMP/rollback-stage/"
  validate_staged "$TMP/rollback-stage"
  cp "$STATE/previous.json" "$TMP/rollback.json"
  swap_in "$TMP/rollback-stage" "$TMP/rollback.json"
  say "rolled back to $VERSION in $DEST. Run --remove-schedule to prevent the schedule from updating again."
}

PLIST=$HOME/Library/LaunchAgents/$LABEL.plist
UNIT_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user

env_pairs() {
  echo "ISLANDS_CHANNEL_URL=$CHANNEL"
  echo "ISLANDS_FRONTEND_DIR=$DEST"
  [ -z "${ISLANDS_DESKTOP_VERSION:-}" ] || echo "ISLANDS_DESKTOP_VERSION=$ISLANDS_DESKTOP_VERSION"
}

install_schedule() {
  owned || die "install first (run this script without options), then add the schedule"
  [[ ${ISLANDS_DESKTOP_VERSION:-} =~ ^[A-Za-z0-9._+*-]*$ ]] || die "bad ISLANDS_DESKTOP_VERSION"
  local self=${BASH_SOURCE[0]}
  [ -f "$self" ] || die "save this script to a file first, then run it from there"
  cp "$self" "$STATE/update.sh.tmp" && mv -f "$STATE/update.sh.tmp" "$STATE/update.sh"
  chmod +x "$STATE/update.sh"
  remove_schedule quiet
  case $(uname -s) in
    Darwin)
      mkdir -p "$(dirname "$PLIST")"
      {
        echo '<?xml version="1.0" encoding="UTF-8"?>'
        echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">'
        echo '<plist version="1.0"><dict>'
        echo "<key>Label</key><string>$LABEL</string>"
        echo "<key>ProgramArguments</key><array><string>/bin/bash</string><string>$STATE/update.sh</string></array>"
        echo '<key>EnvironmentVariables</key><dict><key>PATH</key><string>/usr/bin:/bin:/usr/sbin:/sbin</string>'
        env_pairs | while IFS='=' read -r k v; do echo "<key>$k</key><string>$v</string>"; done
        echo '</dict>'
        echo '<key>StartInterval</key><integer>86400</integer><key>RunAtLoad</key><true/>'
        echo '<key>ProcessType</key><string>Background</string><key>LowPriorityIO</key><true/>'
        echo "<key>StandardOutPath</key><string>$STATE/update.log</string>"
        echo "<key>StandardErrorPath</key><string>$STATE/update.log</string>"
        echo '</dict></plist>'
      } >"$PLIST"
      launchctl bootstrap "gui/$(id -u)" "$PLIST" || die "launchctl could not load $PLIST"
      say "daily check installed: $PLIST (log: $STATE/update.log)"
      ;;
    Linux)
      if systemctl --user show-environment >/dev/null 2>&1; then
        mkdir -p "$UNIT_DIR"
        {
          echo "[Unit]"; echo "Description=t3code-islands update"
          echo "[Service]"; echo "Type=oneshot"
          env_pairs | while IFS= read -r kv; do echo "Environment=\"$kv\""; done
          echo "ExecStart=/bin/bash \"$STATE/update.sh\""
        } >"$UNIT_DIR/$LABEL.service"
        printf '[Unit]\nDescription=t3code-islands daily update\n[Timer]\nOnBootSec=2min\nOnCalendar=daily\nRandomizedDelaySec=1h\nPersistent=true\n[Install]\nWantedBy=timers.target\n' \
          >"$UNIT_DIR/$LABEL.timer"
        systemctl --user daemon-reload
        systemctl --user enable --now "$LABEL.timer" >/dev/null
        say "daily check installed: systemd user timer $LABEL.timer"
      else
        command -v crontab >/dev/null 2>&1 || die "no systemd user session and no crontab"
        local line
        line="$((RANDOM % 60)) $((RANDOM % 24)) * * *"
        line+=" $(env_pairs | while IFS= read -r kv; do printf "%s " "${kv%%=*}='${kv#*=}'"; done)"
        line+="/bin/bash '$STATE/update.sh' >>'$STATE/update.log' 2>&1 # $LABEL"
        { crontab -l 2>/dev/null | grep -vF "# $LABEL" || true; echo "$line"; } | crontab -
        say "daily check installed: crontab line tagged # $LABEL"
      fi
      ;;
    *) die "no schedule support on $(uname -s); run this script by hand instead" ;;
  esac
}

remove_schedule() {
  local removed=0
  case $(uname -s) in
    Darwin)
      if launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null; then removed=1; fi
      if [ -f "$PLIST" ]; then rm -f "$PLIST"; removed=1; fi
      ;;
    Linux)
      if [ -f "$UNIT_DIR/$LABEL.timer" ]; then
        systemctl --user disable --now "$LABEL.timer" >/dev/null 2>&1 || true
        rm -f "$UNIT_DIR/$LABEL.timer" "$UNIT_DIR/$LABEL.service"
        systemctl --user daemon-reload 2>/dev/null || true
        removed=1
      fi
      if command -v crontab >/dev/null 2>&1 && crontab -l 2>/dev/null | grep -qF "# $LABEL"; then
        { crontab -l 2>/dev/null | grep -vF "# $LABEL" || true; } | crontab -
        removed=1
      fi
      ;;
  esac
  [ "${1:-}" = quiet ] && return 0
  if [ $removed = 1 ]; then say "schedule $LABEL removed"; else say "no schedule $LABEL found"; fi
}

uninstall() {
  remove_schedule
  if [ ! -e "$DEST" ]; then say "nothing installed at $DEST"; return 0; fi
  owned || die "$DEST was not created by this updater; leaving it alone"
  rm -rf -- "$DEST"
  say "removed $DEST. If T3 Code still points at it, choose View > Restore Bundled Frontend."
}

check_settings
TMP=$(mktemp -d "${TMPDIR:-/tmp}/t3code-islands.XXXXXX")
cleanup() { rm -rf "$TMP"; [ $LOCKED = 0 ] || rmdir "$STATE/lock" 2>/dev/null || true; }
trap cleanup EXIT

if [ -f "$STATE/update.log" ] && [ "$(wc -c <"$STATE/update.log")" -gt 1048576 ]; then
  tail -n 200 "$STATE/update.log" >"$TMP/log" && cat "$TMP/log" >"$STATE/update.log"
fi

case ${1:-} in
  "") update ;;
  --rollback) rollback ;;
  --install-schedule) install_schedule ;;
  --remove-schedule) remove_schedule ;;
  --uninstall) uninstall ;;
  -h | --help) sed -n '2,21p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown option $1 (try --help)" ;;
esac
