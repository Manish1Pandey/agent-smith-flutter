#!/bin/sh
# Starts AgentMaster on Linux and macOS, and opens it in the browser. When something is missing, the setup runs first.
cd "$(dirname -- "$0")" || exit 1
unset PYTHONPATH PYTHONHOME VIRTUAL_ENV CONDA_PREFIX
if [ -x .venv/bin/python ] && .venv/bin/python -c 'import app.server' 2>/dev/null; then exec .venv/bin/python -u tools/setup.py --start; fi
exec sh ./setup.sh
