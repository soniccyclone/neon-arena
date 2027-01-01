# Building tickets in parallel

Each ticket gets its own branch and its own folder (a git worktree), an agent builds it there, and the owner plays it with
one command. Nothing reaches `master` or the ledger before the owner has approved it.

The owner only ever needs these:

```
tools/play.sh                 # which tickets are waiting
tools/play.sh 19              # play ticket 19, straight in the situation to judge
```

and then says "approve 19", "drop 19", or what should be different. Everything below is done by the main session (`tools/ticket.sh help` lists
the commands). Run the tools from the main folder. They never change its files or its branch.

## From start to merge

| step | command | what happens |
|---|---|---|
| start | `tools/ticket.sh start 19` (`--blender` when models, animations or the map change) | branch `ticket/19-<title>` from `origin/master`, worktree `../neon-arena-wt/19`, first import. With `--blender` the same branch in the Blender repo, worktree `../blender-mcp-wt/19`. `ticket.sh blender 19` adds that later |
| numbers | `tools/ticket.sh reserve 19 pickup 2` | the next free `pickup_NN` names, which no other ticket will get |
| build | brief an agent with the text below | it works and commits on the ticket's branch |
| hand over | `tools/ticket.sh pr 19` | pushes the branch, opens the pull request with the text of `.ticket/handover.md`, a second linked one in the Blender repo if there are commits. Run again, it updates them |
| look | `tools/ticket.sh status` | every ticket: building, waiting for review, changes requested; links and folders |
| change | `tools/ticket.sh changes 19 "slower reload"` | noted in the pull request and in `.ticket/changes.md`; the agent goes on, then `pr` again |
| approve | `tools/ticket.sh merge 19` | see Merging |
| reject | `tools/ticket.sh drop 19`, then with `--yes` | first shows what goes; then closes the pull requests and removes worktrees and branches. The issue stays open |
| tidy | `tools/ticket.sh clean` | removes the leftovers of tickets that were merged or closed on GitHub. Work that was never merged only with `--yes` |

After a merge the main session does what the tool does not:

1. `git pull --ff-only` in both main folders, then `tools/native_build.sh` and `godot --headless --path . --import` in the game folder:
   without the import the game does not start there when the ticket added scripts, because Godot's list of classes is still the old one,
   and without the build it runs without its C++ part, or with an old one.
2. Update the ledger in the main folder, commit it and push. The ledger is only ever changed on `master`; `pr` and `merge` refuse a branch that touches it.
3. Only when the owner wants a release: see Releases.

## Text for an agent's brief

Fill in the folders that `start` printed.

```
You build ticket #N. Work only in these folders:
  game:    <game worktree>       (a git worktree on the branch ticket/N-...)
  Blender: <Blender worktree>    (only if the ticket has one)
Read docs/BRIEF.md, docs/ARCHITECTURE.md and `gh issue view N` first. Never touch the main folders or other tickets' folders.

- Run everything heavy (tests, playthrough, import, export, Blender) through the load cap, from the folder it belongs to:
    cd <game worktree>    && tools/heavy.sh godot --headless --path . --import
    cd <game worktree>    && tools/heavy.sh godot --headless --path . -s tests/run_tests.gd
    cd <game worktree>    && tools/heavy.sh godot --headless --path . --fixed-fps 64 res://tests/e2e/e2e.tscn -- --scripted
    cd <game worktree>    && tools/heavy.sh python3 tools/net_test.py       (after changes to characters, sessions or game/net)
    cd <Blender worktree> && <game worktree>/tools/heavy.sh blender -b --python-exit-code 1 --python scenes/arena.py -- --no-render
  It waits for a free slot, sets NEON_ARENA_DIR to your game worktree so that Blender exports land there, and gives the tests a user folder
  of their own. If you ever run a Blender script without it: export NEON_ARENA_DIR=<game worktree> first.
- Never open a game window. heavy.sh hides the desktop from what it runs.
- The C++ part (native/) is built by tools/native_build.sh, and `start` has done that. Run it again after every change in native/; the
  libraries are never committed.
- Generated files (assets/**/*.glb, *_navmesh.tres, *.blend, exports/) only ever change by running their script. Commit script and result
  together. A new generator script gets a line in tools/generators.txt.
- Things that must be unique, such as pickup markers: tools/ticket.sh reserve N pickup [count]. Do not pick numbers yourself.
- Tests check that named things are there, never how many there are in total.
- Ship a sandbox recipe that drops the owner into the situation to judge. Its id goes into <game worktree>/.ticket/recipe (one line).
- Commit on your branch, in both folders, in sensible steps. Never commit to master or main, never push, never merge or rebase, never deploy,
  never touch docs/LEDGER.md, docs/ledger/ or docs/ledger_sessions.json. The only command that leaves this machine, and only when your brief says so:
  tools/ticket.sh pr N.
- Other games' source code is for learning how something is done, never for copying. This repo is MIT; most published engine source is
  GPL or under a publisher's own licence. Read it for the technique, describe the technique in your own words, and write our code from that
  description. Never copy or translate their code, never paste excerpts into the repo, and never read leaked or reverse-engineered code.
  Name what you read in your report. If your code ends up following one particular function of theirs closely, say so.
- When done, write <game worktree>/.ticket/handover.md (the headings are there): what was built, test results with numbers, what was not
  verified, what to judge when playing.
```

