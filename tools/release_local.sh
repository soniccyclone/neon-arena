#!/usr/bin/env bash
# Builds the Linux and Windows downloads of a release on this machine, in a container (podman), and leaves them in a folder.
# The same steps as the Release workflow on GitHub (tools/release_steps.sh is shared). The tests take about 14 minutes, all the rest one or two.
# No macOS: that takes a Mac, so the workflow.
#
#   tools/release_local.sh                      tests, builds, checks; prints what publishing would do. Nothing leaves this machine
#   tools/release_local.sh --publish            the same, then creates the GitHub release. Only when the owner has asked for a release
#   tools/release_local.sh --publish --dry-run  everything but the last command, which is printed
#
#   --commit=NAME   another commit than origin/master. It has to be on GitHub, in a branch
#   --tag=NAME      another tag than the next one in the workflow's numbering
#   --no-tests      when the merge has just run them
#   --out=FOLDER    where the zips go (default build/release-local/TAG in this folder)
#
# The commit is taken from git, never from the working folder. Everything that compiles, imports, tests or exports sees only /src, has no
# network and a home of its own. Afterwards every file is searched for this machine's home path, user name and host name (tools/release_scan.py).
#
# RELEASE_CACHE   Godot itself, kept between runs, and the checkout while it runs (default ~/.cache/neon-arena-release)
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
say() { echo "release: $*"; }
die() { say "$*" >&2; exit 1; }
usage() { sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

wanted=origin/master tag="" out="" tests=1 publish=0 dry=0
for option in "$@"; do
	case $option in
		--publish) publish=1 ;;
		--dry-run) dry=1 ;;
		--no-tests) tests=0 ;;
		--commit=?*) wanted=${option#*=} ;;
		--tag=?*) tag=${option#*=} ;;
		--out=?*) out=${option#*=} ;;
		*) usage ;;
	esac
