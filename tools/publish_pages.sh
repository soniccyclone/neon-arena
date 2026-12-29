#!/usr/bin/env bash
# Puts a built web folder on GitHub Pages (branch gh-pages) without touching what else is there.
#
#   tools/publish_pages.sh <web folder> root                    the main build; keeps preview/
#   tools/publish_pages.sh <web folder> preview/<issue> [--title T] [--recipe R]
#   tools/publish_pages.sh --remove <issue>...                  takes previews down
#
# The branch is always one commit without history, so it does not grow with every publish. The push names the
# commit it replaces: if somebody else published in between it is refused, and this starts again from theirs.
# preview/index.html lists the previews. More than MAX_PREVIEWS (default 5): the oldest is taken down.
#
# PAGES_URL     where to push (default: the remote `origin` of this checkout)
# TICKET_DRY_RUN=1  only pushes to a repository on this machine; for any other it says what it would do
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
url=${PAGES_URL:-$(git -C "$root" remote get-url "${TICKET_REMOTE:-origin}")}
max=${MAX_PREVIEWS:-5}
fail() { echo "publish_pages: $*" >&2; exit 1; }
usage() { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

web="" target="" title="" recipe="" remove=()
if [ "${1:-}" = --remove ]; then
	shift
	[ $# -gt 0 ] || usage
	for n in "$@"; do
		[[ $n =~ ^[0-9]+$ ]] || fail "not an issue number: $n"
		remove+=("$n")
	done
else
	[ $# -ge 2 ] || usage
	web=$(cd "$1" && pwd) target=$2
	shift 2
	while [ $# -gt 0 ]; do
		case $1 in
			--title) title=$2; shift 2 ;;
			--recipe) recipe=$2; shift 2 ;;
			*) usage ;;
		esac
	done
	[[ $target =~ ^(root|preview/[0-9]+)$ ]] || fail "the target is root or preview/<issue>, not $target"
	[[ $recipe =~ ^[A-Za-z0-9_-]*$ ]] || fail "not a recipe id: $recipe"
	for f in index.html index.wasm index.pck; do
		[ -s "$web/$f" ] || fail "$web/$f is missing: not a finished web export"
	done
fi
src=${PAGES_SRC:-$(git -C "${web:-$root}" rev-parse --short HEAD 2>/dev/null || echo unknown)}

if [ "${TICKET_DRY_RUN:-0}" = 1 ] && [ ! -d "$url" ]; then
	echo "DRY RUN: would publish ${target:-the removal of ${remove[*]}} to gh-pages of the GitHub repository"
	exit 0
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/neon-pages.XXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

# One attempt, in a fresh folder. Fails when the push was refused because the branch had moved.
attempt() {
	local work=$1 old="" n tree commit
	git init -q -b gh-pages "$work"
	cd "$work"
	git config gc.auto 0
	git remote add origin "$url"
	old=$(git ls-remote origin refs/heads/gh-pages | cut -f1)
	if [ -n "$old" ]; then
		# File names only: the other builds are tens of megabytes and stay on the server.
		git fetch -q --depth 1 --filter=blob:none origin gh-pages 2>/dev/null || git fetch -q --depth 1 origin gh-pages
		old=$(git rev-parse FETCH_HEAD)
		git read-tree "$old"
	fi

	if [ "$target" = root ]; then
		git ls-files -z | { grep -zv '^preview/' || true; } | git update-index -z --force-remove --stdin
		cp -r "$web/." .
	elif [ -n "$target" ]; then
		git ls-files -z -- "$target/" | git update-index -z --force-remove --stdin
		mkdir -p "$target"
		cp -r "$web/." "$target/"
		rm -f "$target/.nojekyll"
		TITLE=$title RECIPE=$recipe SRC=$src ISSUE=${target#preview/} python3 -c '
import datetime, json, os
e = os.environ
print(json.dumps({"issue": int(e["ISSUE"]), "title": e["TITLE"], "recipe": e["RECIPE"], "commit": e["SRC"],
    "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}))' > "$target/preview.json"
	fi
	for n in ${remove[@]+"${remove[@]}"}; do
		git ls-files -z -- "preview/$n/" | git update-index -z --force-remove --stdin
	done
	find . -path ./.git -prune -o -name '*.import' -exec rm -f {} +
	touch .nojekyll
	git add -f -- .nojekyll
	# --ignore-removal: the previews are not in this folder, only in the index.
	if [ "$target" = root ]; then git add -f --ignore-removal -- .; elif [ -n "$target" ]; then git add -f -- "$target"; fi

	# The index page is made from the preview.json files that are in the branch now.
	: > meta
	while IFS= read -r f; do
		git cat-file blob ":$f" >> meta
		echo >> meta
	done < <(git ls-files -- 'preview/*/preview.json')
	mkdir -p preview
	MAX=$max KEEP=${target#preview/} python3 "$root/tools/preview_index.py" meta preview/index.html > evict
	while IFS= read -r n; do
		git ls-files -z -- "preview/$n/" | git update-index -z --force-remove --stdin
		echo "$n" >> "$tmp/evicted"
	done < evict
	git add -f -- preview/index.html

	tree=$(git write-tree --missing-ok)
	if [ -n "$old" ] && [ "$tree" = "$(git rev-parse "$old^{tree}")" ]; then
		echo "nothing to do, gh-pages is like that already" > "$tmp/same"
		return
	fi
	commit=$(git commit-tree "$tree" -m "$message")
	git push -q --force-with-lease="refs/heads/gh-pages:$old" origin "$commit:refs/heads/gh-pages" 2> "$tmp/push.log"
}

case $target in
	root) message="Web build of $src" ;;
	preview/*) message="Preview of #${target#preview/} at $src" ;;
	*) message="Remove preview of #${remove[*]}" ;;
esac

for try in 1 2 3 4 5 6; do
	: > "$tmp/evicted"
	: > "$tmp/push.log"
	# Not `if (attempt)`: inside a condition the shell would carry on after a failed step.
	set +e
	(set -e; attempt "$tmp/$try")
	status=$?
	set -e
	if [ $status = 0 ]; then
		while IFS= read -r n; do
			echo "removed the oldest preview, #$n (no more than $max stay up)"
		done < "$tmp/evicted"
		if [ -s "$tmp/same" ]; then cat "$tmp/same"; else echo "published: $message"; fi
		exit 0
	fi
	grep -qE 'stale info|rejected|cannot lock ref|fetch first' "$tmp/push.log" || { cat "$tmp/push.log" >&2; fail "could not publish"; }
	echo "somebody else published at the same time, trying again ($try)" >&2
	rm -rf -- "${tmp:?}/$try"
	sleep $((RANDOM % 3 + try))
done
fail "gave up after 6 tries"
