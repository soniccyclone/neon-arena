#!/usr/bin/env bash
# The steps of a release that .github/workflows/release.yml and tools/release_local.sh have in common, so that they cannot drift apart.
# Nobody needs to call this by hand. It works on the checkout it lies in, changes it (project.godot, game/native/bin) and leaves the zips in dist/.
#
#   release_steps.sh fetch_godot FOLDER          the official Godot editor as FOLDER/godot
#   release_steps.sh fetch_templates FOLDER      its export templates as FOLDER/<version>.stable
#   release_steps.sh libraries ENTRY...          are the C++ libraries there in both flavours (linux.debug, windows.release, ...)? Leaves the normal ones listed
#   release_steps.sh import                      a fresh checkout's first import
#   release_steps.sh tests                       the test suite, and that of the measuring with the dev build
#   release_steps.sh tag RUN [UNFINISHED]        prints the next tag: today and a number that is at least RUN and above every tag on GitHub.
#                                                UNFINISHED: releases that are being made and have no tag yet
#   release_steps.sh build TAG PLATFORM...       dist/neon-arena-TAG[-dev]-PLATFORM.zip for linux, windows, macos, each with a look whether all is in it
#   release_steps.sh check TAG PLATFORM...       opens those zips again: the right files in them, and the Linux ones start; the dev one measures (local release only)
#   release_steps.sh notes PLATFORM...           prints the text of the release
#
# `godot` is taken from the PATH. RELEASE_COMMIT: the commit's short name, where the checkout has no git history of its own.
# GODOT_VERSION and GODOT_BASE (for the fetching) are set in the workflow, and only there.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
die() { echo "release: $*" >&2; exit 1; }
commit() { if [ -n "${RELEASE_COMMIT:-}" ]; then echo "$RELEASE_COMMIT"; else git rev-parse --short=7 HEAD; fi; }

fetch() { # file folder
	mkdir -p "$2"
	curl -fsSL -o "$2/$1" "$GODOT_BASE/$GODOT_VERSION-stable/$1"
	unzip -q -o "$2/$1" -d "$2"
	rm "$2/$1"
}

fetch_godot() { # folder
	fetch "Godot_v$GODOT_VERSION-stable_linux.x86_64.zip" "$1"
	mv "$1/Godot_v$GODOT_VERSION-stable_linux.x86_64" "$1/godot"
}

fetch_templates() { # folder
	fetch "Godot_v$GODOT_VERSION-stable_export_templates.tpz" "$1"
	mv "$1/templates" "$1/$GODOT_VERSION.stable"
}

# Each list names the libraries of one flavour, after a look whether there is instrumentation in them (dev) or none (normal). The last one stays.
libraries() { # entry...
	local flavour entry
	for flavour in dev normal; do
		tools/native_build.sh list $flavour
		for entry in "$@"; do grep "^$entry" game/native/bin/neon_native.gdextension || die "no $flavour library for $entry"; done
	done
}

import() {
	# The first import of a fresh checkout can stop early; the second finishes it.
	godot --headless --path . --import || true
	godot --headless --path . --import
}

run_tests() { # log, arguments of the suite
	godot --headless --path . -s tests/run_tests.gd "${@:2}" | tee "$1"
	grep -aE "^[0-9]+ passed, 0 failed" "$1"
}

# All of them with the game as it is played, and those of the measuring with the dev build.
tests() {
	local only
	run_tests tests.log
	tools/native_build.sh list dev
	for only in test_perf test_native test_tick_cost; do run_tests tests_dev.log -- --only=$only; done
}

tag() { # run [unfinished]
	local known highest next
	known=$(git ls-remote --tags origin)
	highest=$(sed -nE 's|.*refs/tags/v[0-9]{4}\.[0-9]{2}\.[0-9]{2}-([0-9]+)$|\1|p' <<< "$known" | sort -n | tail -n 1)
	next=$((${highest:-0} + 1 + ${2:-0}))
	[ "$next" -ge "$1" ] || next=$1
	echo "v$(date -u +%Y.%m.%d)-$next"
}

