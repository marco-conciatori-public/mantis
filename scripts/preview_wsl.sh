#!/usr/bin/env bash
# The WSL half of preview.sh, which runs it (not meant to be run by hand): serves the site with Jekyll.
# Jekyll is slow on the Windows disk seen from WSL (/mnt/c), and gets no event when a Windows program saves a file
# there. So it works on a copy on WSL's own disk, brought up to date every half second.
#
# Arguments: the site's folder (/mnt/c/...), the port, true or false for live reload.
set -euo pipefail

SITE="$1"
PORT="$2"
LIVE_RELOAD="$3"
WORK="$HOME/.cache/mantis-preview-$PORT"  # the copy (source/) and the built site (site/); safe to delete

mirror() {
    rsync -rt --delete --temp-dir="$WORK/tmp" --exclude=/node_modules --exclude=/.git --exclude=/.idea --exclude=/.claude --exclude=/_site \
        --exclude=/_robot "$SITE/" "$WORK/source/"
}
mkdir -p "$WORK/source" "$WORK/tmp"  # tmp: half-copied files, where Jekyll does not see them
mirror

# bundler takes seconds just to say that nothing is missing: asked only when the Gemfile or its lock changed
if ! cat "$SITE/Gemfile" "$SITE/Gemfile.lock" 2>/dev/null | cmp -s - "$WORK/gems_checked"; then
    (cd "$SITE" && { bundle check || bundle install; })
    cat "$SITE/Gemfile" "$SITE/Gemfile.lock" > "$WORK/gems_checked"
fi

# exec below keeps this process id, so the copying stops with the server. A file that vanishes halfway (an editor
# saving, the maps being replaced) is not a problem: the next round gets it.
(while sleep 0.5 && kill -0 $$ 2>/dev/null; do mirror 2>/dev/null || true; done) &

OPTIONS=(--port "$PORT" --destination "$WORK/site")
if [ "$LIVE_RELOAD" = true ]; then
    OPTIONS+=(--livereload --livereload-port $((PORT + 1)))
fi
# Do not load all of github-pages (the Gemfile's jekyll_plugins group: some 40 gems, seconds at the start and one more
# at every save): the site only uses the plugins that _config.yml lists, and comes out the same.
export JEKYLL_NO_BUNDLER_REQUIRE=true
cd "$WORK/source"
exec bundle exec jekyll serve "${OPTIONS[@]}"
