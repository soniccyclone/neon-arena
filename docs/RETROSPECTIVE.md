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

The director had heard that OpenAI now has a strong game development model. I searched for it and
then opened the sources below and read them. One blocked automated access and was read from a copy
the director saved in a browser.

- **OpenAI published a game development post on 21 December 2026.** It describes small teams at
  OpenAI building two games in two weeks in Unreal Engine 5.9 with a model called GPT-Ada: one set
  in the world of an animated film, one original. Both are offered as Mac and Windows downloads.
  Access to the model is limited to selected companies and research organisations, with no price
  given. The post contains no benchmarks and no comparison with other models.
- **That demo is not comparable to this project.** It was teams, two weeks, and Unreal; this was
  one person, one evening, and Godot.
- **On 3D scenes, OpenAI currently leads.** Artificial Analysis's AA-3D measures interactive 3D
  scenes built as three.js web pages from a written brief, not games. At its launch on 12 October
  2026, Claude Sonnet 5.5 was first at 1194 Elo, statistically tied with three other Anthropic and
  OpenAI models. The live board, read on 27 December 2026, has GPT-6.3 Astra alone in first at
  1360, then GPT-6.2 Sol at 1281, Claude Sonnet 5.6 at 1259 and Claude Opus 5.6 at 1246. Claude
  Fable 5.2 is sixth at 1208. GPT-Ada is not listed.
- **On whole Godot games, Claude Code leads, with older models.** GameCraft-Bench scores agents on
  turning written specifications into complete, playable Godot 4 projects: 140 tasks, described as
  2D. Claude Code with Opus 5 scores 68.44%, Claude Code with Fable 5 65.72%, and Codex with
  GPT-5.6-sol 60.50%. It shows no confidence intervals, its abstract still gives 41.46% as the top
  score, and its newest model dates from July 2026.
- **On edits to Godot projects, an older benchmark had Claude behind.** GameDevBench (June 2026)
  has 333 tasks that change an existing project. Its best result was Gemini 3 Pro at 53.8%, with
  Codex and GPT-5.4 at 52.0% and Claude Code and Sonnet 4.5 at 34.8%. All its models are several
  generations old, and I read only the first third of the paper.
- **On 3D browser games from a single prompt, the top two are close.** AAAWorld has human
  annotators play Three.js games that agents build from one prompt. As listed on There's An AI
  For That, Claude Fable 5.2 scores 48.1% and GPT 6.2 Astra 45.0% on its 15-task Challenge tier
  (results dated 28 November 2026). The listing marks every result as unverified, shows no
  confidence intervals, and ranks models scored on different tiers together. I read the listing,
  not the paper.
- **One article compares Claude with GPT-Ada directly, and it is weak evidence.** Wccftech
  (22 December 2026) reports that an unnamed developer gave Claude Opus 5.6 a finished GPT-Ada
  clip of a rally car and got a playable Three.js version within hours. The article says the
  conditions were unequal and that GPT-Ada's build was the more impressive, and it does not link
  to the game. I could not find that clip in OpenAI's post. The article's "a third of the cost" is
  not about the game: it is Artificial Analysis's cost per task on its Intelligence Index, $11.56
  for Opus 5.6 against $32.63 for Claude Fable 5.2.
- **None of these settles the question for this project.** No benchmark here includes GPT-Ada.
  Claude Fable 5.2, the model that built this game, appears on two: sixth on AA-3D and first on
  AAAWorld. The benchmarks disagree with each other, and none of them tests Godot with a current
  model.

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
- [Artificial Analysis: AA-3D live leaderboard](https://artificialanalysis.ai/evaluations/aa-3d)
- [GameCraft-Bench](https://tongxuluo.github.io/gamecraft-bench-website)
- [GameDevBench (arXiv)](https://arxiv.org/html/2602.11103)
- [AAAWorld benchmark listing](https://theresanaiforthat.com/benchmark/aaaworld/) (blocks automated
  access; read from a copy saved in a browser on 27 December 2026)
