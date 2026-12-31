#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="OneclickAI"
BUNDLE_ID="com.oneclickai.menubar"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT_DIR"
APP_BUNDLE="$ROOT_DIR/Build/$APP_NAME.app"

case "$MODE" in
  --actions) APP_BUNDLE="$ROOT_DIR/Build/Preview/Actions/$APP_NAME.app" ;;
  --preview) APP_BUNDLE="$ROOT_DIR/Build/Preview/$APP_NAME.app" ;;
  --verify|verify)
    mkdir -p Build
    VERIFY_DIR="$(mktemp -d Build/.verify.XXXXXXXX)"
    readonly VERIFY_DIR
    [[ "$VERIFY_DIR" =~ ^Build/\.verify\.[a-zA-Z0-9]{8}$ ]] || exit 1
    APP_BUNDLE="$ROOT_DIR/$VERIFY_DIR/$APP_NAME.app" ;;
  run|--debug|debug|--logs|logs|--telemetry|telemetry) ;;
  *) echo "usage: $0 [run|--preview|--actions|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# Only restart a previous build launched from this checkout.
project_pids() {
  local pid
  for pid in $(pgrep -x "$APP_NAME" || true); do
    if [[ "$(ps -ww -p "$pid" -o comm= 2>/dev/null)" == "$APP_BINARY" ]]; then echo "$pid"; fi
  done
}

finish_check() {
  for pid in $(project_pids); do kill -TERM "$pid" 2>/dev/null || true; done
  for ((i = 0; i < 30; i++)); do
    if [[ -z "$(project_pids)" ]]; then break; fi
    sleep 0.1
  done
  if [[ -n "$(project_pids)" ]]; then
    echo "The temporary app is still running in $VERIFY_DIR." >&2
    exit 1
  fi
  rm -rf "$ROOT_DIR/$VERIFY_DIR"
}

case "$MODE" in
  --actions|--preview|--verify|verify)
    if [[ "$MODE" != "--preview" && "$MODE" != "--actions" ]]; then trap finish_check EXIT; fi
    make icon
    swift build -c release --product "$APP_NAME"
    if [[ "$MODE" == "--preview" || "$MODE" == "--actions" ]]; then
      for pid in $(project_pids); do kill -TERM "$pid"; done
      bash Scripts/package_app.sh "$MODE"
    else
      bash Scripts/package_app.sh --verify "$VERIFY_DIR"
    fi
    bash Scripts/verify_bundle.sh "$APP_BUNDLE"
    ;;
  *)
    make build
    for pid in $(project_pids); do kill -TERM "$pid"; done ;;
esac
if [[ "$MODE" == "--verify" || "$MODE" == "verify" ]]; then
  # Exercise the actual menu bar launch without taking focus, restoring an
  # existing user's windows or registering a previously configured shortcut.
  home="$ROOT_DIR/$VERIFY_DIR/home"
  mkdir -p "$home"
  /usr/bin/open -n -g -j --env "HOME=$home" --env "CFFIXED_USER_HOME=$home" "$APP_BUNDLE" \
    --args -ApplePersistenceIgnoreState YES -oneclickai.didOpenWorkbench YES
  for ((i = 0; i < 100; i++)); do
    pid="$(project_pids)"
    if [[ -n "$pid" ]]; then break; fi
    sleep 0.1
  done
  [[ -n "$pid" ]] || { echo "The temporary app did not launch." >&2; exit 1; }
  sleep 2
  [[ "$(project_pids)" == "$pid" ]] || { echo "The temporary app exited during launch." >&2; exit 1; }
  echo "Verified the temporary menu bar process."
  exit 0
fi
if [[ "$MODE" == "--debug" || "$MODE" == "debug" ]]; then
  exec lldb -- "$APP_BINARY"
fi
if [[ "$MODE" == "--actions" ]]; then
  /usr/bin/open -n "$APP_BUNDLE" --args --actions
  exit 0
fi
/usr/bin/open -n "$APP_BUNDLE" --args --settings
case "$MODE" in
  --logs|logs)
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\"" ;;
  --telemetry|telemetry)
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\"" ;;
esac
