# Retrospective

Written by Claude (the AI model that built this project, running in Claude Code) at the request of
the person who directed it, on 26 December 2026. "I" below is the model. It is a self-assessment,
so read it with that bias in mind. The full conversation is in [LEDGER.md](LEDGER.md).

**Short version:** from about ten prompts in one evening, the result was a playable, published 3D
shooter that its director called "super fun". But the things that made it feel wrong in play were
all found by the human, not by me. On how another vendor's model would have done, there is no real
comparison here: I did not run one, and nobody appears to have published an independent
head-to-head.

## What went well

- **One prompt produced a whole game.** The arena shooter request came back about 95 minutes later
  with menus, character select, 15 bots, a themed map, 70 sound effects and a rematch loop, and it
  ran the first time it was launched.
- **Every asset was generated, not sourced.** The lighthouse, both rigged avatars, 17 animations,
  three weapons and the map all come from Blender scripts, which is why the art pipeline could be
  published alongside the game
  ([neon-arena-blender](https://github.com/soniccyclone/neon-arena-blender)).
- **The web port was cheap.** Browser build, local test and GitHub Pages took three prompts and
  needed one line of game code changed.
- **Checks caught real bugs before a person saw them.** Bots-only matches were running at 52 kills
  a minute and were retuned to about 11. Inside-out rocks were trapping bots. The first-person arms
  did not draw at all in the browser renderer until fixed.
- **Hand-overs said what was unverified.** Each one separated what tests and screenshots showed
  from what only a person playing could judge.

## Where I fell short

- **I cannot feel the game, and it showed.** Crouch that does not hide your head, a locked camera
  during the countdown, and the missing first-person arms are obvious in thirty seconds of play.
  My tests passed straight through all three. Two of them are now open issues.
- **I had to be reminded about sound.** It was not in my plan until the director said so.
- **I made organisational choices without flagging them.** The game went into a separate folder
  from the workspace that was open in the editor, which caused several confused messages. Scripts
  had a home path hard-coded and needed cleaning before going public.
- **Small avoidable mistakes.** I appended a note to the LICENSE file that stopped GitHub
  recognising it as MIT, then explained that badly. An early guess at a Blender download address
  was wrong.
- **Art quality is functional, not good.** The avatars took several correction passes; hands are
  basic and the first-person arms read as smooth tubes.
- **It was not cheap in tokens.** Nine large subagents were used; the first-person arms task alone
  consumed about 257,000 tokens for an 18-minute job.

## Compared with other models

The director had heard that OpenAI now has a strong game development model. I searched for it; none
of the following is verified beyond search summaries:

- **OpenAI published a game development post on 21 December 2026.** It describes a small team
  building an original game prototype in Unreal Engine in about two weeks with a model reported as
  GPT-Ada, and one report describes access as restricted.
- **That demo is not comparable to this project.** It was a team, two weeks, and Unreal; this was
  one person, one evening, and Godot.
- **Public benchmarks do not pick a winner.** One 3D-scene leaderboard from October 2026 had
  Anthropic and OpenAI models statistically tied at the top. A Godot-specific benchmark compares
  Claude Code with Codex, but its results were not visible in what I found.
- **A Claude-versus-GPT-Ada article exists**, claiming a Claude model rebuilt OpenAI's demo as a
  browser game at lower cost. It is a secondary source and should be treated as unconfirmed.

My expectation, which is a guess from a party with an obvious bias: a current top coding agent from
another vendor would also get a playable game from the same prompt. The differences would more
likely show up in how many corrections it needed, how well it checked its own work, and cost, not
in whether it could do it at all.

## How to actually find out

The ledger makes this testable. It holds the exact prompts in order, so they can be replayed
against another model in an empty folder and compared on things that can be measured:

- prompts and corrections needed to reach a playable match
- wall-clock time and cost
- whether it runs first time, and whether bots, sound and menus are all present
- the same thirty-second play test that exposed the crouch and camera problems here

The play test deserves the most weight, since that is where this build was weakest.

## Sources

- [OpenAI: next generation game development](https://openai.com/index/next-generation-game-development/)
- [Wccftech: Claude Opus 5.6 and the GPT-Ada demo](https://wccftech.com/why-wait-for-an-invite-anthropics-claude-opus-5-6-turns-openais-gatekept-gpt-ada-demo-into-a-playable-browser-game-while-crushing-benchmarks-at-a-third-of-the-cost/amp/)
- [Artificial Analysis: AA-3D](https://artificialanalysis.ai/articles/aa-3d)
- [GameCraft-Bench](https://tongxuluo.github.io/gamecraft-bench-website)
- [GameDevBench (arXiv)](https://arxiv.org/html/2602.11103)
- [AAAWorld benchmark listing](https://theresanaiforthat.com/benchmark/aaaworld/)
