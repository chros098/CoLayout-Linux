#!/usr/bin/env bash
set -euo pipefail

KIT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_FILE="$KIT_DIR/installation.json"
if [[ ! -f "$INSTALL_FILE" ]]; then
    echo "Ask the developer to provide the local installation.json." >&2
    exit 1
fi

PARSER_PY="$(command -v python3 || command -v python || true)"
if [[ -z "$PARSER_PY" ]]; then
    echo "python3 is required to read installation.json." >&2
    exit 1
fi

KIT_PYTHON="$("$PARSER_PY" -c '
import json, os, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
if data.get("schema_version") != "colayout-customer-runtime-1" or data.get("connection_mode") != "local-descriptor":
    sys.exit("Ask the developer to update the test-local runtime configuration.")
exe = str(data.get("python_executable", ""))
if not os.path.isabs(exe):
    sys.exit("python_executable must be absolute.")
print(exe)
' "$INSTALL_FILE")"

cd "$KIT_DIR"
# Ignore Python environment overrides and site/.pth hooks; SDK uses only stdlib.
exec "$KIT_PYTHON" -E -S -X utf8 "$@"
