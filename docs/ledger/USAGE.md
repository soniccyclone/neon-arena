# Usage by subagent

[Build ledger](../LEDGER.md) · [Tickets](TICKETS.md)

What delegating cost. Tokens are counted from each subagent's own transcript. Tokens per session, with the main conversation, are on the
[front page](../LEDGER.md#token-usage).

**Cost is an estimate at API list prices, not a bill.** It is worked out request by request from the
[price list](https://platform.claude.com/docs/en/about-claude/pricing) as read on 2026-12-30.
As a check, the same sum over all sessions, main conversations included, gives $641.91; the `ccusage` tool gives $641.91, a difference of 0.0 %.

## By model

| Model | Subagents | Input | Cache write | Cache read | Output | Est. cost | Tool calls | Time |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| opus-5-6 | 66 | 6,318 | 46,367,218 | 590,405,931 | 5,818,170 | $466.31 | 5,519 | 53 h 34 min |
| sonnet-5-6 | 14 | 578 | 2,163,627 | 33,040,445 | 461,362 | $13.33 | 419 | 3 h 31 min |
| haiku-5-5 | 9 | 40 | 157,333 | 87,485 | 39,131 | $0.04 | 19 | 3 min |
| **All** | **89** | **6,936** | **48,688,178** | **623,533,861** | **6,318,663** | **$479.67** | **5,957** | **57 h 08 min** |

## By kind of work

The kind is guessed from the subagent's type and words in its short description (`KINDS` in `tools/ledger_pages.py`).

| Kind of work | Subagents | Input | Cache write | Cache read | Output | Est. cost | Tool calls | Time |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Gameplay, controls and menus | 33 | 3,392 | 26,458,340 | 310,169,855 | 2,975,256 | $248.40 | 2,894 | 29 h 31 min |
| Performance | 9 | 1,390 | 7,961,748 | 137,336,680 | 1,068,828 | $88.66 | 1,051 | 12 h 18 min |
| Models, animation and maps | 15 | 764 | 3,702,834 | 57,340,494 | 743,225 | $41.68 | 738 | 4 h 07 min |
| Tools, tests and docs | 6 | 394 | 3,804,775 | 36,254,256 | 501,357 | $35.55 | 350 | 4 h 03 min |
| Multiplayer | 5 | 394 | 2,774,538 | 39,309,995 | 443,835 | $29.39 | 341 | 3 h 03 min |
| Bots | 5 | 262 | 1,683,062 | 22,732,089 | 276,796 | $17.66 | 191 | 2 h 39 min |
| Research and planning | 5 | 226 | 1,868,712 | 16,767,154 | 185,399 | $16.41 | 328 | 1 h 01 min |
| Sound | 2 | 74 | 276,836 | 3,535,853 | 84,836 | $1.89 | 45 | 23 min |
| Reading web pages | 9 | 40 | 157,333 | 87,485 | 39,131 | $0.04 | 19 | 3 min |
| **All** | **89** | **6,936** | **48,688,178** | **623,533,861** | **6,318,663** | **$479.67** | **5,957** | **57 h 08 min** |

## By ticket

A subagent belongs to the ticket named in its description, or else to the first one named in its brief.

| Ticket | Subagents | Input | Cache write | Cache read | Output | Est. cost | Tool calls | Time |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [71](TICKETS.md#ticket-71) Performance, round 2: research prior art first, then make 16 characters cheap | 10 | 1,252 | 7,743,666 | 117,365,132 | 933,630 | $80.87 | 1,083 | 10 h 53 min |
| [96](TICKETS.md#ticket-96) Observability: instrument the game so performance hot spots are measured, not guessed | 2 | 554 | 3,343,954 | 59,369,277 | 580,110 | $40.20 | 455 | 4 h 18 min |
| [19](TICKETS.md#ticket-19) Bolt-action rifle: an iron-sighted precision primary pickup | 1 | 352 | 4,207,130 | 33,391,264 | 272,733 | $33.17 | 315 | 2 h 13 min |
| no ticket | 21 | 604 | 2,610,383 | 40,296,430 | 760,473 | $29.63 | 480 | 3 h 06 min |
| [73](TICKETS.md#ticket-73) Running animation | 1 | 194 | 2,463,307 | 16,944,639 | 106,781 | $17.84 | 159 | 2 h 29 min |
| [64](TICKETS.md#ticket-64) Performance: cut the cost of a game tick (the laptop's limit is the processor) | 1 | 224 | 1,185,996 | 25,778,576 | 160,688 | $14.30 | 164 | 1 h 48 min |
| [16](TICKETS.md#ticket-16) Players should drop health on kills | 1 | 116 | 1,961,100 | 11,208,119 | 93,424 | $13.92 | 125 | 1 h 52 min |
| [9](TICKETS.md#ticket-9) Online multiplayer (peer-to-peer) | 2 | 148 | 1,699,341 | 14,515,845 | 123,423 | $13.87 | 151 | 1 h 42 min |
| [83](TICKETS.md#ticket-83) Shotgun | 1 | 266 | 1,041,938 | 25,382,081 | 140,349 | $13.09 | 223 | 2 h 11 min |
| [63](TICKETS.md#ticket-63) Make the chance-dependent bot tests robust | 1 | 104 | 2,032,530 | 7,825,403 | 39,462 | $12.52 | 98 | 1 h 23 min |
| [10](TICKETS.md#ticket-10) Performance: run on very low-end hardware, with a deliberate GameCube-era look | 4 | 206 | 849,917 | 14,353,423 | 201,676 | $11.15 | 224 | 45 min |
| [6](TICKETS.md#ticket-6) Dodge roll | 1 | 114 | 1,132,554 | 11,437,825 | 154,473 | $11.04 | 89 | 55 min |
| [45](TICKETS.md#ticket-45) LAN multiplayer, stage 1: host, join, see each other move | 1 | 96 | 1,305,861 | 10,982,497 | 115,695 | $11.04 | 75 | 48 min |
| [20](TICKETS.md#ticket-20) Sandbox map with debug tools and saved test recipes | 2 | 106 | 698,991 | 12,881,365 | 236,229 | $10.80 | 105 | 1 h 01 min |
| [105](TICKETS.md#ticket-105) Hitches: the freeze on a match's first tick, and on a weapon's first shot | 1 | 100 | 1,269,024 | 11,662,104 | 69,727 | $10.07 | 96 | 1 h 11 min |
| [4](TICKETS.md#ticket-4) Map pickups, with a sniper rifle as the first pickup weapon | 2 | 124 | 921,137 | 9,757,017 | 155,588 | $9.67 | 146 | 47 min |
| [5](TICKETS.md#ticket-5) Shockwave hammer: heavy melee pickup with area knockback | 2 | 148 | 914,134 | 10,350,129 | 143,138 | $9.50 | 144 | 51 min |
| [100](TICKETS.md#ticket-100) Shock Hammer: a real power weapon: faster swing, faster recovery, wider arc, and a lunge | 1 | 120 | 1,077,528 | 9,085,819 | 92,172 | $9.05 | 94 | 1 h 12 min |
| [79](TICKETS.md#ticket-79) Performance, round 3: map collision from convex blocks, and the body's shape | 1 | 114 | 927,868 | 9,580,888 | 103,946 | $8.63 | 106 | 43 min |
| [21](TICKETS.md#ticket-21) New map: rooftops of a 2000s metro city at night | 1 | 128 | 606,876 | 12,799,291 | 132,606 | $8.25 | 124 | 50 min |
| [59](TICKETS.md#ticket-59) LAN multiplayer, stage 3: bots fill the seats | 1 | 130 | 676,747 | 11,230,290 | 95,991 | $7.55 | 113 | 57 min |
| [55](TICKETS.md#ticket-55) Bot tactics: roles, vantage points and team spread | 1 | 80 | 714,851 | 9,602,223 | 98,797 | $7.47 | 62 | 1 h 06 min |
| [22](TICKETS.md#ticket-22) Lighthouse map: open the edges so players can fall into the sea | 1 | 86 | 649,796 | 10,080,610 | 66,775 | $6.60 | 71 | 50 min |
| [27](TICKETS.md#ticket-27) Controller support | 1 | 68 | 620,624 | 7,394,974 | 94,533 | $6.47 | 63 | 31 min |
| [50](TICKETS.md#ticket-50) Performance report: match stats and hardware the owner can send back | 1 | 70 | 546,226 | 6,910,752 | 101,763 | $6.15 | 57 | 35 min |
| [81](TICKETS.md#ticket-81) Ledger: readable in the browser, an index by ticket, and tokens per subagent | 1 | 68 | 646,945 | 5,020,394 | 88,875 | $6.02 | 59 | 34 min |
| [23](TICKETS.md#ticket-23) Agent harness: build tickets in parallel, review each from its own playable preview | 1 | 82 | 282,226 | 8,617,150 | 116,423 | $5.46 | 62 | 51 min |
| [26](TICKETS.md#ticket-26) Stop deleting power weapons once they are spent | 1 | 64 | 696,189 | 4,665,966 | 34,210 | $5.10 | 38 | 58 min |
| [18](TICKETS.md#ticket-18) Heavy pistol: a high-damage sidearm pickup | 1 | 86 | 335,492 | 10,890,601 | 58,111 | $5.02 | 77 | 1 h 00 min |
| [3](TICKETS.md#ticket-3) Iron sights (aim down sights) on all non-melee weapons | 1 | 58 | 520,906 | 4,548,644 | 73,887 | $4.99 | 51 | 26 min |
| [53](TICKETS.md#ticket-53) LAN multiplayer, stage 2: shooting, death, respawn and score between players | 1 | 58 | 299,317 | 7,005,265 | 98,232 | $4.86 | 56 | 29 min |
| [70](TICKETS.md#ticket-70) LAN multiplayer, stage 4: weapons on the map, drops and the hammer over the network | 1 | 56 | 329,347 | 6,636,259 | 86,784 | $4.71 | 58 | 25 min |
| [24](TICKETS.md#ticket-24) Implement proper third person mode | 1 | 68 | 325,963 | 7,304,812 | 70,913 | $4.51 | 76 | 37 min |
| [29](TICKETS.md#ticket-29) Let players rebind keys and pad buttons | 1 | 68 | 264,114 | 6,850,655 | 78,695 | $4.26 | 54 | 40 min |
| [99](TICKETS.md#ticket-99) SMG: less damage at long range, and spraying while aimed no longer stays tight | 1 | 62 | 434,067 | 4,565,798 | 35,378 | $3.79 | 36 | 39 min |
| [44](TICKETS.md#ticket-44) Rooftops: bots keep away from the roof edges, one death per fall | 1 | 58 | 389,436 | 3,951,216 | 33,230 | $3.40 | 36 | 34 min |
| [103](TICKETS.md#ticket-103) Releases built on this machine in a container, for quick Linux and Windows drops | 1 | 56 | 381,475 | 2,766,120 | 42,224 | $3.31 | 37 | 41 min |
| [8](TICKETS.md#ticket-8) Crouch slide out of a sprint | 1 | 44 | 266,575 | 4,208,324 | 55,549 | $3.29 | 48 | 13 min |
| [33](TICKETS.md#ticket-33) Iron sights: remove the cut-out effect from the SMG, pistol and heavy pistol | 1 | 66 | 288,124 | 5,075,174 | 36,819 | $3.19 | 68 | 17 min |
| [48](TICKETS.md#ticket-48) Hammer shockwave: the throw wins over the victim's movement | 1 | 40 | 184,300 | 2,458,674 | 32,510 | $2.06 | 26 | 17 min |
| [17](TICKETS.md#ticket-17) Katana swing does not show in third person | 1 | 34 | 161,076 | 1,819,002 | 28,654 | $1.74 | 28 | 12 min |
| [68](TICKETS.md#ticket-68) Falling off map should not fall out of world | 1 | 88 | 209,889 | 7,348,108 | 39,286 | $1.65 | 54 | 41 min |
| [7](TICKETS.md#ticket-7) Stamina for sprinting | 1 | 20 | 156,219 | 990,411 | 27,149 | $1.52 | 22 | 9 min |
| [49](TICKETS.md#ticket-49) A weapon you just dropped cannot be taken back at once | 1 | 38 | 115,100 | 1,929,360 | 21,990 | $1.40 | 26 | 16 min |
| [60](TICKETS.md#ticket-60) LAN server browser: hosts on the network show up in JOIN | 1 | 54 | 163,266 | 3,455,684 | 47,133 | $1.23 | 39 | 24 min |
| [82](TICKETS.md#ticket-82) An FPS counter in the top left corner, switched on from the settings page | 1 | 38 | 174,960 | 2,510,025 | 28,376 | $0.97 | 28 | 16 min |
| [65](TICKETS.md#ticket-65) HOST A MATCH: a row to turn bots off | 1 | 38 | 159,470 | 2,275,176 | 20,915 | $0.84 | 30 | 14 min |
| [32](TICKETS.md#ticket-32) Make shock hammer radius wider | 1 | 46 | 146,060 | 2,495,508 | 21,120 | $0.83 | 33 | 15 min |
| [25](TICKETS.md#ticket-25) Increase pickup range | 1 | 40 | 207,180 | 1,392,942 | 15,128 | $0.81 | 24 | 25 min |
| [76](TICKETS.md#ticket-76) Drop the browser build and GitHub Pages for now | 1 | 34 | 144,083 | 1,909,944 | 20,368 | $0.75 | 26 | 15 min |
| [35](TICKETS.md#ticket-35) Make breaker sound stronger | 1 | 42 | 106,421 | 1,727,231 | 19,258 | $0.63 | 25 | 15 min |
| [36](TICKETS.md#ticket-36) Put two breakers on lighthouse map near volt rifle spawners | 1 | 26 | 98,499 | 929,445 | 13,264 | $0.47 | 18 | 8 min |
| **All** | **89** | **6,936** | **48,688,178** | **623,533,861** | **6,318,663** | **$479.67** | **5,957** | **57 h 08 min** |

## Every subagent

In the order they were launched. The number links to the prompt they were launched under. Time is what the completion notices say, waiting for
tests included; "–" means there was no notice. A subagent that was sent another message after it had finished, and went on, is one row
with a note.

| Prompt | Subagent | Type | Model | Ticket | Input | Cache write | Cache read | Output | Est. cost | Tool calls | Time |
|---|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| [1](session-1-2026-12-26.md#prompt-1) | Fetch blender MCP READMEs | web-fetch | haiku-5-5 | – | 8 | 40,198 | 38,623 | 9,611 | $0.01 | 3 | 1 min |
| [1](session-1-2026-12-26.md#prompt-1) | Fetch official Blender MCP docs | web-fetch | haiku-5-5 | – | 4 | 3,621 | 6,895 | 1,095 | $0.00 | 2 | under 1 min |
| [7](session-1-2026-12-26.md#prompt-7) | Core FPS gameplay | general-purpose | opus-5-6 | – | 44 | 197,497 | 2,772,253 | 121,320 | $3.97 | 30 | 16 min |
| [7](session-1-2026-12-26.md#prompt-7) | Avatar animations and weapon models | general-purpose | opus-5-6 | – | 40 | 203,209 | 2,040,191 | 67,942 | $2.78 | 39 | 11 min |
| [7](session-1-2026-12-26.md#prompt-7) | Lighthouse arena map | general-purpose | sonnet-5-6 | – | 28 | 110,213 | 1,053,618 | 43,693 | $0.82 | 28 | 5 min |
| [8](session-1-2026-12-26.md#prompt-8) | Match flow and menus | general-purpose | sonnet-5-6 | – | 46 | 159,456 | 2,631,190 | 52,271 | $1.18 | 34 | 15 min |
| [8](session-1-2026-12-26.md#prompt-8) | Bot AI | general-purpose | opus-5-6 | – | 32 | 149,237 | 1,777,928 | 64,635 | $2.39 | 25 | 17 min |
| [8](session-1-2026-12-26.md#prompt-8) | Visual integration of models and arena | general-purpose | sonnet-5-6 | – | 42 | 175,440 | 2,494,723 | 52,029 | $1.21 | 44 | 7 min |
| [8](session-1-2026-12-26.md#prompt-8) | Sound effects and audio | general-purpose | sonnet-5-6 | – | 32 | 170,415 | 1,808,622 | 65,578 | $1.26 | 20 | 7 min |
| [8](session-1-2026-12-26.md#prompt-8) | Integration, pacing and playtest | general-purpose | opus-5-6 | – | 150 | 534,306 | 14,402,516 | 100,938 | $7.57 | 116 | 53 min |
| [23](session-1-2026-12-27.md#prompt-23) | First-person arms for viewmodel | general-purpose | opus-5-6 | – | 66 | 255,654 | 5,001,693 | 57,035 | $3.42 | 63 | 18 min |
| [39](session-1-2026-12-27.md#prompt-39) | Performance benchmark and baseline (stopped) | general-purpose | opus-5-6 | [10](TICKETS.md#ticket-10) | 58 | 178,719 | 3,628,613 | 38,844 | $2.40 | 53 | – |
| [42](session-1-2026-12-27.md#prompt-42) | Low-poly GameCube-era avatars | general-purpose | opus-5-6 | [10](TICKETS.md#ticket-10) | 50 | 224,390 | 3,709,333 | 45,130 | $2.77 | 60 | 17 min |
| [42](session-1-2026-12-27.md#prompt-42) | Map textures and baked vertex lighting | general-purpose | opus-5-6 | [10](TICKETS.md#ticket-10) | 34 | 187,102 | 2,147,292 | 57,903 | $2.52 | 47 | 14 min |
| [42](session-1-2026-12-27.md#prompt-42) | GameCube-era renderer and look | general-purpose | opus-5-6 | [10](TICKETS.md#ticket-10) | 64 | 259,706 | 4,868,185 | 59,799 | $3.47 | 64 | 15 min |
| [52](session-1-2026-12-27.md#prompt-52) | Sprint stamina (issue 7) | general-purpose | opus-5-6 | [7](TICKETS.md#ticket-7) | 20 | 156,219 | 990,411 | 27,149 | $1.52 | 22 | 9 min |
| [54](session-1-2026-12-27.md#prompt-54) | Crouch slide (issue 8) | general-purpose | opus-5-6 | [8](TICKETS.md#ticket-8) | 44 | 266,575 | 4,208,324 | 55,549 | $3.29 | 48 | 13 min |
| [57](session-1-2026-12-27.md#prompt-57) | Dodge roll (issue 6) (resumed 2 times) | general-purpose | opus-5-6 | [6](TICKETS.md#ticket-6) | 114 | 1,132,554 | 11,437,825 | 154,473 | $11.04 | 89 | 55 min |
| [72](session-1-2026-12-28.md#prompt-72) | Iron sights (issue 3) (resumed once) | general-purpose | opus-5-6 | [3](TICKETS.md#ticket-3) | 58 | 520,906 | 4,548,644 | 73,887 | $4.99 | 51 | 26 min |
| [79](session-1-2026-12-28.md#prompt-79) | Fix third-person sword swing (#17) | general-purpose | opus-5-6 | [17](TICKETS.md#ticket-17) | 34 | 161,076 | 1,819,002 | 28,654 | $1.74 | 28 | 12 min |
| [81](session-1-2026-12-28.md#prompt-81) | Pickups and sniper game code (resumed once) | general-purpose | opus-5-6 | [4](TICKETS.md#ticket-4) | 100 | 771,389 | 8,574,618 | 130,962 | $8.19 | 120 | 41 min |
| [81](session-1-2026-12-28.md#prompt-81) | Sniper model and pickup markers | general-purpose | opus-5-6 | [4](TICKETS.md#ticket-4) | 24 | 149,748 | 1,182,399 | 24,626 | $1.48 | 26 | 6 min |
| [88](session-1-2026-12-28.md#prompt-88) | Shockwave hammer game code (resumed once) | general-purpose | opus-5-6 | [5](TICKETS.md#ticket-5) | 96 | 719,408 | 7,218,820 | 109,131 | $7.22 | 102 | 39 min |
| [88](session-1-2026-12-28.md#prompt-88) | Hammer model, pad and swing clip | general-purpose | opus-5-6 | [5](TICKETS.md#ticket-5) | 52 | 194,726 | 3,131,309 | 34,007 | $2.28 | 42 | 12 min |
| [112](session-1-2026-12-28.md#prompt-112) | Vault over low cover (stopped) | general-purpose | opus-5-6 | – | 6 | 89,280 | 92,436 | 13,739 | $0.74 | 8 | – |
| [116](session-1-2026-12-28.md#prompt-116) | Bots jump over cover | general-purpose | opus-5-6 | – | 54 | 270,068 | 5,125,546 | 59,219 | $3.56 | 38 | 30 min |
| [117](session-1-2026-12-28.md#prompt-117) | Roof colliders in arena | general-purpose | sonnet-5-6 | – | 24 | 138,275 | 1,008,229 | 22,943 | $0.68 | 16 | 4 min |
| [124](session-1-2026-12-28-2.md#prompt-124) | Sandbox stage 1: core | general-purpose | opus-5-6 | [20](TICKETS.md#ticket-20) | 58 | 357,917 | 6,997,629 | 121,604 | $5.62 | 51 | 28 min |
| [127](session-1-2026-12-28-2.md#prompt-127) | Sandbox stage 2: console and GUI | general-purpose | opus-5-6 | [20](TICKETS.md#ticket-20) | 48 | 341,074 | 5,883,736 | 114,625 | $5.17 | 54 | 33 min |
| [128](session-1-2026-12-29.md#prompt-128) | Agent harness ticket 23 | general-purpose | opus-5-6 | [23](TICKETS.md#ticket-23) | 82 | 282,226 | 8,617,150 | 116,423 | $5.46 | 62 | 51 min |
| [129](session-1-2026-12-29.md#prompt-129) | Controller support ticket 27 | general-purpose | opus-5-6 | [27](TICKETS.md#ticket-27) | 68 | 620,624 | 7,394,974 | 94,533 | $6.47 | 63 | 31 min |
| [138](session-1-2026-12-29.md#prompt-138) | Heavy pistol ticket 18 | general-purpose | opus-5-6 | [18](TICKETS.md#ticket-18) | 86 | 335,492 | 10,890,601 | 58,111 | $5.02 | 77 | 1 h 00 min |
| [138](session-1-2026-12-29.md#prompt-138) | Volt Rifle ticket 19 (resumed 7 times, stopped once) | general-purpose | opus-5-6 | [19](TICKETS.md#ticket-19) | 352 | 4,207,130 | 33,391,264 | 272,733 | $33.17 | 315 | 2 h 13 min |
| [160](session-1-2026-12-29.md#prompt-160) | Ticket 22 open map edges | general-purpose | opus-5-6 | [22](TICKETS.md#ticket-22) | 86 | 649,796 | 10,080,610 | 66,775 | $6.60 | 71 | 50 min |
| [160](session-1-2026-12-29.md#prompt-160) | Ticket 33 sight cut-out removal | general-purpose | opus-5-6 | [33](TICKETS.md#ticket-33) | 66 | 288,124 | 5,075,174 | 36,819 | $3.19 | 68 | 17 min |
| [163](session-1-2026-12-29-2.md#prompt-163) | Ticket 21 rooftop map | general-purpose | opus-5-6 | [21](TICKETS.md#ticket-21) | 128 | 606,876 | 12,799,291 | 132,606 | $8.25 | 124 | 50 min |
| [163](session-1-2026-12-29-2.md#prompt-163) | Ticket 35 breaker sound | general-purpose | sonnet-5-6 | [35](TICKETS.md#ticket-35) | 42 | 106,421 | 1,727,231 | 19,258 | $0.63 | 25 | 15 min |
| [163](session-1-2026-12-29-2.md#prompt-163) | Ticket 24 third person mode | general-purpose | opus-5-6 | [24](TICKETS.md#ticket-24) | 68 | 325,963 | 7,304,812 | 70,913 | $4.51 | 76 | 37 min |
| [163](session-1-2026-12-29-2.md#prompt-163) | Ticket 32 hammer radius | general-purpose | sonnet-5-6 | [32](TICKETS.md#ticket-32) | 46 | 146,060 | 2,495,508 | 21,120 | $0.83 | 33 | 15 min |
| [163](session-1-2026-12-29-2.md#prompt-163) | Ticket 25 pickup range | general-purpose | sonnet-5-6 | [25](TICKETS.md#ticket-25) | 40 | 207,180 | 1,392,942 | 15,128 | $0.81 | 24 | 25 min |
| [167](session-1-2026-12-29-2.md#prompt-167) | Ticket 36 BREAKER pads | general-purpose | sonnet-5-6 | [36](TICKETS.md#ticket-36) | 26 | 98,499 | 929,445 | 13,264 | $0.47 | 18 | 8 min |
| [170](session-1-2026-12-29-2.md#prompt-170) | Plan LAN multiplayer stages | Plan | opus-5-6 | [9](TICKETS.md#ticket-9) | 12 | 175,853 | 420,761 | 19,302 | $1.35 | 22 | 3 min |
| [171](session-1-2026-12-29-2.md#prompt-171) | Ticket 44 rooftop bots | general-purpose | opus-5-6 | [44](TICKETS.md#ticket-44) | 58 | 389,436 | 3,951,216 | 33,230 | $3.40 | 36 | 34 min |
| [171](session-1-2026-12-29-2.md#prompt-171) | Ticket 45 LAN stage 1 (resumed once) | general-purpose | opus-5-6 | [45](TICKETS.md#ticket-45) | 96 | 1,305,861 | 10,982,497 | 115,695 | $11.04 | 75 | 48 min |
| [174](session-1-2026-12-30.md#prompt-174) | Ticket 48 shockwave throw | general-purpose | opus-5-6 | [48](TICKETS.md#ticket-48) | 40 | 184,300 | 2,458,674 | 32,510 | $2.06 | 26 | 17 min |
| [175](session-1-2026-12-30.md#prompt-175) | Ticket 49 drop pickup delay | general-purpose | opus-5-6 | [49](TICKETS.md#ticket-49) | 38 | 115,100 | 1,929,360 | 21,990 | $1.40 | 26 | 16 min |
| [179](session-1-2026-12-30.md#prompt-179) | Ticket 50 performance report (resumed once) | general-purpose | opus-5-6 | [50](TICKETS.md#ticket-50) | 70 | 546,226 | 6,910,752 | 101,763 | $6.15 | 57 | 35 min |
| [180](session-1-2026-12-30.md#prompt-180) | Ticket 53 LAN stage 2 | general-purpose | opus-5-6 | [53](TICKETS.md#ticket-53) | 58 | 299,317 | 7,005,265 | 98,232 | $4.86 | 56 | 29 min |
| [182](session-1-2026-12-30.md#prompt-182) | Ticket 55 bot tactics | general-purpose | opus-5-6 | [55](TICKETS.md#ticket-55) | 80 | 714,851 | 9,602,223 | 98,797 | $7.47 | 62 | 1 h 06 min |
| [186](session-1-2026-12-30.md#prompt-186) | Ticket 59 LAN stage 3 (resumed once) | general-purpose | opus-5-6 | [59](TICKETS.md#ticket-59) | 130 | 676,747 | 11,230,290 | 95,991 | $7.55 | 113 | 57 min |
| [186](session-1-2026-12-30.md#prompt-186) | Ticket 60 LAN server browser | general-purpose | sonnet-5-6 | [60](TICKETS.md#ticket-60) | 54 | 163,266 | 3,455,684 | 47,133 | $1.23 | 39 | 24 min |
| [188](session-1-2026-12-30.md#prompt-188) | Ticket 64 tick cost | general-purpose | opus-5-6 | [64](TICKETS.md#ticket-64) | 224 | 1,185,996 | 25,778,576 | 160,688 | $14.30 | 164 | 1 h 48 min |
| [192](session-1-2026-12-30.md#prompt-192) | Ticket 65 bots off row | general-purpose | sonnet-5-6 | [65](TICKETS.md#ticket-65) | 38 | 159,470 | 2,275,176 | 20,915 | $0.84 | 30 | 14 min |
| [195](session-1-2026-12-30-2.md#prompt-195) | Fix flaky tests #63 | general-purpose | opus-5-6 | [63](TICKETS.md#ticket-63) | 104 | 2,032,530 | 7,825,403 | 39,462 | $12.52 | 98 | 1 h 23 min |
| [199](session-1-2026-12-30-2.md#prompt-199) | LAN stage 4 weapons (#70) | general-purpose | opus-5-6 | [70](TICKETS.md#ticket-70) | 56 | 329,347 | 6,636,259 | 86,784 | $4.71 | 58 | 25 min |
| [199](session-1-2026-12-30-2.md#prompt-199) | Research: Godot internals and C++ | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 46 | 417,201 | 3,751,542 | 38,668 | $3.61 | 74 | 9 min |
| [199](session-1-2026-12-30-2.md#prompt-199) | Research: GoldSrc/Source 1 era | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 42 | 315,060 | 3,686,037 | 35,181 | $3.02 | 78 | 12 min |
| [199](session-1-2026-12-30-2.md#prompt-199) | Profile tick per function (#71) | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 104 | 343,724 | 12,261,324 | 74,278 | $5.66 | 78 | 37 min |
| [199](session-1-2026-12-30-2.md#prompt-199) | Research: Source 2 and modern shooters | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 38 | 264,303 | 2,755,393 | 33,579 | $2.54 | 58 | 10 min |
| [199](session-1-2026-12-30-2.md#prompt-199) | Research: crowds, data-oriented, Blow (resumed once) | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 88 | 696,295 | 6,153,421 | 58,669 | $5.89 | 96 | 27 min |
| [204](session-1-2026-12-30-2.md#prompt-204) | GDExtension toolchain (#71 native) | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 112 | 488,406 | 9,814,308 | 72,722 | $5.86 | 81 | 1 h 09 min |
| [204](session-1-2026-12-30-2.md#prompt-204) | Perf stages 1-2 (#71) | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 194 | 1,062,816 | 20,697,221 | 144,101 | $12.34 | 138 | 1 h 41 min |
| [207](session-1-2026-12-30-2.md#prompt-207) | Perf stage 3: bots on timers (#71) | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 256 | 2,051,145 | 22,971,742 | 165,342 | $18.16 | 204 | 3 h 01 min |
| [207](session-1-2026-12-30-2.md#prompt-207) | Perf stage 4: C++ mover (#71) | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 192 | 1,075,006 | 18,003,440 | 173,214 | $12.44 | 121 | 1 h 45 min |
| [207](session-1-2026-12-30-2.md#prompt-207) | Remove web build (#76) | general-purpose | sonnet-5-6 | [76](TICKETS.md#ticket-76) | 34 | 144,083 | 1,909,944 | 20,368 | $0.75 | 26 | 15 min |
| [209](session-1-2026-12-30-3.md#prompt-209) | Perf stage 5: remaining script to C++ (#71) | general-purpose | opus-5-6 | [71](TICKETS.md#ticket-71) | 180 | 1,029,710 | 17,270,704 | 137,876 | $11.36 | 155 | 1 h 41 min |
| [224](session-1-2026-12-31.md#prompt-224) | Ledger split and indexes (#81) | general-purpose | opus-5-6 | [81](TICKETS.md#ticket-81) | 68 | 646,945 | 5,020,394 | 88,875 | $6.02 | 59 | 34 min |
| [225](session-1-2026-12-31.md#prompt-225) | FPS counter setting (#82) | general-purpose | sonnet-5-6 | [82](TICKETS.md#ticket-82) | 38 | 174,960 | 2,510,025 | 28,376 | $0.97 | 28 | 16 min |
| [232](session-1-2026-12-31.md#prompt-232) | Ticket 29 rebinding | general-purpose | opus-5-6 | [29](TICKETS.md#ticket-29) | 68 | 264,114 | 6,850,655 | 78,695 | $4.26 | 54 | 40 min |
| [232](session-1-2026-12-31.md#prompt-232) | Ticket 16 health drops (resumed once) | general-purpose | opus-5-6 | [16](TICKETS.md#ticket-16) | 116 | 1,961,100 | 11,208,119 | 93,424 | $13.92 | 125 | 1 h 52 min |
| [232](session-1-2026-12-31.md#prompt-232) | Ticket 68 fall floor | general-purpose | sonnet-5-6 | [68](TICKETS.md#ticket-68) | 88 | 209,889 | 7,348,108 | 39,286 | $1.65 | 54 | 41 min |
| [232](session-1-2026-12-31.md#prompt-232) | Ticket 26 spent weapons stay | general-purpose | opus-5-6 | [26](TICKETS.md#ticket-26) | 64 | 696,189 | 4,665,966 | 34,210 | $5.10 | 38 | 58 min |
| [232](session-1-2026-12-31.md#prompt-232) | Ticket 73 sprint animation (resumed once) | general-purpose | opus-5-6 | [73](TICKETS.md#ticket-73) | 194 | 2,463,307 | 16,944,639 | 106,781 | $17.84 | 159 | 2 h 29 min |
| [234](session-1-2026-12-31.md#prompt-234) | Ticket 9 internet play | general-purpose | opus-5-6 | [9](TICKETS.md#ticket-9) | 136 | 1,523,488 | 14,095,084 | 104,121 | $12.52 | 129 | 1 h 39 min |
| [246](session-1-2026-12-31.md#prompt-246) | Ticket 79 research phase (resumed once) | general-purpose | opus-5-6 | [79](TICKETS.md#ticket-79) | 114 | 927,868 | 9,580,888 | 103,946 | $8.63 | 106 | 43 min |
| [248](session-1-2026-12-31.md#prompt-248) | Ticket 96 prior art research | general-purpose | opus-5-6 | [96](TICKETS.md#ticket-96) | 40 | 412,265 | 3,311,093 | 46,725 | $3.66 | 71 | 10 min |
| [252](session-1-2026-12-31-2.md#prompt-252) | Ticket 96 build observability | general-purpose | opus-5-6 | [96](TICKETS.md#ticket-96) | 514 | 2,931,689 | 56,058,184 | 533,385 | $36.54 | 384 | 4 h 08 min |
| [270](session-1-2026-12-31-2.md#prompt-270) | Ticket 99 SMG balance | general-purpose | opus-5-6 | [99](TICKETS.md#ticket-99) | 62 | 434,067 | 4,565,798 | 35,378 | $3.79 | 36 | 39 min |
| [270](session-1-2026-12-31-2.md#prompt-270) | Ticket 100 hammer power weapon | general-purpose | opus-5-6 | [100](TICKETS.md#ticket-100) | 120 | 1,077,528 | 9,085,819 | 92,172 | $9.05 | 94 | 1 h 12 min |
| [270](session-1-2026-12-31-2.md#prompt-270) | Ticket 83 shotgun | general-purpose | opus-5-6 | [83](TICKETS.md#ticket-83) | 266 | 1,041,938 | 25,382,081 | 140,349 | $13.09 | 223 | 2 h 11 min |
| [273](session-1-2026-12-31-2.md#prompt-273) | Ticket 103 local container release | general-purpose | opus-5-6 | [103](TICKETS.md#ticket-103) | 56 | 381,475 | 2,766,120 | 42,224 | $3.31 | 37 | 41 min |
| [277](session-1-2027-01-01.md#prompt-277) | Ticket 105 hitch fixes | general-purpose | opus-5-6 | [105](TICKETS.md#ticket-105) | 100 | 1,269,024 | 11,662,104 | 69,727 | $10.07 | 96 | 1 h 11 min |
| [215](session-2-2026-12-27.md#prompt-215) | Fetch GameCraft-Bench site | web-fetch | haiku-5-5 | – | 4 | 17,546 | 4,408 | 6,408 | $0.01 | 2 | under 1 min |
| [215](session-2-2026-12-27.md#prompt-215) | Fetch AA 3D article | web-fetch | haiku-5-5 | – | 4 | 16,683 | 4,343 | 3,204 | $0.00 | 2 | under 1 min |
| [215](session-2-2026-12-27.md#prompt-215) | Fetch wccftech article | web-fetch | haiku-5-5 | – | 4 | 16,023 | 4,499 | 6,096 | $0.01 | 2 | under 1 min |
| [216](session-2-2026-12-27.md#prompt-216) | Fetch OpenAI game dev post | web-fetch | haiku-5-5 | – | 4 | 14,928 | 7,245 | 3,151 | $0.00 | 2 | under 1 min |
| [216](session-2-2026-12-27.md#prompt-216) | Fetch GameDevBench arXiv | web-fetch | haiku-5-5 | – | 4 | 21,429 | 7,172 | 4,982 | $0.01 | 2 | 1 min |
| [216](session-2-2026-12-27.md#prompt-216) | Fetch AAAWorld listing | web-fetch | haiku-5-5 | – | 4 | 5,269 | 7,129 | 534 | $0.00 | 2 | under 1 min |
| [216](session-2-2026-12-27.md#prompt-216) | Fetch AA-3D live leaderboard | web-fetch | haiku-5-5 | – | 4 | 21,636 | 7,171 | 4,050 | $0.00 | 2 | under 1 min |
| **All** |  |  |  |  | **6,936** | **48,688,178** | **623,533,861** | **6,318,663** | **$479.67** | **5,957** | **57 h 08 min** |