Start agents as subagents of the main session in the usual workspace, not as separate Claude Code sessions inside a worktree: only then do their
conversations and token use end up in the ledger by themselves.

## `.ticket/`

`.ticket/` in the game worktree holds `handover.md`, `recipe` and `changes.md`. `pr` and `play` read them. It is ignored by git on purpose:
every ticket would otherwise bring the same file names, so every second merge would conflict, and the text would stay behind on `master`. The hand-over is
kept in the pull request. What the tools themselves remember is in `.git/tickets/<issue>/` of the main folder, with logs in `log/`; finished tickets move to
`.git/tickets-done/`.

## Merging

`tools/ticket.sh merge 19` merges the current `origin/master` (and `origin/main` of the Blender repo) into the ticket's branch, sorts out generated files,
imports, runs the tests, the playthrough and the LAN test (`tools/net_test.py`, three processes on 127.0.0.1) in the worktree, squash-merges the pull requests (Blender first), closes the issue and removes worktrees and
branches. `master` gets one commit per ticket.

It merges instead of rebasing: a rebased branch could only be pushed by force, and conflicts, and with them the Blender runs, would come once per commit
instead of once.

It stops, with everything left in place, when something needs a decision:

- **Text in conflict** (`weapon_def.gd`, `project.godot`, `arena.tscn`, README tables, the scripts themselves): it lists the files. Resolve them, usually by
  keeping both sides, `git add` them in the worktree, then `ticket.sh merge 19 --continue`. `--abort` goes back to before the merge.
- **A generator fails**, or `arena.py` reports an error such as a pad inside a crate: fix the script, `git add`, `--continue`.
- **Tests fail**: fix and commit in the worktree, `--continue`. `test_kill_speed_follows_difficulty` fails now and then by chance and is run once more.
- **GitHub refuses**: `--continue` tries again; tests that passed with exactly the same files are not repeated.

**Generated files are never taken from one side.** `tools/generators.txt` says which script reads and writes what. When the ticket and `master` have both changed
something a generator reads or writes, its script is merged as text and run again, in the order of the table, and so is every later one that
reads its result; then import, and the navmesh where the map or the hull changed. This also happens when git sees no conflict. A generated file that nothing has written
again stops the merge. Of the pictures in `renders/` the ticket's version stays; they are only for the README.

## What must not run in parallel

- Changes to a core system: movement, stamina, pickups, the weapon handler, the animation tree, hull size, bot navigation. One at a time, with nothing else that
  builds on that system in flight.
- Big rearrangements: renaming, moving files, reformatting a shared file.
- Two tickets that rebuild the same part of the map. Different spots of the map are fine.

Good neighbours: separate weapons, a new map, sounds, menus. Expect conflicts in the shared lists; they are quick to resolve. Merge one ticket at a time.

## Load

- `tools/heavy.sh` also hides gamepads from what it runs, so that playing meanwhile does not steer the tests.
- `tools/heavy.sh` lets 3 heavy jobs run at once on this machine, over all worktrees (`HEAVY_SLOTS` changes that; use the same value everywhere). `ticket.sh` uses it too.

## Releases

Two ways, both only when the owner asks for a release, and both only by the main session. An agent never starts the workflow and never uses `--publish`
without `--dry-run`.

| | command | makes | for |
|---|---|---|---|
| on GitHub | `gh workflow run release.yml` | Linux, Windows and macOS | full releases, and as proof that the game builds from a clean checkout on a neutral machine |
| here | `tools/release_local.sh`, with `--publish` to upload | Linux and Windows | a quick build, for example for measuring on another computer |

Both make a normal and a dev build with the same names, and go through the same steps, `tools/release_steps.sh`. **Change a step there**, not in the workflow.

`tools/release_local.sh` takes the commit that is on GitHub (`origin/master`, or `--commit=NAME`), never the working folder. It compiles, imports, tests (`--no-tests` leaves
that out) and exports in the container of the C++ part (`native/Containerfile`), which sees the checkout as `/src`, has no network and a home of its own. Then it opens the zips again, starts the Linux
games, lets the dev one measure a short match, and searches every file for this machine's home path, user name and host name (`tools/release_scan.py`); a hit stops it. Without
`--publish` the zips and the notes stay in `build/release-local/TAG/`, and it prints the command that would publish them.

- The next tag has the number after the highest one there is, whichever way that was made. The workflow does the same, so its numbers can be higher than those of its runs.
- What it fetches: Godot itself, once, from the address in the workflow, into `~/.cache/neon-arena-release`; the export templates too if this machine has none. The container is made
  once, with Ubuntu's packages, if `tools/native_build.sh` has not done so.
- Measured: 15 and a half minutes, 13 and a half of them the tests, which mostly wait; 70 seconds with `--no-tests`. The workflow took 20 for the same commit. So after a merge that has just
  run the tests, `--no-tests` is what makes it quick.
- It takes one slot of `tools/heavy.sh`, and two cannot run at once. If a step fails, what it said is in `~/.cache/neon-arena-release/failed.log`.
- The zips are not removed by themselves: delete `build/release-local/` now and then.

## Trying the tools

`TICKET_DRY_RUN=1` prints GitHub calls and pushes instead of doing them; worktrees are still made. For a full rehearsal point `origin` of two clones at
bare repositories on the same machine.
