#!/usr/bin/env bash
set -euo pipefail

PYTHON_VERSION="3.13"
BRIDGE_ARCHIVE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --python)
            PYTHON_VERSION="${2:?--python requires a version value}"
            shift 2
            ;;
        --archive)
            BRIDGE_ARCHIVE="${2:?--archive requires a path}"
            shift 2
            ;;
        -h|--help)
            echo "Usage: ./setup.sh [--python 3.13] [--archive /path/to/virtuoso-bridge.zip]"
            exit 0
            ;;
        *)
            echo "Unknown argument: $1" >&2
            exit 2
            ;;
    esac
done

REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v git >/dev/null 2>&1; then
    echo "Git is required. See docs/en/setup.md or docs/zh/setup.md." >&2
    exit 1
fi
if ! command -v uv >/dev/null 2>&1; then
    echo "uv is required: https://docs.astral.sh/uv/getting-started/installation/ . Ask your setup agent to install it, then retry." >&2
    exit 1
fi

PYTHON_EXE="$REPO/.venv/bin/python"
if [[ ! -x "$PYTHON_EXE" ]]; then
    uv venv --python "$PYTHON_VERSION" "$REPO/.venv"
fi

"$PYTHON_EXE" -c "import sys; assert sys.version_info[:2] == (3, 13), 'Use Python 3.13'"

BRIDGE_ARGS=("$REPO/tools/bootstrap_bridge.py")
if [[ -n "$BRIDGE_ARCHIVE" ]]; then
    BRIDGE_ARGS+=(--archive "$BRIDGE_ARCHIVE")
fi
"$PYTHON_EXE" "${BRIDGE_ARGS[@]}"

uv pip install --python "$PYTHON_EXE" -r "$REPO/requirements-locked.txt"
uv pip install --python "$PYTHON_EXE" --no-deps "$REPO/.colayout/dependencies/virtuoso-bridge"
uv pip install --python "$PYTHON_EXE" --no-deps -e "$REPO"

(
    cd "$REPO"
    "$PYTHON_EXE" -X utf8 -m colayout_lite.bootstrap init
    "$PYTHON_EXE" -X utf8 tools/check_environment.py
)

echo "Installed. Continue with AGENTS.md or docs/zh/setup.md. No server or layout was changed."