pack() { # folder zip
	# Python's zip and not the program of that name: the container of the C++ part has the one and not the other.
	(cd "$1" && python3 -I -m zipfile -c "$2" ./*)
}

build_one() { # tag flavour platform...
	local tag=$1 flavour=$2 version=$1 name=neon-arena-$1 part=template_release other=template_release.dev out=build/$2 platform library
	shift 2
	# The version is in the main menu and in performance reports. That of the dev build ends in .dev.
	if [ "$flavour" = dev ]; then version=$tag.dev; name=neon-arena-$tag-dev; part=template_release.dev; other=template_release; fi
	tools/native_build.sh list "$flavour"
	sed -i "s|^config/version=.*|config/version=\"$version ($(commit))\"|" project.godot
	grep "^config/version=\"$version (" project.godot
	# The C++ part is with each of them, of this flavour only, runs in the one that can run here, and is signed where it has to be.
	for platform in "$@"; do
		mkdir -p "$out/$platform"
		case $platform in
			linux)
				godot --headless --path . --export-release Linux "$out/linux/neon-arena.x86_64"
				library=$out/linux/libneon_native.linux
				test -s "$out/linux/neon-arena.x86_64" && test -s "$library.$part.x86_64.so" && test ! -e "$library.$other.x86_64.so" || die "the Linux build is not complete"
				chmod +x "$out/linux/neon-arena.x86_64"
				timeout 60 "$out/linux/neon-arena.x86_64" --headless -- --autotest --frames=60 | tee linux.log
				grep "C++ part: linux release, $flavour, works" linux.log ;;
			windows)
				godot --headless --path . --export-release Windows "$out/windows/neon-arena.exe"
				library=$out/windows/libneon_native.windows
				test -s "$out/windows/neon-arena.exe" && test -s "$library.$part.x86_64.dll" && test ! -e "$library.$other.x86_64.dll" || die "the Windows build is not complete" ;;
			macos)
				godot --headless --path . --export-release macOS "$out/macos/neon-arena-macos.zip" 2>&1 | tee macos.log
				python3 -I -m zipfile -l "$out/macos/neon-arena-macos.zip" > macos.list
				grep "Frameworks/libneon_native.macos.$part.universal" macos.list || die "the macOS build is not complete"
				if grep "CodeSign failed" macos.log; then die "the macOS build is not signed"; fi ;;
			*) die "no such platform: $platform" ;;
		esac
		if [ "$platform" = macos ]; then
			cp "$out/macos/neon-arena-macos.zip" "dist/$name-macos.zip"
		else
			cp LICENSE "$out/$platform/"
			pack "$out/$platform" "$PWD/dist/$name-$platform.zip"
		fi
	done
}

build() { # tag platform...
	local flavour
	mkdir -p dist
	for flavour in normal dev; do
		echo "::group::$flavour"
		build_one "$1" $flavour "${@:2}"
		echo "::endgroup::"
	done
	ls -la dist
	test "$(find dist -type f | wc -l)" = $((2 * ($# - 1)))
}

check() { # tag platform...
	local flavour platform name part zip there wanted
	there=$(mktemp -d)
	for flavour in normal dev; do
		name=neon-arena-$1; part=template_release
		if [ $flavour = dev ]; then name=$name-dev; part=$part.dev; fi
		for platform in "${@:2}"; do
			case $platform in
				linux) wanted="LICENSE libneon_native.linux.$part.x86_64.so neon-arena.x86_64 " ;;
				windows) wanted="LICENSE libneon_native.windows.$part.x86_64.dll neon-arena.exe " ;;
				*) continue ;;
			esac
			zip=$name-$platform.zip
			# unzip would set the right to run it from the zip, Python does not: so ask for it.
			python3 -I - "dist/$zip" "$there/$zip" "$wanted" <<-'PYTHON'
			import sys, zipfile
			pack = zipfile.ZipFile(sys.argv[1])
			names = sorted(pack.namelist())
			for entry in sorted(pack.infolist(), key=lambda e: e.filename):
			    print(f"{entry.file_size:>12}  {entry.filename}")
			assert names == sys.argv[3].split(), f"other files than expected: {names}"
			for name in names:
			    if name.endswith(".x86_64"):
			        assert pack.getinfo(name).external_attr >> 16 & 0o111, f"{name} cannot be run"
			pack.extractall(sys.argv[2])
			PYTHON
			echo "check: $zip holds the game, its library and the LICENSE"
			[ "$platform" = linux ] || continue
			chmod +x "$there/$zip/neon-arena.x86_64"
			timeout 60 "$there/$zip/neon-arena.x86_64" --headless -- --autotest --frames=60 > "$there/log" 2>&1 || { cat "$there/log"; die "$zip does not run"; }
			grep "C++ part: linux release, $flavour, works" "$there/log" || { cat "$there/log"; die "$zip does not say what it should"; }
			[ $flavour = dev ] || continue
			XDG_DATA_HOME=$there/data timeout 180 "$there/$zip/neon-arena.x86_64" --headless -- --perf-run=5 --max-seconds=120 > "$there/log" 2>&1 \
				|| { cat "$there/log"; die "$zip does not measure"; }
			find "$there/data" -name 'perf_*.txt' -size +0 | grep -q . || { cat "$there/log"; die "$zip wrote no report"; }
			echo "check: $zip measured a short match and wrote its report"
		done
	done
	rm -rf "$there"
}

notes() { # platform...
	local systems="Windows, Linux and macOS" mac=1
	case " $* " in *" macos "*) ;; *) systems="Windows and Linux"; mac=0 ;; esac
	echo "Downloads for $systems, built from $(commit)."
	echo
	[ $mac = 1 ] || printf '%s\n\n' "Built locally in a container; there is no macOS download in this release."
	cat <<-'NOTES'
	- **Windows:** unzip and run `neon-arena.exe`. Windows may warn about an unknown publisher: choose "More info", then "Run anyway".
	- **Linux:** unzip and run `neon-arena.x86_64`.
	NOTES
	[ $mac = 0 ] || cat <<-'NOTES'
	- **macOS:** unzip and open the app. It is not signed with an Apple developer account, so the first time right-click it and choose Open, or run `xattr -cr "Neon Arena.app"` in a terminal.
	NOTES
	cat <<-'NOTES'

	The files with `-dev-` in their name are the same game with timing built in, for finding out where it is slow on a machine: take them only if you were asked for a performance report. Both kinds can play together.
	NOTES
}

case ${1:-} in
	fetch_godot | fetch_templates | libraries | import | tests | tag | build | check | notes) "$@" ;;
	*) sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
