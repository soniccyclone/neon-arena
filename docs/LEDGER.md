# Build ledger

Every conversation that produced this game, exported from the Claude Code session transcripts. It starts
with setting up the Blender MCP server and modelling the lighthouse and avatars (kept in a separate repo),
then covers building the game itself.

**278 prompts** in 3 sessions, 89 subagents, 65 tickets. Three ways in:

- **[By ticket](ledger/TICKETS.md):** every GitHub issue with the prompts that started, corrected and approved it, the subagents that built it and what they cost.
- **[By subagent](ledger/USAGE.md):** tokens, cost and time of every subagent, and totals per ticket, model and kind of work.
- **In order:** [the parts](#the-parts), below.

## How to read it

- **Prompts** are the human's messages, verbatim. A prompt keeps its number and its place, so a link to it keeps working.
- **Claude** entries are the assistant's replies, verbatim.
- Tool calls are reduced to one line each; their output is omitted.
- Briefs given to subagents and the reports they sent back are in collapsed sections.
- Email addresses, home paths, network addresses and internal ids have been scrubbed. Model reasoning is not included.
- Numbers are given out as prompts enter the ledger. When a session went on after a later one had begun, its numbers continue after that one's.

## Token usage

Counted from the session transcripts when each session was last written. "Cache write" and "cache
read" are input tokens stored in and served from the prompt cache; most input is cache reads,
because each step re-reads the conversation so far. The requests that summarise a long conversation
are not in the transcripts' usage records and are not counted.
Cost is the `ccusage` tool's estimate at API list prices, not an amount billed.

| Session | Model | Used by | Input | Cache write | Cache read | Output | Est. cost |
|---|---|---|---:|---:|---:|---:|---:|
| 1 | claude-opus-5-6 | subagents | 6,318 | 46,367,218 | 590,405,931 | 5,818,170 | $466.31 |
| 1 | claude-fable-5-2 | main | 3,590 | 3,370,179 | 284,281,455 | 1,151,452 | $156.87 |
| 1 | claude-sonnet-5-6 | subagents | 578 | 2,163,627 | 33,040,445 | 461,362 | $13.33 |
| 1 | claude-haiku-5-5 | subagents | 12 | 43,819 | 45,518 | 10,706 | $0.01 |
| 2 | claude-haiku-5-5 | subagents | 28 | 113,514 | 41,967 | 28,425 | $0.03 |
| 2 | claude-fable-5-2 | main | 54 | 127,572 | 1,477,255 | 19,899 | $3.13 |
| 3 | claude-fable-5-2 | main | 8 | 135,884 | 218,052 | 539 | $2.24 |
| **All** |  |  | **10,588** | **52,321,813** | **909,510,623** | **7,490,553** | **$641.91** |

## The parts

Days are in UTC. The tickets listed are the ones the prompts of a part name, or that were worked on in it.

### Session 1

Began on 2026-12-26, 270 prompts.

| Part | Prompts | Tickets | One of its first prompts |
|---|---|---|---|
| [2026-12-26](ledger/session-1-2026-12-26.md) | 1–8 | – | “Ok get the blender mcp server working for me so I can take AI generating/modifying 3d …” |
| [2026-12-27](ledger/session-1-2026-12-27.md) | 9–67 | [1](ledger/TICKETS.md#ticket-1), [2](ledger/TICKETS.md#ticket-2), [6](ledger/TICKETS.md#ticket-6), [7](ledger/TICKETS.md#ticket-7), [8](ledger/TICKETS.md#ticket-8), [10](ledger/TICKETS.md#ticket-10), [11](ledger/TICKETS.md#ticket-11), [12](ledger/TICKETS.md#ticket-12), [15](ledger/TICKETS.md#ticket-15) | “commit and push the blender-mcp changes Also good job!! this is super fun!!” |
| [2026-12-28](ledger/session-1-2026-12-28.md) | 68–122 | [3](ledger/TICKETS.md#ticket-3), [4](ledger/TICKETS.md#ticket-4), [5](ledger/TICKETS.md#ticket-5), [13](ledger/TICKETS.md#ticket-13), [14](ledger/TICKETS.md#ticket-14), [17](ledger/TICKETS.md#ticket-17), [18](ledger/TICKETS.md#ticket-18), [19](ledger/TICKETS.md#ticket-19), [20](ledger/TICKETS.md#ticket-20), [21](ledger/TICKETS.md#ticket-21), [22](ledger/TICKETS.md#ticket-22), [23](ledger/TICKETS.md#ticket-23) | “Let's close #13 as well and state we left 480p in to come back to later for performance …” |
| [2026-12-28, part 2](ledger/session-1-2026-12-28-2.md) | 123–127 | [20](ledger/TICKETS.md#ticket-20), [23](ledger/TICKETS.md#ticket-23) | “I want mac, windows, and linux downloads in the release files btw.” |
| [2026-12-29](ledger/session-1-2026-12-29.md) | 128–162 | [18](ledger/TICKETS.md#ticket-18), [19](ledger/TICKETS.md#ticket-19), [20](ledger/TICKETS.md#ticket-20), [22](ledger/TICKETS.md#ticket-22), [23](ledger/TICKETS.md#ticket-23), [27](ledger/TICKETS.md#ticket-27), [29](ledger/TICKETS.md#ticket-29), [33](ledger/TICKETS.md#ticket-33) | “Let's go with your recommendations and then yes commit to both, update ledgers, push, …” |
| [2026-12-29, part 2](ledger/session-1-2026-12-29-2.md) | 163–171 | [9](ledger/TICKETS.md#ticket-9), [21](ledger/TICKETS.md#ticket-21), [22](ledger/TICKETS.md#ticket-22), [24](ledger/TICKETS.md#ticket-24), [25](ledger/TICKETS.md#ticket-25), [29](ledger/TICKETS.md#ticket-29), [32](ledger/TICKETS.md#ticket-32), [35](ledger/TICKETS.md#ticket-35), [36](ledger/TICKETS.md#ticket-36), [44](ledger/TICKETS.md#ticket-44), [45](ledger/TICKETS.md#ticket-45) | “Nah breaker isn't OP. Put four on the map. In each team's home like the volt rifle is.” |
| [2026-12-30](ledger/session-1-2026-12-30.md) | 172–194 | [44](ledger/TICKETS.md#ticket-44), [45](ledger/TICKETS.md#ticket-45), [48](ledger/TICKETS.md#ticket-48), [49](ledger/TICKETS.md#ticket-49), [50](ledger/TICKETS.md#ticket-50), [53](ledger/TICKETS.md#ticket-53), [55](ledger/TICKETS.md#ticket-55), [58](ledger/TICKETS.md#ticket-58), [59](ledger/TICKETS.md#ticket-59), [60](ledger/TICKETS.md#ticket-60), [63](ledger/TICKETS.md#ticket-63), [64](ledger/TICKETS.md#ticket-64), [65](ledger/TICKETS.md#ticket-65) | “Um on the breaker pads and the pickup range, maybe you just made the range too big? I …” |
| [2026-12-30, part 2](ledger/session-1-2026-12-30-2.md) | 195–208 | [10](ledger/TICKETS.md#ticket-10), [63](ledger/TICKETS.md#ticket-63), [64](ledger/TICKETS.md#ticket-64), [70](ledger/TICKETS.md#ticket-70), [71](ledger/TICKETS.md#ticket-71), [76](ledger/TICKETS.md#ticket-76) | “Mannnn address this flakey test that continually wastes our time!” |
| [2026-12-30, part 3](ledger/session-1-2026-12-30-3.md) | 209 | [71](ledger/TICKETS.md#ticket-71) | “I missed a bunch of your convo turns since you started the current optimization …” |
| [2026-12-31](ledger/session-1-2026-12-31.md) | 210–214, 223–248 | [9](ledger/TICKETS.md#ticket-9), [10](ledger/TICKETS.md#ticket-10), [16](ledger/TICKETS.md#ticket-16), [26](ledger/TICKETS.md#ticket-26), [29](ledger/TICKETS.md#ticket-29), [68](ledger/TICKETS.md#ticket-68), [71](ledger/TICKETS.md#ticket-71), [73](ledger/TICKETS.md#ticket-73), [79](ledger/TICKETS.md#ticket-79), [80](ledger/TICKETS.md#ticket-80), [81](ledger/TICKETS.md#ticket-81), [82](ledger/TICKETS.md#ticket-82), [86](ledger/TICKETS.md#ticket-86), [96](ledger/TICKETS.md#ticket-96) | “I ran \> cd \~/code-stuff/godot/neon-arena-wt/71 && godot --path . -- …” |
| [2026-12-31, part 2](ledger/session-1-2026-12-31-2.md) | 249–273 | [79](ledger/TICKETS.md#ticket-79), [83](ledger/TICKETS.md#ticket-83), [96](ledger/TICKETS.md#ticket-96), [97](ledger/TICKETS.md#ticket-97), [99](ledger/TICKETS.md#ticket-99), [100](ledger/TICKETS.md#ticket-100), [103](ledger/TICKETS.md#ticket-103) | “I mean wait your "over-built" part may still be useful? So long as it doesn't tank …” |
| [2027-01-01](ledger/session-1-2027-01-01.md) | 274–278 | [83](ledger/TICKETS.md#ticket-83), [99](ledger/TICKETS.md#ticket-99), [100](ledger/TICKETS.md#ticket-100), [103](ledger/TICKETS.md#ticket-103), [105](ledger/TICKETS.md#ticket-105) | “Also where should I post the benchmarking results once they're ready?” |

### Session 2

Began on 2026-12-27, 6 prompts.

| Part | Prompts | Tickets | One of its first prompts |
|---|---|---|---|
| [2026-12-27](ledger/session-2-2026-12-27.md) | 215–220 | – | “In docs/RETROSPECTIVE.md in the neon-arena repo, the "Compared with other models" section …” |

### Session 3

Began on 2026-12-28, 2 prompts.

| Part | Prompts | Tickets | One of its first prompts |
|---|---|---|---|
| [2026-12-28](ledger/session-3-2026-12-28.md) | 221 | – | “edit the global claude settings to turn off "how is claude doing this session" questions.” |
| [2026-12-28, part 2](ledger/session-3-2026-12-28-2.md), [page 2](ledger/session-3-2026-12-28-2-more-1.md), [page 3](ledger/session-3-2026-12-28-2-more-2.md) | 222 | – | a file or skill that was loaded, not something the owner typed |
