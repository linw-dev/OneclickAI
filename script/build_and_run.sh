#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="OneclickAI"
BUNDLE_ID="com.oneclickai.menubar"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
APP_BUNDLE="$ROOT_DIR/Build/$APP_NAME.app"

case "$MODE" in
  --preview|--verify|verify) APP_BUNDLE="$ROOT_DIR/Build/Preview/$APP_NAME.app" ;;
  run|--debug|debug|--logs|logs|--telemetry|telemetry) ;;
  *) echo "usage: $0 [run|--preview|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# Only restart a previous build launched from this checkout.
project_pids() {
  for pid in $(pgrep -x "$APP_NAME" || true); do
    if [[ "$(ps -p "$pid" -o comm= 2>/dev/null)" == "$APP_BINARY" ]]; then echo "$pid"; fi
  done
}

make build
for pid in $(project_pids); do kill -TERM "$pid"; done
case "$MODE" in
  --preview|--verify|verify)
    bash Scripts/package_app.sh --preview
    bash Scripts/verify_bundle.sh "$APP_BUNDLE"
    ;;
esac
if [[ "$MODE" == "--debug" || "$MODE" == "debug" ]]; then
  exec lldb -- "$APP_BINARY"
fi
/usr/bin/open -n "$APP_BUNDLE" --args --workbench
case "$MODE" in
  --logs|logs)
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\"" ;;
  --telemetry|telemetry)
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\"" ;;
  --verify|verify)
    sleep 2
    test -n "$(project_pids)"
    echo "Launched the isolated preview app." ;;
esac
