#!/usr/bin/env bash
# HanLink platform generator & patcher for macOS / Linux
# Uses tool/patch_platforms.dart for all patches (consistent with Windows).
# Usage:
#   bash ./tool/prepare_platforms.sh
#   bash ./tool/prepare_platforms.sh --platforms android,macos
#   bash ./tool/prepare_platforms.sh --skip-create

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PLATFORMS="android,windows,macos"
SKIP_CREATE=0
SKIP_PUB_GET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --platforms) PLATFORMS="$2"; shift 2 ;;
    --skip-create) SKIP_CREATE=1; shift ;;
    --skip-pub-get) SKIP_PUB_GET=1; shift ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

if [[ "$SKIP_CREATE" -eq 0 ]]; then
  if ! command -v flutter >/dev/null 2>&1; then
    echo "flutter command not found in PATH." >&2
    exit 1
  fi
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT

  echo "Running flutter create in temp dir..."
  (cd "$TMP_DIR" && flutter create --project-name hanlink --org io.hanlink \
    --platforms "$PLATFORMS" --no-pub "$TMP_DIR")

  IFS=',' read -ra PS <<< "$PLATFORMS"
  for raw in "${PS[@]}"; do
    p="$(echo "$raw" | tr -d '[:space:]')"
    [[ -z "$p" ]] && continue
    case "$p" in
      android|windows|macos|linux|ios|web) ;;
      *) continue ;;
    esac
    if [[ -d "$TMP_DIR/$p" ]]; then
      DST="$ROOT_DIR/$p"
      [[ "$DST" == "$ROOT_DIR/"* ]] || { echo "Unsafe path $DST" >&2; exit 1; }
      rm -rf "$DST"
      cp -R "$TMP_DIR/$p" "$DST"
      echo "Updated platform folder: $p"
    fi
  done
fi

DART_BIN="$(command -v dart || true)"
if [[ -z "$DART_BIN" ]]; then
  FLUTTER_BIN="$(command -v flutter)"
  DART_BIN="$(dirname "$FLUTTER_BIN")/dart"
fi
"$DART_BIN" "$ROOT_DIR/tool/patch_platforms.dart" "$ROOT_DIR"
echo "HanLink platform patches applied."

if [[ "$SKIP_PUB_GET" -eq 0 ]] && command -v flutter >/dev/null 2>&1; then
  (cd "$ROOT_DIR" && flutter pub get)
fi
