#!/usr/bin/env bash
# Builds the C++ part of the game (native/) and puts the libraries into game/native/bin, where Godot finds them.
#
#   tools/native_build.sh                       what this machine needs to play and test: linux, debug and release, dev
#   tools/native_build.sh linux debug normal    the same as the players have it, without the instrumentation
#   tools/native_build.sh windows release both  for the Windows exports
#   tools/native_build.sh all                   linux and windows
#   tools/native_build.sh list [dev|normal]     builds nothing: only makes the game load that flavour, from the libraries that are there
#   tools/native_build.sh clean                 takes them away again: the game then runs on its scripts alone
#
# Platforms: linux, windows, macos (only on a Mac), all. Variants: debug (what `godot` itself loads), release (what an exported game
# loads), both (default). Flavours: dev (default) can measure where the time goes, normal has nothing of that compiled in (metrics=no,
# native/src/neon_metrics.h), both. They lie side by side; the game loads the one that was asked for last, after `both` dev.
# Nothing changed since the last build: it says so and is done at once.
#
# With scons and the compiler on this machine (g++, x86_64-w64-mingw32-g++) it uses them; without, a container with podman
# (native/Containerfile). What it downloads and compiles is kept in NATIVE_CACHE (default ~/.cache/neon-arena-native) and shared by
# all worktrees; deleting that folder only costs time.
#
# NATIVE_CONTAINER=1   the container anyway: a Linux library from here runs only where glibc is as new as here. The release does this.
# NATIVE_FORCE=1       build even if nothing changed
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
bin=$root/game/native/bin
cache=${NATIVE_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/neon-arena-native}
listed=res://game/native/bin/neon_native.gdextension
# heavy.sh gives its jobs a user folder of their own. Podman would keep a second set of images there.
[ -z "${HEAVY_REAL_DATA:-}" ] || export XDG_DATA_HOME=$HEAVY_REAL_DATA
say() { echo "native: $*"; }
die() { say "$*" >&2; exit 1; }
usage() { sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
pin() { sed -n "s/^$1=//p" "$root/native/godot-cpp.version"; }

commit=$(pin commit)
api=$(pin api_version)

library() { # platform variant flavour
	local what=$2
	[ "$3" != dev ] || what=$2.dev
	case $1 in
		linux) echo "libneon_native.linux.template_$what.x86_64.so" ;;
		windows) echo "libneon_native.windows.template_$what.x86_64.dll" ;;
		macos) echo "libneon_native.macos.template_$what.universal.dylib" ;;
	esac
}

# A normal library must have nothing of the instrumentation in it, and a dev one has to: the names of its classes are in there as text.
check_flavour() { # file flavour
	local found=0
	! LC_ALL=C grep -qa "NeonPerf" "$1" || found=1
	case $2$found in
		normal1) die "$(basename "$1") should have no instrumentation, and has" ;;
		dev0) die "$(basename "$1") should have instrumentation, and has none" ;;
	esac
}

# Names only what is there. Godot logs an error for a library that is listed and missing, and for nothing else: so without a build there is
# no list at all, and the game asks Native.make() and goes on with its scripts.
write_list() { # flavour
	local platform variant name tag any=0 out known=$root/.godot/extension_list.cfg
	mkdir -p "$bin"
	out=$bin/.list
	printf '[configuration]\n\nentry_symbol = "neon_native_init"\ncompatibility_minimum = "%s"\n\n[libraries]\n\n' "$api" > "$out"
	for platform in linux windows macos; do
		tag=.x86_64
		[ $platform != macos ] || tag=""
		for variant in debug release; do
			name=$(library $platform $variant "$1")
			[ -s "$bin/$name" ] || continue
			check_flavour "$bin/$name" "$1"
			any=1
			echo "$platform.$variant$tag = \"res://game/native/bin/$name\"" >> "$out"
		done
	done
	if [ $any = 0 ]; then
		rm -f "$out" "$bin"/neon_native.gdextension*
		if [ -f "$known" ]; then
			grep -vxF "$listed" "$known" > "$known.new" || true
			if [ -s "$known.new" ]; then mv "$known.new" "$known"; else rm -f "$known" "$known.new"; fi
		fi
		return
	fi
	if cmp -s "$out" "$bin/neon_native.gdextension"; then rm -f "$out"; else mv "$out" "$bin/neon_native.gdextension"; fi
	# The game loads what this file names. An import writes it too, but nobody should need one just for this.
	if [ -d "$root/.godot" ] && ! grep -qxF "$listed" "$known" 2>/dev/null; then echo "$listed" >> "$known"; fi
}

# Which compiler builds for a platform: its name and version, or "container".
compiler() { # platform
	local cxx=g++
	case $1 in
		macos)
			[ "$(uname)" = Darwin ] || die "the macOS library can only be built on a Mac (the release workflow does it)"
			cxx=clang++ ;;
		windows) cxx=x86_64-w64-mingw32-g++ ;;
	esac
	if [ "$1" = macos ] || { [ "${NATIVE_CONTAINER:-0}" != 1 ] && command -v scons > /dev/null && command -v $cxx > /dev/null; }; then
		$cxx --version | head -n 1
	else
		echo container
	fi
}

