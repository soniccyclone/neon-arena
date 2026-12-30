#!/usr/bin/env bash
# Tickets built in parallel, each in its own git worktree. docs/HARNESS.md explains the whole flow.
#
#   ticket.sh start <issue> [--blender] [--title T]  branch, worktree and import for a ticket
#   ticket.sh blender <issue>                        adds a worktree of the Blender repo to it
#   ticket.sh reserve <issue> <kind> [count]         numbers nobody else will use, e.g. `pickup 2`: pickup_04 pickup_05
#   ticket.sh status [--review]                      every ticket in flight (or those waiting for the owner)
#   ticket.sh preview <issue> [recipe]               builds the browser version and puts it at /preview/<issue>/
#   ticket.sh pr <issue>                             pushes the branch, opens or updates the pull request(s)
#   ticket.sh changes <issue> <text>                 the owner wants something different: note it, back to building
#   ticket.sh merge <issue> [--continue | --abort]   approved: brings it up to date, tests, merges, cleans up
#   ticket.sh drop <issue> [--yes]                   rejected: shows what goes, with --yes removes it
#   ticket.sh clean [--yes]                          removes what is left of tickets merged or closed on GitHub
#   ticket.sh play <issue> [recipe | menu]           see play.sh
#
# Run it from the main folder's tools/. It never changes the files or the branch of the main folders.
#
# TICKET_WT_DIR, TICKET_BLENDER_WT_DIR   where worktrees go (default ../neon-arena-wt, ../blender-mcp-wt)
# NEON_BLENDER_DIR                       the Blender repo (default: looked for next to this one)
# TICKET_REMOTE                          git remote (default origin)
# TICKET_DRY_RUN=1                       prints GitHub calls, and pushes that would leave this machine, instead of doing them
set -euo pipefail

TOOLS=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
COMMON=$(git -C "$TOOLS" rev-parse --path-format=absolute --git-common-dir)
GAME=$(dirname "$COMMON")
STATE=$COMMON/tickets
REMOTE=${TICKET_REMOTE:-origin}
WT_DIR=$(realpath -m "${TICKET_WT_DIR:-$GAME/../neon-arena-wt}")
BLENDER=${NEON_BLENDER_DIR:+$(realpath "$NEON_BLENDER_DIR")}
if [ -z "$BLENDER" ]; then
	for d in "$GAME/../../blender-mcp" "$GAME/../blender-mcp" "$GAME/../neon-arena-blender" "$GAME/../../neon-arena-blender"; do
		[ ! -e "$d/scenes/arena.py" ] || { BLENDER=$(realpath "$d"); break; }
	done
fi
BLENDER_WT_DIR=$(realpath -m "${TICKET_BLENDER_WT_DIR:-${BLENDER:-$GAME}/../blender-mcp-wt}")
# Called from inside a worktree that goes away, git and godot would have no current folder.
cd "$GAME"
# `git status` and `git diff` must not take the index lock of a worktree while something else works there.
export GIT_OPTIONAL_LOCKS=0
# The tests known to fail now and then by chance: run once more when nothing else failed.
FLAKY=" test_kill_speed_follows_difficulty "