done
[ $dry = 0 ] || [ $publish = 1 ] || die "--dry-run belongs to --publish. Without --publish nothing is uploaded anyway"
[ -z "$tag" ] || [[ $tag =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "not a tag: $tag"
for program in podman git gh curl unzip python3 flock; do command -v $program > /dev/null || die "$program is missing"; done

# One of the few slots for heavy work, for the whole run.
[ -n "${HEAVY_HELD:-}" ] || exec "$root/tools/heavy.sh" "$0" "$@"
# heavy.sh gives its jobs a user folder of their own. Podman would keep a second set of images there.
[ -z "${HEAVY_REAL_DATA:-}" ] || export XDG_DATA_HOME=$HEAVY_REAL_DATA

cache=${RELEASE_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/neon-arena-release}
mkdir -p "$cache"
exec 7> "$cache/lock"
flock -n 7 || die "another local release is being built"

platforms=(linux windows)
work=$(mktemp -d "$cache/checkout.XXXXXX")
src=$work/src
container=neon-release-$$
finish() {
	podman rm -f -t 0 "$container" > /dev/null 2>&1 || true
	rm -rf "$work"
}
trap finish EXIT
trap 'exit 130' INT TERM

times=()
begun=$SECONDS
# Runs one step, keeps what it says in a file, and shows the end of that only if it fails.
step() { # name command...
	local name=$1 since=$SECONDS log
	shift
	log=$work/$(tr -c 'a-z0-9\n' '_' <<< "${name,,}").log
	say "$name ..."
	# Not `if step`: that would switch off set -e inside the functions.
	set +e
	(set -e; "$@") > "$log" 2>&1 7>&-
	local code=$?
	set -e
	times+=("$(printf '%5d s  %s' $((SECONDS - since)) "$name")")
	if [ $code != 0 ]; then
		cp "$log" "$cache/failed.log"
		tail -n 40 "$log" >&2
		die "$name failed (all of it: $cache/failed.log)"
	fi
	last=$log
}
show() { grep -aE "$1" "$last" | uniq | sed 's/^/    /' || true; }

# --- which commit, which tag
cd "$root"
git fetch -q origin
if [ "$wanted" = origin/master ]; then
	commit=$(git ls-remote origin refs/heads/master | cut -f 1)
else
	commit=$(git rev-parse -q --verify "$wanted^{commit}") || die "no such commit: $wanted"
fi
# Asked of GitHub itself: what this clone remembers of its branches can be old.
pushed() {
	local head
	while read -r head _; do
		! git merge-base --is-ancestor "$commit" "$head" 2> /dev/null || return 0
	done < <(git ls-remote --heads origin)
	return 1
}
if [ -z "$commit" ] || ! pushed; then die "$wanted is not on GitHub: push it first"; fi
short=$(git rev-parse --short=7 "$commit")
if [ -z "$tag" ]; then
	# The numbers are those of the workflow's runs. One that is still running will take the next.
	runs=$(gh run list --workflow release.yml --limit 20 --json number,status --jq '"\(map(.number) | max // 0) \(map(select(.status != "completed")) | length)"') \
		|| die "cannot ask GitHub for the last release: name one with --tag="
	read -r last_run unfinished <<< "$runs"
	tag=$(tools/release_steps.sh tag $((last_run + 1)) "$unfinished")
fi
tag_is_free() { [ -z "$(git ls-remote --tags origin "refs/tags/$tag")" ] || die "there is a $tag already"; }
tag_is_free
out=${out:-$root/build/release-local/$tag}
mkdir -p "$out"
out=$(cd "$out" && pwd)
[ -z "$(ls -A "$out")" ] || die "there is something in $out already"
say "$tag from $short ($(git log -1 --format=%s "$commit"))"

# --- a clean checkout, without a git folder: that would hold paths and a name
checkout() {
	mkdir "$src"
	git archive "$commit" | tar -x -C "$src"
	if [ ! -f "$src/tools/release_steps.sh" ]; then
		echo "this commit is older than release_steps.sh: taking the one of this folder"
		cp "$root/tools/release_steps.sh" "$src/tools/"
	fi
}
step "Checkout" checkout
show "older than"

# --- Godot, the version and the address from the workflow
setting() { sed -n "s/^  $1: *//p" "$src/.github/workflows/release.yml"; }
GODOT_VERSION=$(setting GODOT_VERSION) GODOT_BASE=$(setting GODOT_BASE)
export GODOT_VERSION GODOT_BASE
[ -n "$GODOT_VERSION" ] && [ -n "$GODOT_BASE" ] || die "the workflow does not say which Godot"
godot=$cache/godot-$GODOT_VERSION
if [ ! -x "$godot/godot" ]; then
	rm -rf "$godot.new"
	step "Download Godot (once)" "$src/tools/release_steps.sh" fetch_godot "$godot.new"
	mv "$godot.new" "$godot"
fi
templates=""
for folder in "$cache/templates" "${NATIVE_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/neon-arena-native}/templates/godot/export_templates" \
	"${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates"; do
	there=$folder/$GODOT_VERSION.stable
	if [ -s "$there/linux_release.x86_64" ] && [ -s "$there/windows_release_x86_64.exe" ]; then templates=$there; break; fi
done
if [ -z "$templates" ]; then
	rm -rf "$cache/templates.new"
	step "Download the export templates (once)" "$src/tools/release_steps.sh" fetch_templates "$cache/templates.new"
	mkdir -p "$cache/templates"
	mv "$cache/templates.new/$GODOT_VERSION.stable" "$cache/templates/"
	rm -rf "$cache/templates.new"
	templates=$cache/templates/$GODOT_VERSION.stable
fi

# --- the C++ part: native_build.sh starts the container with the compilers by itself, as in the workflow
libraries() {
	export NATIVE_CONTAINER=1
	"$src/tools/native_build.sh" linux debug both
	"$src/tools/native_build.sh" all release both
}
step "C++ part" libraries
image=localhost/neon-native:$(git hash-object "$src/native/Containerfile" | cut -c1-12)

# --- the rest, in the same container
inside() { # step of release_steps.sh, with its arguments
	podman run --rm --init --name "$container" --hostname buildbox --network=none --cap-drop=all --security-opt no-new-privileges \
		--security-opt label=disable -v "$src:/src" -v "$godot:/opt/godot:ro" \
		-v "$templates:/home/builder/.local/share/godot/export_templates/$GODOT_VERSION.stable:ro" \
		-e HOME=/home/builder -e PATH=/opt/godot:/usr/local/bin:/usr/bin:/bin -e RELEASE_COMMIT="$short" -w /src \
		"$image" tools/release_steps.sh "$@"
}
step "Look at the libraries" inside libraries linux.debug linux.release windows.release
step "Import" inside import
if [ $tests = 1 ]; then
	step "Tests" inside tests
	show "^[0-9]+ passed, 0 failed"
else
	say "tests skipped"
fi
step "Build the downloads" inside build "$tag" "${platforms[@]}"
step "Check the zips" inside check "$tag" "${platforms[@]}"
show "^check:|C\+\+ part:|^ +[0-9]+  "

# --- the second look, before anything could be uploaded
RELEASE_COMMIT=$short "$src/tools/release_steps.sh" notes "${platforms[@]}" > "$work/notes.md"
scan() {
	python3 -I "$root/tools/release_scan.py" "$src/dist" "$work/notes.md" \
		--known "$templates/linux_release.x86_64" "$templates/windows_release_x86_64.exe" "$src/LICENSE"
}
step "Scan for this machine" scan
show "^scan:"
used=$(du -sh "$work" | cut -f 1)
mv "$src"/dist/*.zip "$out/"
mv "$work/notes.md" "$out/notes.md"

zips=()
for flavour in "" -dev; do for platform in "${platforms[@]}"; do zips+=("$out/neon-arena-$tag$flavour-$platform.zip"); done; done
release=(gh release create "$tag" "${zips[@]}" --target "$commit" --title "Neon Arena $tag" --notes-file "$out/notes.md" --generate-notes)
upload() {
	pushed || die "$short is no longer on GitHub"
	tag_is_free
	"${release[@]}"
}
[ $publish = 0 ] || [ $dry = 1 ] || { step "Upload" upload; show "https://"; }

echo
printf '%s\n' "${times[@]}" "$(printf '%5d s  in total' $((SECONDS - begun)))"
echo
(cd "$out" && du -h --apparent-size -- *.zip)
say "in $out"
say "disk: $used while it ran (gone now), $(du -sh "$out" | cut -f 1) for these zips, $(du -sh "$cache" --exclude='checkout.*' | cut -f 1) for Godot in $cache"
say "no macOS download: that one needs the Release workflow"
if [ $publish = 1 ] && [ $dry = 0 ]; then
	say "published: $tag"
else
	say "NOT published. This would do it:"
	printf '%q ' "${release[@]}"
	printf '\n\n'
	say "with these notes, and GitHub's list of changes below them:"
	cat "$out/notes.md"
fi
