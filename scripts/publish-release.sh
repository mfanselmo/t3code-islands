#!/usr/bin/env bash
# Builds apps/web (without source maps), publishes a GitHub Release archive to
# mfanselmo/t3code-islands, and updates pages/manifest.json with the SHA-256 hash.
set -euo pipefail

REPO_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
GH_REPO=${ISLANDS_GH_REPO:-mfanselmo/t3code-islands}
DESKTOP_PATTERN=${ISLANDS_DESKTOP_PATTERN:-*-nightly.*}

export PATH="$HOME/.local/share/vite-plus/bin:$HOME/.local/share/mise/shims:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH:$HOME/.local/share/vite-plus/fallback-bin"

cd "$REPO_ROOT"
COMMIT=$(git rev-parse --short=10 HEAD)
STAMP=$(date -u '+%Y%m%d')
VERSION="${STAMP}-${COMMIT}"
TAG="islands-${VERSION}"
ARCHIVE_NAME="t3code-islands-${VERSION}.tar.gz"
TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/t3code-islands-release.XXXXXX")
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Building apps/web (T3CODE_WEB_SOURCEMAP=false)..."
(cd "$REPO_ROOT/apps/web" && T3CODE_WEB_SOURCEMAP=false vp build)

echo "Packaging $ARCHIVE_NAME..."
tar -czf "$TMP_DIR/$ARCHIVE_NAME" -C "$REPO_ROOT/apps/web/dist" .

SHA=$(shasum -a 256 "$TMP_DIR/$ARCHIVE_NAME" | awk '{print $1}')
SIZE=$(wc -c <"$TMP_DIR/$ARCHIVE_NAME" | tr -d ' ')
ARCHIVE_URL="https://github.com/${GH_REPO}/releases/download/${TAG}/${ARCHIVE_NAME}"
CREATED_AT=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

echo "Publishing GitHub Release $TAG ($SIZE bytes, sha256=$SHA)..."
gh release create "$TAG" "$TMP_DIR/$ARCHIVE_NAME" \
  --repo "$GH_REPO" \
  --title "T3 Code Islands $VERSION" \
  --notes "Automated build from commit \`$COMMIT\` for T3 Code Nightly (\`$DESKTOP_PATTERN\`).

SHA-256 (\`$ARCHIVE_NAME\`): \`$SHA\`"

cat >"$REPO_ROOT/pages/manifest.json" <<EOF
{
  "schema": 1,
  "published": true,
  "version": "${VERSION}",
  "commit": "${COMMIT}",
  "createdAt": "${CREATED_AT}",
  "desktopVersions": ["${DESKTOP_PATTERN}"],
  "updater": 1,
  "archive": "${ARCHIVE_URL}",
  "sha256": "${SHA}",
  "size": ${SIZE}
}
EOF

echo "Updated pages/manifest.json -> $VERSION"
echo "Commit and push pages/manifest.json to deploy the updated manifest to GitHub Pages."