die() { echo "ticket: $*" >&2; exit 1; }
say() { echo "$*"; }
usage() { sed -n '4,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

# --- What is known about a ticket: one small file per fact in .git/tickets/<issue>/, empty = not known -----

has() { [ -s "$STATE/$N/$1" ]; }
get() { cat "$STATE/$N/$1" 2>/dev/null || true; }
put() { mkdir -p "$STATE/$N"; printf '%s\n' "$2" > "$STATE/$N/$1"; }
forget() { local k; for k in "$@"; do : > "$STATE/$N/$k"; done; }

number() { [[ ${1:-} =~ ^[0-9]+$ ]] || die "which ticket? Give the issue number"; N=$1; }
known() { number "${1:-}"; has branch || die "no ticket #$N here (ticket.sh status lists them)"; }

# `game` or `blender`: the main folder, worktree and base branch of that repo.
main_of() { if [ "$1" = game ]; then echo "$GAME"; else echo "$BLENDER"; fi; }
base_of() { if [ "$1" = game ]; then echo "${TICKET_BASE:-master}"; else echo "${TICKET_BLENDER_BASE:-main}"; fi; }
wt_of() { get "worktree_$1"; }
repos() { if has worktree_blender; then echo blender; fi; echo game; }

# --- Git and GitHub ----------------------------------------------------------------------------------------

dry() { [ "${TICKET_DRY_RUN:-0}" = 1 ]; }
url_of() { git -C "$(main_of "$1")" remote get-url "$REMOTE"; }
is_local() { [ -d "$(url_of "$1")" ]; }
slug_of() { url_of "$1" | sed -E 's#^.*github\.com[:/]##; s#\.git$##'; }

# gh, for everything that changes something on GitHub.
gh_do() { if dry; then echo "DRY RUN: gh $*" >&2; else gh "$@"; fi; }

push() {
	local repo=$1; shift
	if dry && ! is_local "$repo"; then echo "DRY RUN: git push $REMOTE $* ($repo)"; return; fi
	git -C "$(main_of "$repo")" push -q "$REMOTE" "$@"
}

fetch() {
	git -C "$(main_of "$1")" -c gc.auto=0 -c maintenance.auto=false fetch -q "$REMOTE" "$(base_of "$1"):refs/remotes/$REMOTE/$(base_of "$1")"
}

# Commands that change worktrees or refs of the shared repositories take turns.
lock() { mkdir -p "$STATE"; exec 7>"$STATE/.lock"; flock 7; }
unlock() { flock -u 7; exec 7>&-; }

# Held by merge, drop and clean as long as they run: a merge takes minutes.
exclusive() { mkdir -p "$STATE"; exec 8>"$STATE/.merge"; flock -n 8 || die "another merge, drop or clean is running; try again when it is done"; }
not_merging() { [ "$(get state)" != merging ] || die "#$N is being merged (finish with merge $N --continue, or merge $N --abort)"; }

dirty() { git -C "$1" status --porcelain; }
merging() { git -C "$1" rev-parse -q --verify MERGE_HEAD >/dev/null; }
ahead() { git -C "$(wt_of "$1")" rev-list --count "$REMOTE/$(base_of "$1")..HEAD"; }

# --- Running things in a worktree --------------------------------------------------------------------------

# heavy <name of the log> <folder> <command...>
heavy() {
	local log=$STATE/$N/log/$1.log dir=$2; shift 2
	mkdir -p "$STATE/$N/log"
	(cd "$dir" && HEAVY_ROOT=$(wt_of game) "$TOOLS/heavy.sh" "$@") > "$log" 2>&1
}

# The C++ part. Nothing changed: done at once. Without it the game runs on its scripts, so a failure is no reason to stop.
native() {
	local wt; wt=$(wt_of game)
	[ -x "$wt/tools/native_build.sh" ] || return 0
	mkdir -p "$STATE/$N/log"
	(cd "$wt" && tools/native_build.sh "$@") > "$STATE/$N/log/native.log" 2>&1 && return
	say "note: the C++ part was not built ($STATE/$N/log/native.log)"
	return 1
}

import() {
	local wt; wt=$(wt_of game)
	native || true
	# The first import of a fresh checkout can stop early; the second finishes it.
	[ -d "$wt/.godot/imported" ] || heavy import "$wt" godot --headless --path . --import || true
	heavy import "$wt" godot --headless --path . --import || die "the import failed: $STATE/$N/log/import.log"
	git -C "$wt" rev-parse HEAD > "$wt/.godot/ticket_import"
}

list_recipes() { (cd "$(wt_of game)/sandbox/recipes" && ls -- *.json) | sed 's#\.json$##' | tr '\n' ' '; }
recipe_exists() { [ -f "$(wt_of game)/sandbox/recipes/$1.json" ] || die "ticket #$N has no recipe '$1'. There are: $(list_recipes)"; }
default_recipe() { head -n 1 "$(wt_of game)/.ticket/recipe" 2>/dev/null | tr -d '[:space:]' || true; }

site() {
	local slug; slug=$(slug_of game)
	echo "${PAGES_BASE_URL:-https://${slug%%/*}.github.io/${slug##*/}}"
}
preview_link() { local r; r=$(get preview_recipe); echo "$(site)/preview/$N/${r:+?sandbox=$r}"; }

# --- start, blender, reserve -------------------------------------------------------------------------------

add_worktree() {
	local repo=$1 path=$2 branch=$3 main base
	main=$(main_of "$repo") base=$(base_of "$repo")
	[ ! -e "$path" ] || die "$path already exists"
	fetch "$repo"
	[ -z "$(git -C "$main" for-each-ref "refs/heads/ticket/$N-*")" ] || die "the $repo repo already has a branch for #$N: $(git -C "$main" for-each-ref --format='%(refname:short)' "refs/heads/ticket/$N-*")"
	[ -z "$(git -C "$main" ls-remote --heads "$REMOTE" "ticket/$N-*")" ] || die "$REMOTE already has a branch for #$N in the $repo repo"
	mkdir -p "$(dirname "$path")"
	git -C "$main" worktree add -q --no-track -b "$branch" "$path" "$REMOTE/$base"
	put "worktree_$repo" "$path"
}

show_env() {
	say "ticket #$N: $(get title)"
	say "  game worktree     $(wt_of game)"
	if has worktree_blender; then say "  Blender worktree  $(wt_of blender)"; fi
	say "  branch            $(get branch)"
	say "  environment       export NEON_ARENA_DIR='$(wt_of game)'"
	say "  heavy jobs        '$(wt_of game)/tools/heavy.sh' <command>   (sets NEON_ARENA_DIR too)"
}

cmd_start() {
	local blender=0 title="" issue="" slug wt
	while [ $# -gt 0 ]; do
		case $1 in
			--blender) blender=1; shift ;;
			--title) title=${2:?}; shift 2 ;;
			*) issue=$1; shift ;;
		esac
	done
	number "$issue"
	! has branch || die "ticket #$N is already in flight in $(wt_of game)"
	[ "$blender" = 0 ] || [ -n "$BLENDER" ] || die "the Blender repo was not found; set NEON_BLENDER_DIR"
	[ -n "$title" ] || title=$(gh issue view "$N" -R "$(slug_of game)" --json title -q .title) || die "could not read issue #$N (or give --title)"
	slug=$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]' | LC_ALL=C sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')
	if [ ${#slug} -gt 40 ]; then slug=${slug:0:41}; slug=${slug%-*}; fi
	wt=$WT_DIR/$N
	lock
	add_worktree game "$wt" "ticket/$N-${slug:-work}"
	put title "$title"
	put branch "ticket/$N-${slug:-work}"
	put state building
	mkdir -p "$wt/.ticket"
	: > "$wt/.ticket/recipe"
	cat > "$wt/.ticket/handover.md" <<-TEXT
	## What was built
	TODO

	## Test results
	TODO

	## Not verified
	TODO

	## What to judge when playing
	TODO
	TEXT
	if [ "$blender" = 1 ]; then add_worktree blender "$BLENDER_WT_DIR/$N" "$(get branch)"; fi
	unlock
	import
	[ -z "$(dirty "$wt")" ] || { say "note: the import changed files that are committed:"; dirty "$wt"; }
	show_env
}

cmd_blender() {
	known "${1:-}"
	! has worktree_blender || die "#$N already has $(wt_of blender)"
	[ -n "$BLENDER" ] || die "the Blender repo was not found; set NEON_BLENDER_DIR"
	lock
	add_worktree blender "$BLENDER_WT_DIR/$N" "$(get branch)"
	unlock
	show_env
}

cmd_reserve() {
	local kind=${2:-} count=${3:-1} last=0 i name out=""
	known "${1:-}"
	[[ $kind =~ ^[a-z_]+$ && $count =~ ^[1-9][0-9]?$ ]] || die "usage: reserve <issue> <kind> [count]"
	lock
	fetch game
	# Taken: whatever the game on master mentions, and what the other tickets in flight have reserved.
	while IFS= read -r i; do
		i=$((10#${i##*_}))
		[ "$i" -le "$last" ] || last=$i
	done < <({ git -C "$GAME" grep -hoE "\b${kind}_[0-9]{2}\b" "$REMOTE/$(base_of game)" -- game docs/BRIEF.md
		cat "$STATE"/*/reserved 2>/dev/null | grep -E "^${kind}_[0-9]{2}$"; } || true)
	[ $((last + count)) -le 99 ] || die "no two-digit $kind numbers left"
	for ((i = last + 1; i <= last + count; i++)); do
		name=$(printf '%s_%02d' "$kind" "$i")
		echo "$name" >> "$STATE/$N/reserved"
		out+="$name "
	done
	unlock
	say "reserved for #$N: ${out% }"
}

# --- status, play ------------------------------------------------------------------------------------------

each_ticket() { find "$STATE" -mindepth 2 -maxdepth 2 -name branch -printf '%h\n' 2>/dev/null | sed 's#.*/##' | sort -n; }

cmd_status() {
	local only=${1:-} label wt any=0 r note
	for N in $(each_ticket); do
		case $(get state) in
			review) label="waiting for review" ;;
			changes) label="changes requested" ;;
			merging) label="merge stopped half-way (ticket.sh merge $N --continue)" ;;
			*) label=building ;;
		esac
		[ "$only" != --review ] || [ "$(get state)" = review ] || continue
		any=1
		wt=$(wt_of game)
		say "#$N  $label: $(get title)"
		if [ ! -d "$wt" ]; then say "    its worktree $wt is gone; 'ticket.sh drop $N' tidies up"; continue; fi
		r=$(default_recipe)
		if [ "$(get state)" != building ]; then say "    play     tools/play.sh $N${r:+   (opens $r)}"; fi
		if has preview_commit; then
			note=""
			[ "$(get preview_commit)" = "$(git -C "$wt" rev-parse HEAD)" ] || note="   (not the latest state of the branch)"
			say "    preview  $(preview_link)$note"
		fi
		if has pr_game; then say "    pull     $(get url_game)  $(get url_blender)"; fi
		if [ "$only" != --review ]; then
			say "    folder   $wt  $(wt_of blender)"
			if has reserved; then say "    numbers  $(tr '\n' ' ' < "$STATE/$N/reserved")"; fi
			note=$(dirty "$wt" | wc -l)
			if [ "$note" != 0 ]; then say "    not committed: $note files"; fi
		fi
	done
	if [ $any = 0 ]; then
		if [ "$only" = --review ]; then say "No ticket is waiting for review."; else say "No tickets in flight."; fi
	fi
}

cmd_play() {
	local wt recipe
	known "${1:-}"
	wt=$(wt_of game)
	recipe=${2:-$(default_recipe)}
	if [ "$recipe" = menu ]; then recipe=""; fi
	[ -z "$recipe" ] || recipe_exists "$recipe"
	if [ "$(cat "$wt/.godot/ticket_import" 2>/dev/null)" != "$(git -C "$wt" rev-parse HEAD)" ] || [ -n "$(dirty "$wt")" ]; then
		say "preparing ..."
		import
	else
		native || true
	fi
	if dry; then say "DRY RUN: godot --path $wt${recipe:+ -- --sandbox=$recipe}"; return; fi
	if [ -n "$recipe" ]; then exec godot --path "$wt" -- "--sandbox=$recipe"; else exec godot --path "$wt"; fi
}

# --- preview -----------------------------------------------------------------------------------------------

cmd_preview() {
	local wt recipe src out n me
	known "${1:-}"
	wt=$(wt_of game)
	recipe=${2:-$(default_recipe)}
	[ -z "$recipe" ] || recipe_exists "$recipe"
	src=$(git -C "$wt" rev-parse --short HEAD)
	if [ -n "$(dirty "$wt")" ]; then
		say "note: the preview contains changes that are not committed"
		src+=+
	fi
	import
	mkdir -p "$wt/build/web"
	touch "$wt/build/.gdignore" "$STATE/$N/log/export.start"
	heavy export "$wt" godot --headless --path . --export-release Web build/web/index.html || die "the export failed: $STATE/$N/log/export.log"
	[ "$wt/build/web/index.pck" -nt "$STATE/$N/log/export.start" ] || die "the export wrote nothing: $STATE/$N/log/export.log"
	out=$(PAGES_URL=$(url_of game) PAGES_SRC=$src "$TOOLS/publish_pages.sh" "$wt/build/web" "preview/$N" --title "$(get title)" --recipe "$recipe") || die "publishing failed"
	say "$out"
	if dry && ! is_local game; then return; fi
	put preview_recipe "$recipe"
	if [ -z "$recipe" ]; then forget preview_recipe; fi
	put preview_commit "$(git -C "$wt" rev-parse HEAD)$([ "${src%+}" = "$src" ] || echo +)"
	me=$N
	for n in $(sed -nE 's/^removed the oldest preview, #([0-9]+).*/\1/p' <<< "$out"); do
		N=$n
		if has branch; then forget preview_commit preview_recipe; fi
	done
	N=$me
	say "preview: $(preview_link)   (GitHub needs a minute or two to show it)"
	say "all of them: $(site)/preview/"
}

# --- pr, changes -------------------------------------------------------------------------------------------

check_ready() {
	local repo wt files
	for repo in $(repos); do
		wt=$(wt_of "$repo")
		[ -d "$wt" ] || die "$wt is gone"
		[ "$(git -C "$wt" branch --show-current)" = "$(get branch)" ] || die "$wt is not on $(get branch)"
		[ -z "$(dirty "$wt")" ] || die "commit or remove these first, in $wt:
$(dirty "$wt")"
	done
	files=$(git -C "$(wt_of game)" diff --name-only "$REMOTE/$(base_of game)...HEAD" -- docs/LEDGER.md docs/ledger_sessions.json)
	[ -z "$files" ] || die "the ledger is only ever changed on $(base_of game). Take these out of the branch: $files"
}

# ensure_pr <repo> <body file>: opens the pull request, or updates its text.
ensure_pr() {
	local repo=$1 body=$2 slug url title
	slug=$(slug_of "$repo") title="$(get title) (ticket #$N)"
	if ! has "pr_$repo"; then
		if dry; then
			gh_do pr create -R "$slug" --base "$(base_of "$repo")" --head "$(get branch)" --title "$title" --body-file "$body"
			url="https://github.com/$slug/pull/0"
		else
			url=$(gh pr list -R "$slug" --head "$(get branch)" --state open --json url -q '.[0].url // ""')
			[ -n "$url" ] || url=$(gh pr create -R "$slug" --base "$(base_of "$repo")" --head "$(get branch)" --title "$title" --body-file "$body" | tail -n 1)
		fi
		[[ ${url##*/} =~ ^[0-9]+$ ]] || die "did not get a pull request from GitHub: $url"
		put "url_$repo" "$url"
		put "pr_$repo" "${url##*/}"
	fi
	gh_do pr edit "$(get "pr_$repo")" -R "$slug" --body-file "$body" > /dev/null
}

write_blender_body() {
	cat <<-TEXT
	Models, animations or map for $(slug_of game)#$N. The hand-over is in the game pull request: $(get url_game)

	Both are merged together by \`tools/ticket.sh merge $N\` in the game repo.

	🤖 Generated with [Claude Code](https://claude.com/claude-code)
	TEXT
}

write_game_body() {
	local r; r=$(default_recipe)
	cat "$(wt_of game)/.ticket/handover.md"
	printf '\n## Play it\n'
	if has preview_commit; then printf -- '- Browser: %s\n' "$(preview_link)"; fi
	printf -- '- Desktop: `tools/play.sh %s`%s\n' "$N" "${r:+ (opens the recipe \`$r\`)}"
	if has url_blender; then printf '\nGoes together with %s\n' "$(get url_blender)"; fi
	printf '\nCloses #%s\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)\n' "$N"
}

cmd_pr() {
	local wt repo r body with_blender=0
	known "${1:-}"
	not_merging
	wt=$(wt_of game) body=$STATE/$N/body.md
	lock
	for repo in $(repos); do fetch "$repo"; done
	unlock
	check_ready
	if [ "$(ahead game)" = 0 ]; then die "nothing is committed on $(get branch) yet"; fi
	if [ ! -s "$wt/.ticket/handover.md" ] || grep -q '^TODO' "$wt/.ticket/handover.md"; then die "fill in $wt/.ticket/handover.md first"; fi
	r=$(default_recipe)
	if [ -n "$r" ]; then recipe_exists "$r"; else say "note: no recipe in $wt/.ticket/recipe; the owner starts in the main menu"; fi
	if has worktree_blender; then
		if [ "$(ahead blender)" != 0 ]; then with_blender=1; else say "note: nothing committed in the Blender repo, so no pull request there"; fi
	fi
	push game "$(get branch):refs/heads/$(get branch)"
	if [ $with_blender = 1 ]; then
		push blender "$(get branch):refs/heads/$(get branch)"
		write_blender_body > "$body"
		ensure_pr blender "$body"
	fi
	write_game_body > "$body"
	ensure_pr game "$body"
	if [ $with_blender = 1 ]; then # Once more: now there is a game pull request to link to.
		write_blender_body > "$body"
		ensure_pr blender "$body"
	fi
	put state review
	has preview_commit || say "note: there is no preview yet (ticket.sh preview $N)"
	say "#$N waits for review: $(get url_game)  $(get url_blender)"
}

cmd_changes() {
	known "${1:-}"; shift
	[ $# -gt 0 ] || die "say what should change"
	not_merging
	put state changes
	printf -- '- %s\n' "$*" >> "$(wt_of game)/.ticket/changes.md"
	if has pr_game; then gh_do pr comment "$(get pr_game)" -R "$(slug_of game)" --body "Changes requested: $*" > /dev/null; fi
	say "#$N: noted in $(wt_of game)/.ticket/changes.md. When done: ticket.sh preview $N, ticket.sh pr $N"
}

# --- merge -------------------------------------------------------------------------------------------------

# Rows of the generator table as name|where|reads|writes|command, without spaces around the bars.
table_rows() { sed -E '/^[[:space:]]*(#|$)/d; s/[[:space:]]*\|[[:space:]]*/|/g'; }
# The table of both branches: they may differ, and the file itself may be in conflict.
both_tables() {
	{ git -C "$(wt_of game)" show "HEAD:tools/generators.txt"; git -C "$(wt_of game)" show "$REMOTE/$(base_of game):tools/generators.txt"; } 2>/dev/null | table_rows | sort -u
}

# matches <path> <patterns...>: patterns are shell globs, * also crosses folders.
matches() {
	local path=$1 p; shift
	for p in "$@"; do
		# shellcheck disable=SC2053
		[[ $path != $p ]] || return 0
	done
	return 1
}
# any_matches <file with paths> <patterns separated by spaces>
any_matches() {
	local path patterns
	read -ra patterns <<< "$2"
	while IFS= read -r path; do
		if matches "$path" "${patterns[@]}"; then return 0; fi
	done < "$1"
	return 1
}

# Starts merging the base branch into the ticket's branch, unless that is done or under way.
begin_merge() {
	local repo=$1 wt base mb log
	wt=$(wt_of "$repo") base=$REMOTE/$(base_of "$repo") log=$STATE/$N/log/merge_$1.log
	if merging "$wt"; then return; fi
	if [ -n "$(dirty "$wt")" ] && ! has due; then die "commit these first, in $wt:
$(dirty "$wt")"; fi
	if git -C "$wt" merge-base --is-ancestor "$base" HEAD; then return; fi
	if [ "$(ahead "$repo")" = 0 ]; then git -C "$wt" merge -q --ff-only "$base"; return; fi
	mb=$(git -C "$wt" merge-base "$base" HEAD)
	git -C "$wt" diff --no-renames --name-only "$mb" HEAD | sed "s/^/$repo:/" >> "$STATE/$N/ours"
	git -C "$wt" diff --no-renames --name-only "$mb" "$base" | sed "s/^/$repo:/" >> "$STATE/$N/theirs"
	put "before_$repo" "$(git -C "$wt" rev-parse HEAD)"
	git -C "$wt" merge --no-ff --no-commit "$base" > "$log" 2>&1 || merging "$wt" || die "git could not merge: $(cat "$log")"
}

# Adds to `due` every generator with something it reads or writes changed on both sides.
find_due() {
	local name where reads writes cmd
	has ours && has theirs || return 0
	while IFS='|' read -r name where reads writes cmd; do
		: "$where" "$cmd"
		if any_matches "$STATE/$N/ours" "$reads $writes" && any_matches "$STATE/$N/theirs" "$reads $writes"; then echo "$name" >> "$STATE/$N/due"; fi
	done < <(both_tables)
}

import_settings() { git -C "$1" show ":$2:$3" 2>/dev/null | sed -n '/^\[params\]/,$p'; }

# Takes generated files out of the conflict. What is put there is only a placeholder with a date of 1970:
# the generator has to replace it, which `check_placeholders` makes sure of.
settle_generated() {
	local repo=$1 wt f patterns files
	wt=$(wt_of "$repo")
	merging "$wt" || return 0
	read -ra patterns <<< "$(both_tables | cut -d'|' -f4 | tr '\n' ' ')"
	mapfile -d '' -t files < <(git -C "$wt" diff --name-only --diff-filter=U -z)
	for f in ${files[@]+"${files[@]}"}; do
		# Deleted on one side: that is a decision.
		git -C "$wt" cat-file -e ":2:$f" 2>/dev/null && git -C "$wt" cat-file -e ":3:$f" 2>/dev/null || continue
		if matches "$repo:$f" "${patterns[@]}"; then
			git -C "$wt" checkout -q --theirs -- "$f"
			touch -d @0 -- "$wt/$f"
			git -C "$wt" add -- "$f"
			echo "$wt/$f" >> "$STATE/$N/placeholders"
			say "  generated, will be made again: $repo:$f"
		elif [[ $f == *.import ]] && [ "$(import_settings "$wt" 2 "$f")" = "$(import_settings "$wt" 3 "$f")" ]; then
			git -C "$wt" checkout -q --theirs -- "$f"
			git -C "$wt" add -- "$f"
			say "  same import settings, the import rewrites the rest: $repo:$f"
		elif [[ $repo:$f == blender:renders/* ]]; then
			git -C "$wt" checkout -q --ours -- "$f"
			git -C "$wt" add -- "$f"
			say "  picture for the README, the ticket's version stays: $f"
		fi
	done
}

unmerged() { git -C "$(wt_of "$1")" diff --name-only --diff-filter=U; }

run_generators() {
	local name where reads writes cmd wt imported=0
	has due || return 0
	wt=$(wt_of game)
	forget written
	while IFS='|' read -r name where reads writes cmd <&3; do
		# Also due when it reads what an earlier one has just written.
		grep -qx "$name" "$STATE/$N/due" || any_matches "$STATE/$N/written" "$reads" || continue
		if [ "$where" = blender ]; then
			has worktree_blender || die "$name has to run again, and that needs the Blender repo. Run: ticket.sh blender $N, then ticket.sh merge $N --continue"
			say "  running $name (Blender)"
			# arena.py reports a bad map (a pad inside a crate) as a line with ERROR and still ends normally.
			heavy "generate_$name" "$(wt_of blender)" bash -c "$cmd" && ! grep '^ERROR' "$STATE/$N/log/generate_$name.log" ||
				die "$name failed: $STATE/$N/log/generate_$name.log. Fix the script, 'git add' it, then: ticket.sh merge $N --continue"
		else
			if [ $imported = 0 ]; then import; imported=1; fi
			say "  running $name (Godot)"
			heavy "generate_$name" "$wt" bash -c "$cmd" || die "$name failed: $STATE/$N/log/generate_$name.log"
		fi
		tr ' ' '\n' <<< "$writes" >> "$STATE/$N/written"
	done 3< <(table_rows < "$wt/tools/generators.txt")
}

check_placeholders() {
	local f
	has placeholders || return 0
	while IFS= read -r f; do
		[ "$(stat -c %Y -- "$f" 2>/dev/null || echo 0)" != 0 ] || die "nothing has made $f again. Check tools/generators.txt, or make it by hand, then: ticket.sh merge $N --continue"
	done < "$STATE/$N/placeholders"
}

commit_merge() {
	local repo=$1 wt
	wt=$(wt_of "$repo")
	git -C "$wt" add -u
	if [ "$repo" = game ]; then git -C "$wt" add -- assets game; else git -C "$wt" add -- scenes exports; fi
	if merging "$wt"; then
		git -C "$wt" commit -q --no-edit
	elif ! git -C "$wt" diff --cached --quiet; then
		if [ "$repo" = blender ] && [ "$(ahead blender)" = 0 ]; then
			# Only there to run the scripts: the ticket has nothing of its own in this repo.
			git -C "$wt" reset -q --hard
		else
			git -C "$wt" commit -q -m "Regenerate after merging $(base_of "$repo")"
		fi
	fi
	[ -z "$(dirty "$wt")" ] || die "not committed after the merge, in $wt:
$(dirty "$wt")
Commit or remove these, then: ticket.sh merge $N --continue"
}

run_tests() {
	local wt tree log failed t
	wt=$(wt_of game)
	tree=$(git -C "$wt" rev-parse 'HEAD^{tree}')
	if [ "$(get tested)" = "$tree" ]; then say "tests: passed before with exactly these files"; return; fi
	say "running the tests (a few minutes) ..."
	log=$STATE/$N/log/tests.log
	heavy tests "$wt" timeout 1800 godot --headless --path . -s tests/run_tests.gd || true
	if ! grep -qE '^[0-9]+ passed, 0 failed' "$log"; then
		failed=$(sed -nE 's/^FAIL  .* :: (.*)$/\1/p' "$log")
		if [ -z "$failed" ] || ! grep -qE '^[0-9]+ passed' "$log" || grep -q '^FAIL .*does not compile' "$log"; then die "the tests did not get through: $log. Nothing was merged."; fi
		for t in $failed; do
			[[ $FLAKY == *" $t "* ]] || die "tests failed, nothing was merged:
$(grep -A3 '^FAIL' "$log")
Fix it in $wt, commit there, then: ticket.sh merge $N --continue"
		done
		for t in $failed; do
			say "$t fails by chance now and then: once more"
			heavy "tests_$t" "$wt" timeout 600 godot --headless --path . -s tests/run_tests.gd -- "--only=$t" || die "$t failed twice: $STATE/$N/log/tests_$t.log. Nothing was merged."
		done
	fi
	say "tests: $(grep -E '^[0-9]+ passed' "$log")"
	heavy playthrough "$wt" timeout 300 godot --headless --path . --fixed-fps 64 res://tests/e2e/e2e.tscn -- --scripted || die "the scripted playthrough failed, nothing was merged: $STATE/$N/log/playthrough.log"
	say "playthrough: $(grep -E '[0-9]+ checks' "$STATE/$N/log/playthrough.log" | tail -n 1)"
	[ ! -f "$wt/tools/net_test.py" ] || heavy net "$wt" timeout 120 python3 tools/net_test.py || die "the LAN test failed, nothing was merged: $STATE/$N/log/net.log"
	put tested "$tree"
}

up_to_date() {
	local repo
	for repo in "$@"; do
		fetch "$repo"
		git -C "$(wt_of "$repo")" merge-base --is-ancestor "$REMOTE/$(base_of "$repo")" HEAD || return 1
	done
}

merge_pr() {
	local repo=$1 slug head pr try log=$STATE/$N/log/gh_merge.log
	slug=$(slug_of "$repo") head=$(git -C "$(wt_of "$repo")" rev-parse HEAD) pr=$(get "pr_$repo")
	if [ "$(gh pr view "$pr" -R "$slug" --json state -q .state)" != MERGED ]; then
		push "$repo" "$(get branch):refs/heads/$(get branch)"
		# GitHub needs a moment after a push to work out that a pull request can be merged.
		for try in 1 2 3 4 5 6; do
			if gh pr merge "$pr" -R "$slug" --squash --match-head-commit "$head" > "$log" 2>&1; then break; fi
			sleep "${TICKET_RETRY_SEC:-$((try * 3))}"
		done
		[ "$(gh pr view "$pr" -R "$slug" --json state -q .state)" = MERGED ] || die "GitHub did not merge $(get "url_$repo"): $(cat "$log")
Everything is still here; try again with: ticket.sh merge $N --continue"
	fi
	put "merged_$repo" "$head"
	say "merged: $(get "url_$repo")"
}

abort_merge() {
	local repo wt
	[ "$(get state)" = merging ] || die "#$N is not being merged"
	! has merged_blender || die "the Blender half is already merged on GitHub; this cannot be taken back here"
	for repo in $(repos); do
		wt=$(wt_of "$repo")
		if merging "$wt"; then
			git -C "$wt" reset -q --hard "$(get "before_$repo")"
			say "$wt is back at $(git -C "$wt" log -1 --format='%h %s')"
		fi
	done
	forget ours theirs due written placeholders texts
	put state review
}

stop_for_texts() {
	local repo f texts="" marked
	for repo in "$@"; do
		while IFS= read -r f; do [ -z "$f" ] || texts+="$(wt_of "$repo")/$f"$'\n'; done < <(unmerged "$repo")
	done
	if [ -n "$texts" ]; then
		printf '%s' "$texts" >> "$STATE/$N/texts" # all there ever were, to look for forgotten markers
		say "
These need a decision. Between <<<<<<< and ======= is the ticket's side, from there to >>>>>>> what $REMOTE has:"
		printf '%s' "$texts" | sed 's/^/  /'
		say "
Edit them, 'git add' them in their worktree, then: ticket.sh merge $N --continue
Generated files are taken care of after that. To go back to before the merge: ticket.sh merge $N --abort"
		exit 3
	fi
	if has texts; then
		marked=$(while IFS= read -r f; do [ ! -f "$f" ] || grep -lE '^(<<<<<<<|>>>>>>>) ' -- "$f" || true; done < <(sort -u "$STATE/$N/texts"))
		[ -z "$marked" ] || die "there are still conflict markers in: $marked"
	fi
}

cmd_merge() {
	local mode=${2:-} repo active round title
	known "${1:-}"
	case $mode in ''|--continue|--abort) ;; *) die "usage: merge <issue> [--continue | --abort]" ;; esac
	exclusive
	if [ "$mode" = --abort ]; then abort_merge; return; fi
	mkdir -p "$STATE/$N/log"
	has pr_game || die "#$N has no pull request yet (ticket.sh pr $N)"
	case $(get state) in
		review) check_ready ;;
		merging) [ "$mode" = --continue ] || die "a merge of #$N has begun: use --continue or --abort" ;;
		*) die "#$N is not waiting for review: ticket.sh pr $N first" ;;
	esac
	put state merging

	for round in 1 2 3; do
		active=()
		for repo in $(repos); do has "merged_$repo" || active+=("$repo"); done
		say "bringing #$N up to date with $REMOTE"
		lock
		for repo in "${active[@]}"; do fetch "$repo"; done
		unlock
		for repo in "${active[@]}"; do begin_merge "$repo"; done
		find_due
		for repo in "${active[@]}"; do settle_generated "$repo"; done
		stop_for_texts "${active[@]}"
		run_generators
		check_placeholders
		import
		for repo in "${active[@]}"; do commit_merge "$repo"; done
		forget ours theirs due written placeholders texts
		run_tests
		for repo in "${active[@]}"; do
			[ -z "$(dirty "$(wt_of "$repo")")" ] || die "the tests left changes behind in $(wt_of "$repo"):
$(dirty "$(wt_of "$repo")")"
		done
		lock
		if up_to_date "${active[@]}"; then unlock; break; fi
		unlock
		say "$REMOTE has moved meanwhile"
		[ "$round" != 3 ] || die "$REMOTE keeps moving; try again later with --continue"
	done

	if dry; then
		say "DRY RUN: would now push the branch, squash-merge $(get url_blender) $(get url_game), close #$N and clean up"
		return
	fi
	# Blender first: master never has models whose scripts are missing.
	for repo in "${active[@]}"; do
		if has "pr_$repo"; then merge_pr "$repo"; fi
	done
	if [ "$(gh issue view "$N" -R "$(slug_of game)" --json state -q .state)" != CLOSED ]; then
		gh issue close "$N" -R "$(slug_of game)" --reason completed > /dev/null || say "note: could not close issue #$N"
	fi
	title=$(get title)
	remove_ticket
	say "
#$N is merged: $title
Next, by the main session:
  1. git -C '$GAME' pull --ff-only
     '$GAME/tools/native_build.sh' && godot --headless --path '$GAME' --import    (or the game does not start from the main folder)"
	if [ -n "$BLENDER" ]; then say "     git -C '$BLENDER' pull --ff-only"; fi
	say "  2. update the ledger in the main folder, commit and push it
  3. only when the owner wants it live: gh workflow run release.yml"
}

# --- drop, clean -------------------------------------------------------------------------------------------

# Removes ticket N's worktrees, branches and preview. The callers have made sure it may go. What was known
# about it, with the logs, moves to .git/tickets-done/.
remove_ticket() {
	local repo wt main branch
	branch=$(get branch)
	[[ $branch == ticket/"$N"-* ]] || die "odd branch name '$branch', nothing removed"
	PAGES_URL=$(url_of game) "$TOOLS/publish_pages.sh" --remove "$N" || say "note: could not take the preview down; later: tools/publish_pages.sh --remove $N"
	lock
	for repo in $(repos); do
		wt=$(wt_of "$repo") main=$(main_of "$repo")
		# Only a folder that git itself knows as a worktree on this ticket's branch.
		if git -C "$main" worktree list --porcelain | grep -A2 -Fx "worktree $wt" | grep -qFx "branch refs/heads/$branch"; then
			git -C "$main" worktree remove --force "$wt"
		elif [ -e "$wt" ]; then
			say "note: left $wt alone, it is not a worktree on $branch"
		fi
		git -C "$main" worktree prune
		if git -C "$main" rev-parse -q --verify "refs/heads/$branch" > /dev/null; then git -C "$main" branch -q -D "$branch"; fi
		if [ -n "$(git -C "$main" ls-remote --heads "$REMOTE" "$branch")" ]; then push "$repo" --delete "refs/heads/$branch"; fi
	done
	mkdir -p "$COMMON/tickets-done"
	mv -- "$STATE/$N" "$COMMON/tickets-done/$N-$(date +%Y%m%d-%H%M%S)"
	unlock
}

cmd_drop() {
	local repo wt
	known "${1:-}"
	say "dropping #$N ($(get title)) removes for good:"
	for repo in $(repos); do
		wt=$(wt_of "$repo")
		say "  $wt"
		say "  branch $(get branch) of the $repo repo, here and on $REMOTE"
		if [ -d "$wt" ]; then
			git -C "$wt" log --format='      %h %s' "$REMOTE/$(base_of "$repo")..HEAD"
			dirty "$wt" | sed 's/^/      not committed: /'
		fi
		if has "pr_$repo"; then say "  closes $(get "url_$repo")"; fi
	done
	if has preview_commit; then say "  preview $(preview_link)"; fi
	say "Issue #$N stays open."
	if has merged_blender; then die "its Blender half is already merged; finish with ticket.sh merge $N --continue"; fi
	if [ "${2:-}" != --yes ]; then say "Nothing done yet. To go ahead: ticket.sh drop $N --yes"; return; fi
	if dry && ! is_local game; then say "DRY RUN: nothing removed"; return; fi
	exclusive
	for repo in $(repos); do
		if has "pr_$repo"; then gh_do pr close "$(get "pr_$repo")" -R "$(slug_of "$repo")" --comment "Dropped after review." > /dev/null || say "note: could not close $(get "url_$repo")"; fi
	done
	remove_ticket
	say "dropped #$N"
}

# Is everything of this ticket in merged pull requests?
fully_merged() {
	local repo wt
	for repo in $(repos); do
		wt=$(wt_of "$repo")
		[ -d "$wt" ] || continue
		if has "pr_$repo"; then
			[ "$(gh pr view "$(get "pr_$repo")" -R "$(slug_of "$repo")" --json state,headRefOid -q '.state + " " + .headRefOid')" = "MERGED $(git -C "$wt" rev-parse HEAD)" ] || return 1
		else
			[ "$(ahead "$repo")" = 0 ] || return 1
		fi
		[ -z "$(dirty "$wt")" ] || return 1
	done
}

cmd_clean() {
	local issue pr any=0
	exclusive
	for N in $(each_ticket); do
		issue=$(gh issue view "$N" -R "$(slug_of game)" --json state -q .state) || { say "#$N: GitHub did not answer, left alone"; continue; }
		pr=""
		if has pr_game; then pr=$(gh pr view "$(get pr_game)" -R "$(slug_of game)" --json state -q .state); fi
		[ "$issue" = CLOSED ] || [ "$pr" = MERGED ] || [ "$pr" = CLOSED ] || continue
		any=1
		if fully_merged; then
			if dry; then say "DRY RUN: would remove #$N, it is merged"; else remove_ticket; say "removed #$N, it is merged"; fi
		elif [ "${1:-}" = --yes ]; then
			if dry; then say "DRY RUN: would remove #$N"; else remove_ticket; say "removed #$N (issue $issue, pull request ${pr:-none})"; fi
		else
			say "#$N is closed (issue $issue, pull request ${pr:-none}) but has work that was never merged: ticket.sh drop $N shows it, ticket.sh clean --yes removes it"
		fi
	done
	if [ $any = 0 ]; then say "Nothing to clean."; fi
}

N=""
cmd=${1:-help}
[ $# = 0 ] || shift
case $cmd in
	start|blender|reserve|status|preview|pr|changes|merge|drop|clean|play) "cmd_$cmd" "$@" ;;
	help|-h|--help) usage ;;
	*) usage >&2; exit 2 ;;
esac