# godot-cpp as native/godot-cpp.version names it. A copy for each compiler, because it is built where it lies.
fetch_bindings() { # folder
	[ ! -f "$1/SConstruct" ] || return 0
	say "fetching godot-cpp $(pin tag)"
	rm -rf "$1.new"
	git init -q "$1.new"
	git -C "$1.new" fetch -q --depth 1 "$(pin repository)" "$commit"
	git -C "$1.new" -c advice.detachedHead=false checkout -q FETCH_HEAD
	mv "$1.new" "$1"
}

options() { # platform variant flavour
	echo "platform=$1 target=template_$2 api_version=$api production=yes metrics=$([ "$3" = dev ] && echo yes || echo no)"
	case $1 in
		linux) echo "arch=x86_64" ;;
		windows) echo "arch=x86_64 use_mingw=yes" ;;
		macos) echo "arch=universal macos_deployment_target=11.0" ;;
	esac
}

build() { # platform variant flavour
	local name with from store image in options done=0 flavour=$3
	name=$(library "$1" "$2" "$3")
	with=$(compiler "$1")
	from="$inputs $with"
	if [ "${NATIVE_FORCE:-0}" != 1 ] && [ -s "$bin/$name" ] && [ "$(cat "$bin/$name.from" 2>/dev/null)" = "$from" ]; then
		say "$1 $2 $3 is up to date"
		return
	fi
	say "building $1 $2 $3 with ${with}"
	# Object files of two compilers must not meet, nor those of two versions of one.
	store=$cache/$(printf '%s' "$with $commit" | git hash-object --stdin | cut -c1-12)
	mkdir -p "$store"
	fetch_bindings "$store/godot-cpp"
	in=$store
	[ "$with" != container ] || in=/cache
	read -r -a options <<< "$(options "$1" "$2" "$3" | tr '\n' ' ')"
	# This library never leaves this machine, and few systems come with the C++ library to link in.
	if [ "$1" = linux ] && [ "$with" != container ]; then options+=(use_static_cpp=no); fi
	# --max-drift=-1: look into every file. Worktrees share this, and their files have the same names.
	set -- "$1" "$2" "$3" scons -Q --max-drift=-1 "${options[@]}" godot_cpp="$in/godot-cpp" build="$in/build" out="$in/out"
	if [ "$with" = container ]; then
		command -v podman > /dev/null || die "no compiler for $1 here, and no podman to build in a container"
		image=localhost/neon-native:$(git hash-object "$root/native/Containerfile" | cut -c1-12)
		podman image exists "$image" || { say "making the container with the compilers, once"; podman build -q -t "$image" -f "$root/native/Containerfile" "$root/native"; }
		podman run --rm --network=none --security-opt label=disable -v "$root/native:/src:ro" -v "$store:/cache" -e SCONS_CACHE=/cache/scons -w /src \
			"$image" "${@:4}" || done=$?
	else
		(cd "$root/native" && SCONS_CACHE=$store/scons "${@:4}") || done=$?
	fi
	if [ $done != 0 ] || [ ! -s "$store/out/$name" ]; then
		# Better none than one that does not belong to these scripts.
		rm -f "$bin/$name" "$bin/$name.from"
		write_list "$flavour"
		die "$1 $2 $3 could not be built"
	fi
	check_flavour "$store/out/$name" "$flavour"
	# Moved and not written over: a game that runs meanwhile keeps the old one.
	cp "$store/out/$name" "$bin/.new"
	mv "$bin/.new" "$bin/$name"
	echo "$from" > "$bin/$name.from"
}

platforms=${1:-linux}
variants=${2:-both}
flavours=${3:-dev}
[ $# -le 3 ] || usage
case $platforms in
	all) platforms="linux windows" ;;
	linux | windows | macos) ;;
	list)
		case ${2:-dev} in dev | normal) write_list "${2:-dev}" ;; *) usage ;; esac
		exit ;;
	clean) rm -rf "$bin"; write_list dev; rmdir "$bin"; say "gone: the game runs on its scripts"; exit ;;
	*) usage ;;
esac
case $variants in both) variants="debug release" ;; debug | release) ;; *) usage ;; esac
case $flavours in both) flavours="normal dev" ;; dev | normal) ;; *) usage ;; esac

# Everything that goes into a library.
inputs=$({ (cd "$root/native" && find . -type f ! -name '*.pyc' | LC_ALL=C sort | while IFS= read -r f; do echo "$f $(git hash-object "$f")"; done)
	cat "$root/tools/native_build.sh"; } | git hash-object --stdin)
mkdir -p "$bin" "$cache"
# One build at a time: they share the cache.
if command -v flock > /dev/null; then
	exec 8> "$cache/lock"
	flock -n 8 || { say "another build is running, waiting"; flock 8; }
fi
for platform in $platforms; do
	for variant in $variants; do
		for flavour in $flavours; do
			build "$platform" "$variant" "$flavour"
		done
	done
done
write_list "$flavour"
