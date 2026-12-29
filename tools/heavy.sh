#!/usr/bin/env bash
# Runs a heavy job (tests, playthrough, Blender, export, import) when one of a few slots is free, so that
# several agents do not overload the machine. The slots are shared by every worktree of this user.
#
#   tools/heavy.sh godot --headless --path . -s tests/run_tests.gd
#
# HEAVY_SLOTS    how many jobs may run at once (default 3)
# HEAVY_DISPLAY  set to 1 to let the job see the desktop. Otherwise it cannot open a window at all.
#
# In a ticket's worktree (tools/ticket.sh) it also gives the job its own Godot user folder, because the tests
# write settings and recipes there, and points NEON_ARENA_DIR at the worktree for the Blender scripts.
set -u
[ $# -gt 0 ] || { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

root=${HEAVY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
if [ -d "$root/.ticket" ]; then
	export NEON_ARENA_DIR=$root
	real=${HEAVY_REAL_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}}
	export HEAVY_REAL_DATA=$real XDG_DATA_HOME=$root/.ticket/data
	mkdir -p "$XDG_DATA_HOME/godot"
	[ -e "$XDG_DATA_HOME/godot/export_templates" ] || ln -sfn "$real/godot/export_templates" "$XDG_DATA_HOME/godot/export_templates"
fi
[ "${HEAVY_DISPLAY:-0}" = 1 ] || unset DISPLAY WAYLAND_DISPLAY
# Nor a gamepad: Godot reads it even without a window, and whoever plays meanwhile would steer the tests.
export SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT=0x0000/0x0000

# Already inside a slot: a second one could wait for ever.
[ -z "${HEAVY_HELD:-}" ] || exec "$@"

slots=${HEAVY_SLOTS:-3}
dir=${HEAVY_DIR:-${XDG_RUNTIME_DIR:-/tmp}/neon-arena-heavy-$(id -u)}
mkdir -p "$dir" || exit 1
waited=0
while :; do
	for ((i = 1; i <= slots; i++)); do
		exec 9>"$dir/slot.$i"
		if flock -n 9; then
			[ "$waited" = 0 ] || echo "heavy: slot $i free after ${waited}s" >&2
			HEAVY_HELD=$i "$@" 9>&-
			exit $?
		fi
	done
	[ "$waited" != 0 ] || echo "heavy: all $slots slots are busy, waiting" >&2
	sleep 2
	waited=$((waited + 2))
done
