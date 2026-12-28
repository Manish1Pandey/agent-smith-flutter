#!/bin/sh
# Sets up AgentMaster on macOS or Linux, repairs what goes wrong, and starts it. On Windows use setup.cmd.
#   ./setup.sh             everything, then the course runs until you close the window
#   ./setup.sh --no-start  everything, and then end
# Run it again at any time: what is fine already is only checked.
set -u
REPO=https://github.com/Manish1Pandey/agent-smith-flutter/archive/refs/heads/main.tar.gz

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
end() { say "" "$@" >&2; exit 1; }

get() {  # get ADDRESS FILE, with whatever this computer has
  if have curl; then curl -fsSL --connect-timeout 20 --retry 4 --retry-delay 2 "$1" -o "$2" && return 0; fi
  if have wget; then wget -q --tries=4 --timeout=30 "$1" -O "$2" && return 0; fi
  if have python3; then python3 -c 'import sys,urllib.request as u; open(sys.argv[2],"wb").write(u.urlopen(sys.argv[1],timeout=60).read())' "$1" "$2" 2>/dev/null && return 0; fi
  return 1
}

basics() {  # a very small Linux may lack the programs that download and unpack
  [ "$(uname -s)" = Linux ] || return 1
  { have curl || have wget; } && have tar && have gzip && [ -n "$(ls -A /etc/ssl/certs 2>/dev/null)" ] && return 1  # nothing is missing, so the fault is another
  as=""; [ "$(id -u)" = 0 ] || as=sudo
  [ -z "$as" ] || have sudo || return 1
  say "This Linux lacks a basic program for downloads. Installing it${as:+. It may ask for your password}."
  if have apt-get; then $as apt-get update -q && $as apt-get install -yq curl ca-certificates tar gzip
  elif have dnf; then $as dnf install -yq curl ca-certificates tar gzip
  elif have pacman; then $as pacman -S --noconfirm --needed curl ca-certificates tar gzip
  elif have zypper; then $as zypper -n install curl ca-certificates tar gzip
  else return 1; fi
}

system=$(uname -s); machine=$(uname -m)
case "$system" in Darwin | Linux) ;; *) end "This starter is for macOS and Linux. On Windows, double-click setup.cmd." ;; esac

[ "$(id -u)" = 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ] && end "Please run this without sudo. It needs no administrator."

here=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
if [ ! -f "$here/pyproject.toml" ] || [ ! -f "$here/tools/setup.py" ]; then  # only this file is here, so the course comes first
  here="${AGENTMASTER_HOME:-$HOME/AgentMaster-Flutter}"
  if [ ! -f "$here/tools/setup.py" ]; then
    [ -z "$(ls -A "$here" 2>/dev/null)" ] || end "The folder $here is used for something else already." "Rename it, or choose another one: AGENTMASTER_HOME=/another/folder"
    say "Downloading AgentMaster into $here ..."
    have tar && have gzip || basics
    pack=$(mktemp) && new="$here.new" && rm -rf "$new" && mkdir -p "$new" || end "The folder $new could not be made. Is the disk full?"
    trap 'rm -rf "$pack" "$new"' EXIT
    get "${AGENTMASTER_FROM:-$REPO}" "$pack" || { basics && get "${AGENTMASTER_FROM:-$REPO}" "$pack"; } || end "AgentMaster could not be downloaded. Check the internet connection and run this again."
    gzip -t "$pack" 2>/dev/null || end "This address did not deliver the course: ${AGENTMASTER_FROM:-$REPO}" "If your network has a page for signing in, open it in the browser first, and then run this again."
    tar -xzf "$pack" -C "$new" --strip-components 1 && [ -f "$new/tools/setup.py" ] || end "The course could not be unpacked. Is the disk full? Run this again."
    rmdir "$here" 2>/dev/null; mv "$new" "$here" || end "The course could not be written to $here."  # one step, so a half copy never counts as the course
    rm -f "$pack"; trap - EXIT
  fi
fi
cd "$here" || end "The folder $here cannot be opened."
mkdir -p .setup/bin 2>/dev/null && [ -w .setup ] || { [ -d .setup ] && end "Some files here belong to the administrator. Run this once, and then start again:" "    sudo chown -R $(id -un) \"$here\""; } || end "This folder cannot be written to: $here" "Move the AgentMaster folder to your home folder and run this again."

# uv is the free program that brings Python and the libraries. A copy only for this folder changes nothing else on the computer.
PATH="$here/.setup/bin:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"; export PATH
unset PYTHONPATH PYTHONHOME VIRTUAL_ENV CONDA_PREFIX
own_uv() {
  for from in https://astral.sh/uv/install.sh https://github.com/astral-sh/uv/releases/latest/download/uv-installer.sh; do
    get "$from" .setup/uv-install.sh && UV_UNMANAGED_INSTALL="$here/.setup/bin" sh .setup/uv-install.sh >>.setup/log.txt 2>&1 && .setup/bin/uv --version >/dev/null 2>&1 && { hash -r; return 0; }
  done
  return 1
}
start() { uv run --no-project --no-config --python 3.14 --managed-python python -c 'import compression.zstd' >>.setup/log.txt 2>&1; }

say "Preparing ..."
if ! uv --version >/dev/null 2>&1 && ! own_uv && ! { basics && own_uv; }; then
  have curl || have wget || have python3 || end "This computer lacks the program curl. Ask whoever looks after it to install: curl ca-certificates tar gzip"
  end "The program uv could not be downloaded. Check the internet connection and run this again." "Details: $here/.setup/log.txt"
fi
start || { own_uv; UV_HTTP_TIMEOUT=300; export UV_HTTP_TIMEOUT; start; } || { UV_SYSTEM_CERTS=1; export UV_SYSTEM_CERTS; start; } ||
  end "Python could not be started. The end of the log says:" "$(tail -n 5 .setup/log.txt)" "" "Details: $here/.setup/log.txt"
exec uv run --no-project --no-config --python 3.14 --managed-python python -u tools/setup.py "$@"
