#!/usr/bin/env bash
# Local preview of the site, every step in one: serves it at http://localhost:4000/mantis/ with Jekyll (in WSL, where Ruby
# lives), opens it in the browser and reloads the page on every save. Meanwhile it rebuilds the Tailwind CSS on every
# save, and maps/ when the robot repo's maps changed (build_maps.sh). npm install runs when it is needed. Ctrl+C, or
# WebStorm's Stop button, stops it all.
#
# Run it from Git Bash, no arguments: in WebStorm, the "Preview site" run configuration; from PowerShell,
# & "C:\Program Files\Git\bin\bash.exe" scripts/preview.sh (plain `bash` there is WSL's, which cannot render the
# maps). Settings are below.
set -euo pipefail

# settings
PORT=4000           # live reload uses the next one too
OPEN_BROWSER=true   # false only prints the address
LIVE_RELOAD=true    # false: reload the page by hand after a save
BUILD_MAPS=true     # build_maps.sh rebuilds only when the maps changed; false skips it (e.g. no robot clone here)

SITE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
URL="http://localhost:$PORT/mantis/"  # the path is baseurl in _config.yml
cd "$SITE"  # npm runs package.json's scripts, whose paths are relative, from here

if [ -n "${WSL_DISTRO_NAME:-}" ]; then
    echo "this is WSL: run it from Git Bash (see the top of scripts/preview.sh)" >&2
    exit 1
fi
if netstat -an | grep -qE "[:.]$PORT +(0\.0\.0\.0|\[::\]):0"; then
    echo "port $PORT is taken, maybe by a preview that is already running: stop it, or change PORT in $0" >&2
    exit 1
fi

step() { printf '\n== %s\n' "$*"; }

export NODE_OPTIONS="--use-system-ca"  # without it npm install fails here: Node does not trust the PC's HTTPS CA
INSTALLED=node_modules/.package-lock.json  # npm writes it on every install: its date is the last install's
if [ ! -f "$INSTALLED" ] || [ package.json -nt "$INSTALLED" ] || [ package-lock.json -nt "$INSTALLED" ]; then
    step "npm install"
    npm install
    touch "$INSTALLED"  # an install that changes nothing may leave it as it was, and the next run would install again
fi

step "starting $URL (Ctrl+C stops)"

# The CSS watcher stops when its stdin closes. Its stdin is this script's fd 3, which closes when the script ends,
# however it ends, so the watcher never outlives the preview. The other background steps must not hold fd 3 open.
exec 3> >(npm run --silent watch:css)

# Once the site answers: the browser, and only then the maps, whose rendering takes every core for 15 s and would slow
# the start down. Until they are done the site has the old ones; then the page reloads.
(
    until curl -s -o /dev/null --connect-timeout 0.3 --max-time 5 "$URL"; do
        kill -0 $$ 2>/dev/null || exit 0  # the preview ended before it was ready
        sleep 0.2
    done
    if [ "$OPEN_BROWSER" = true ]; then
        start "" "$URL"
    fi
    if [ "$BUILD_MAPS" = true ]; then
        "$BASH" "$SITE/scripts/build_maps.sh" || printf '\n== the maps were NOT rebuilt (see above): the old ones stay\n'
    fi
) 3>&- &

# The first call wakes WSL up, up to 15 s when it was asleep. C:/... form: its shell would eat the backslashes of C:\...
WSL_SITE="$(wsl wslpath -a "$(cygpath -m "$SITE")")"
# bash -i: the gems (bundler, Jekyll) are on the PATH set in .bashrc, which only an interactive shell reads
MSYS_NO_PATHCONV=1 wsl -e bash -i "$WSL_SITE/scripts/preview_wsl.sh" "$WSL_SITE" "$PORT" "$LIVE_RELOAD"
