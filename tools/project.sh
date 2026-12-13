#!/usr/bin/env bash
set -euo pipefail

ACTION="${1:-status}"
case "$ACTION" in
    start|status|publish|test|doctor) ;;
    -h|--help)
        echo "Usage: ./tools/project.sh [start|status|publish|test|doctor]"
        exit 0
        ;;
    *)
        echo "Unsupported action: $ACTION (expected: start, status, publish, test, doctor)" >&2
        exit 2
        ;;
esac

REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PYTHON="$REPO/.venv/bin/python"
if [[ ! -x "$PYTHON" ]]; then
    echo "Run ./setup.sh first." >&2
    exit 1
fi

cd "$REPO"

if [[ "$ACTION" == "test" ]]; then
    if [[ -z "${QT_QPA_PLATFORM:-}" && -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
        export QT_QPA_PLATFORM="offscreen"
    fi
    exec "$PYTHON" -X utf8 -m pytest tests_lite -q
fi

if [[ "$ACTION" == "status" || "$ACTION" == "doctor" ]]; then
    exec "$PYTHON" -X utf8 -m colayout_lite.bootstrap "$ACTION"
fi

POINTER="$REPO/.colayout/installation.json"
if [[ ! -f "$POINTER" ]]; then
    echo "Run ./setup.sh first." >&2
    exit 1
fi

if [[ "$ACTION" == "publish" ]]; then
    exec "$PYTHON" -X utf8 -m tools.publish_test_connection --installation "$POINTER"
fi

DOCUMENT="$("$PYTHON" -X utf8 -c 'import json, sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["document"])' "$POINTER")"

EXISTING_PID="$("$PYTHON" -X utf8 -c '
import os, sys
from pathlib import Path

pointer = sys.argv[1]
proc_root = Path("/proc")
if proc_root.is_dir():
    for entry in proc_root.iterdir():
        if not entry.name.isdigit():
            continue
        pid = int(entry.name)
        if pid == os.getpid():
            continue
        try:
            cmdline = (entry / "cmdline").read_bytes().replace(b"\x00", b" ").decode("utf-8", errors="ignore")
        except OSError:
            continue
        if "colayout_lite.workspace_app" in cmdline and pointer in cmdline:
            print(pid)
            break
' "$POINTER")"

if [[ -n "$EXISTING_PID" ]]; then
    echo "This installation already has an APP process (PID $EXISTING_PID); no second writer started."
    exit 0
fi

LOG_DIR="$REPO/artifacts/lite/diagnostics"
mkdir -p "$LOG_DIR"
nohup "$PYTHON" -X utf8 -m colayout_lite.workspace_app "$DOCUMENT" --agent-api --installation "$POINTER" \
    </dev/null >>"$LOG_DIR/launcher-stdout.log" 2>>"$LOG_DIR/launcher-stderr.log" &
APP_PID=$!
echo "CoLayout started (launcher PID $APP_PID). Use ./tools/project.sh status to check readiness."
