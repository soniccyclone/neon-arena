# Tickets

[Build ledger](../LEDGER.md) · [Usage](USAGE.md)

Every GitHub issue this ledger touches, in order of number. [What they cost](#by-cost) is at the end.

**How this page is made.** `tools/make_ledger.py` builds it from the conversations; only the line in *italics* is written by hand
(`docs/ledger_notes.json`). A prompt is listed under a ticket when it names the number, when the issue was created while it was being
answered, when its first subagent was launched or a later one was sent a message under it, or when it answers a question that named the
ticket. Labels such as "started it" and "approved, merged or closed it" are guessed from its words. So a prompt that says "the sniper" and no number is missed, one that names several tickets is listed under each, and a
number that meant something else can slip in. "Also mentioned" are prompts whose replies name the ticket. Costs are those of the subagents
briefed for the ticket, estimated at API list prices; work done in the main conversation is not split by ticket.

## Ticket 1

**Crouching does not give real cover behind boxes** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/1)

*Fixed together with #2: a deeper crouch animation and slightly taller low cover.*

The owner's prompts:

- [Prompt 34](session-1-2026-12-27.md#prompt-34) · answered a question about it: “push both, republish the web build, and close the tickets”

Steps, by prompt: closed by hand [34](session-1-2026-12-27.md#prompt-34).

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [33](session-1-2026-12-27.md#prompt-33).

## Ticket 2

**Allow looking around during the pre-match countdown** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/2)

*Fixed together with #1. The assistant first did this work itself; the owner asked why it was not using subagents.*

The owner's prompts:

- [Prompt 34](session-1-2026-12-27.md#prompt-34) · answered a question about it: “push both, republish the web build, and close the tickets”

Steps, by prompt: closed by hand [34](session-1-2026-12-27.md#prompt-34).

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [33](session-1-2026-12-27.md#prompt-33), [193](session-1-2026-12-30.md#prompt-193).

## Ticket 3

**Iron sights (aim down sights) on all non-melee weapons** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/3)

*The first sights covered the very target you aimed at, which the owner caught by playing. The post was made thin and the bullet lands just above it. The trick used to see through the gun, cutting part of it away, later turned out to leave floating pieces and was removed again in #33.*

The owner's prompts:

- [Prompt 72](session-1-2026-12-28.md#prompt-72) · work on it began: “yes commit, push, close #14, and republish the web build. Then begin iron sights.”
- [Prompt 73](session-1-2026-12-28.md#prompt-73) · passed on to its subagent: “So one problem is that when aiming down iron sights your new iron sight reticule fully covers whatever you're …”
- [Prompt 74](session-1-2026-12-28.md#prompt-74) · approved, merged or closed it: “yes commit, push, close #3, and republish the web build”

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [51](session-1-2026-12-27.md#prompt-51), [69](session-1-2026-12-28.md#prompt-69).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Iron sights (issue 3) | opus-5-6 | 73,887 | 5,143,495 | $4.99 | 26 min |

## Ticket 4

**Map pickups, with a sniper rifle as the first pickup weapon** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/4)

*Built, played, and then reworked: the owner's idea was three weapon slots with swapping and dropped weapons, not a fourth slot. The default pistol got limited ammunition so that dropped pistols are worth picking up.*

The owner's prompts:

- [Prompt 81](session-1-2026-12-28.md#prompt-81) · work on it began: “next up do the pickups and sniper ticket”
- [Prompt 83](session-1-2026-12-28.md#prompt-83) · passed on to its subagent: “Ok I switched to my personal account. But the repo rules stand since I want this to be open source anyways. …”

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [51](session-1-2026-12-27.md#prompt-51), [69](session-1-2026-12-28.md#prompt-69), [74](session-1-2026-12-28.md#prompt-74), [78](session-1-2026-12-28.md#prompt-78), [86](session-1-2026-12-28.md#prompt-86), [87](session-1-2026-12-28.md#prompt-87).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Pickups and sniper game code | opus-5-6 | 130,962 | 9,477,069 | $8.19 | 41 min |
| Sniper model and pickup markers | opus-5-6 | 24,626 | 1,356,797 | $1.48 | 6 min |
| **Together** |  | **155,588** | **10,833,866** | **$9.67** | **47 min** |

## Ticket 5

**Shockwave hammer: heavy melee pickup with area knockback** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/5)

*Changed several times while the owner played: charges are spent only when the blow lands, no free katana once it is empty, and a much faster swing. The stamina rules were corrected along the way: stamina pays for actions, never for speed.*

The owner's prompts:

- [Prompt 88](session-1-2026-12-28.md#prompt-88) · work on it began: “Shockwave hammer. Also open a ticket for a Glock sidearm. Standard lower ammo and higher damage than the …”
- [Prompt 98](session-1-2026-12-28.md#prompt-98) · passed on to its subagent: “Animation canceling should preserve the charge. Charge should only be spent if the shockwave and damage …”
- [Prompt 99](session-1-2026-12-28.md#prompt-99) · passed on to its subagent: “yes katanas drop on death, but with a lower drop rate than 100% to keep map clutter down and pseudo punish …”
- [Prompt 109](session-1-2026-12-28.md#prompt-109) · answered a question about it: “Make the hammer swing faster than it currently does. I'd say make it like take 2/3rds the time it's currently …”
- [Prompt 113](session-1-2026-12-28.md#prompt-113) · approved, merged or closed it: “yes commit, push, close #5, and republish the web build. Do so before vault changes get in since I want to …”

Steps, by prompt: closed by hand [113](session-1-2026-12-28.md#prompt-113).

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [51](session-1-2026-12-27.md#prompt-51), [69](session-1-2026-12-28.md#prompt-69), [74](session-1-2026-12-28.md#prompt-74), [78](session-1-2026-12-28.md#prompt-78), [87](session-1-2026-12-28.md#prompt-87), [97](session-1-2026-12-28.md#prompt-97), [104](session-1-2026-12-28.md#prompt-104), [105](session-1-2026-12-28.md#prompt-105), [108](session-1-2026-12-28.md#prompt-108), [112](session-1-2026-12-28.md#prompt-112).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Shockwave hammer game code | opus-5-6 | 109,131 | 8,047,455 | $7.22 | 39 min |
| Hammer model, pad and swing clip | opus-5-6 | 34,007 | 3,360,094 | $2.28 | 12 min |
| **Together** |  | **143,138** | **11,407,549** | **$9.50** | **51 min** |

## Ticket 6

**Dodge roll** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/6)

*The first version was too restrictive. The owner had the cooldown, the ground-only rule, the one-dodge-per-jump limit and an input buffer the assistant had added taken out one after the other. That exchange is where the project's movement rules come from.*

The owner's prompts:

- [Prompt 57](session-1-2026-12-27.md#prompt-57) · work on it began: “yes commit, push, close #15, and republish the web build. And then start on the dodge”
- [Prompt 58](session-1-2026-12-27.md#prompt-58) · answered a question about it: “V is way too far away. Make it Alt instead.”
- [Prompt 59](session-1-2026-12-27.md#prompt-59) · passed on to its subagent: “Also, I don't like overly restricting movement systems. Allowing comboing movements enables a high skill …”
- [Prompt 60](session-1-2026-12-27.md#prompt-60) · passed on to its subagent: “Dude get rid of the stupid cooldown on the dodge! We already have stamina limiting it! Or maybe just …”
- [Prompt 61](session-1-2026-12-27.md#prompt-61) · passed on to its subagent: “lift the one air dodge per jump limit too. And make a note to have me heavily review that input buffer since …”
- [Prompt 62](session-1-2026-12-27.md#prompt-62) · passed on to its subagent: “Get rid of that crappy input buffering completely. I want to be able to spam roll. Even if I'm in the middle …”
- [Prompt 63](session-1-2026-12-27.md#prompt-63) · passed on to its subagent: “Also, let's try the V key out again for the roll button. I can see it working out.”
- [Prompt 65](session-1-2026-12-27.md#prompt-65) · passed on to its subagent: “yes add it and leave the 14 cap alone”
- [Prompt 66](session-1-2026-12-27.md#prompt-66) · approved, merged or closed it: “yes commit, push, close #6, and republish the web build”

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [51](session-1-2026-12-27.md#prompt-51), [52](session-1-2026-12-27.md#prompt-52), [56](session-1-2026-12-27.md#prompt-56).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Dodge roll (issue 6) | opus-5-6 | 154,473 | 12,724,966 | $11.04 | 55 min |

## Ticket 7

**Stamina for sprinting** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/7)

*Accepted as built. Sprinting then felt too slow, which became #15, and the rule that carried speed drains stamina in the air was removed during #5.*

The owner's prompts:

- [Prompt 52](session-1-2026-12-27.md#prompt-52) · work on it began: “start on the movement batch with stamina”
- [Prompt 53](session-1-2026-12-27.md#prompt-53) · approved, merged or closed it: “commit and push, close #7, and republish the web build. Also i adore the bunny hopping so we good there.”

Steps, by prompt: closed by hand [53](session-1-2026-12-27.md#prompt-53).

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [51](session-1-2026-12-27.md#prompt-51).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Sprint stamina (issue 7) | opus-5-6 | 27,149 | 1,173,799 | $1.52 | 9 min |

## Ticket 8

**Crouch slide out of a sprint** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/8)

*Accepted as built. Its stamina cost was removed later, during #5.*

The owner's prompts:

- [Prompt 54](session-1-2026-12-27.md#prompt-54) · work on it began: “next up do the crouch slide ticket”

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [51](session-1-2026-12-27.md#prompt-51), [52](session-1-2026-12-27.md#prompt-52), [53](session-1-2026-12-27.md#prompt-53), [55](session-1-2026-12-27.md#prompt-55).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Crouch slide (issue 8) | opus-5-6 | 55,549 | 4,530,492 | $3.29 | 13 min |

## Ticket 9

**Online multiplayer (peer-to-peer)** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/9)

*The issue text was out of date (browser play, dropped in #76), so the assistant proposed a scope. The first agent launch was blocked by the permission check, the owner then chose the scope and moved the router port-opening button to #86. Tested only through a simulated bad connection on one computer, never over the real internet. The merge needed two small conflicts reconciled with #29 and #16.*

The owner's prompts:

- [Prompt 170](session-1-2026-12-29-2.md#prompt-170) · work on it began: “I approve everything. Put a bow on it all. Once you've finished house keeping (e.g. ledger, release, etc.) …”
- [Prompt 233](session-1-2026-12-31.md#prompt-233) · named it: “Tack on #9 as well.”
- [Prompt 234](session-1-2026-12-31.md#prompt-234) · named it: “Do all parts of #9 except the router button. Write that up as a separate gh issue and defer working on it for …”
- [Prompt 243](session-1-2026-12-31.md#prompt-243) · approved, merged or closed it: “I approve 9”

Steps, by prompt: work started [233](session-1-2026-12-31.md#prompt-233) · pull request [243](session-1-2026-12-31.md#prompt-243) · merge run [246](session-1-2026-12-31.md#prompt-246).

Also mentioned: [31](session-1-2026-12-27.md#prompt-31), [51](session-1-2026-12-27.md#prompt-51), [69](session-1-2026-12-28.md#prompt-69), [74](session-1-2026-12-28.md#prompt-74), [78](session-1-2026-12-28.md#prompt-78), [87](session-1-2026-12-28.md#prompt-87), [159](session-1-2026-12-29.md#prompt-159), [162](session-1-2026-12-29.md#prompt-162), [163](session-1-2026-12-29-2.md#prompt-163), [193](session-1-2026-12-30.md#prompt-193), [231](session-1-2026-12-31.md#prompt-231), [235](session-1-2026-12-31.md#prompt-235), [238](session-1-2026-12-31.md#prompt-238), [239](session-1-2026-12-31.md#prompt-239), [241](session-1-2026-12-31.md#prompt-241), [242](session-1-2026-12-31.md#prompt-242), [244](session-1-2026-12-31.md#prompt-244), [245](session-1-2026-12-31.md#prompt-245), [246](session-1-2026-12-31.md#prompt-246), [249](session-1-2026-12-31-2.md#prompt-249).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Plan LAN multiplayer stages | opus-5-6 | 19,302 | 615,928 | $1.35 | 3 min |
| Ticket 9 internet play | opus-5-6 | 104,121 | 15,722,829 | $12.52 | 1 h 39 min |
| **Together** |  | **123,423** | **16,338,757** | **$13.87** | **1 h 42 min** |

## Ticket 10

**Performance: run on very low-end hardware, with a deliberate GameCube-era look** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/10)

*It began with an agent measuring the old look for so long that the owner stopped it: the point was to change the art style, not to benchmark it. Three agents then restyled the game after the GameCube era. The owner's laptop still did not reach 60 frames per second; #64 and #71 went on from there.*

The owner's prompts:

- [Prompt 36](session-1-2026-12-27.md#prompt-36) · had it written up: “Write up a gh issue about performance. For how simple this game looks it is NOT justifiable that it doesn't …”
- [Prompt 39](session-1-2026-12-27.md#prompt-39) · work on it began: “start on the performance ticket”
- [Prompt 226](session-1-2026-12-31.md#prompt-226) · named it: “I posted the laptop perf results on the performance ticket. The old one, #10”

Steps, by prompt: written up [36](session-1-2026-12-27.md#prompt-36) · closed by hand [199](session-1-2026-12-30-2.md#prompt-199).

Also mentioned: [44](session-1-2026-12-27.md#prompt-44), [51](session-1-2026-12-27.md#prompt-51), [69](session-1-2026-12-28.md#prompt-69), [74](session-1-2026-12-28.md#prompt-74), [78](session-1-2026-12-28.md#prompt-78), [87](session-1-2026-12-28.md#prompt-87), [159](session-1-2026-12-29.md#prompt-159), [162](session-1-2026-12-29.md#prompt-162), [163](session-1-2026-12-29-2.md#prompt-163), [178](session-1-2026-12-30.md#prompt-178), [199](session-1-2026-12-30-2.md#prompt-199), [249](session-1-2026-12-31-2.md#prompt-249).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Performance benchmark and baseline | opus-5-6 | 38,844 | 3,846,234 | $2.40 | – |
| Low-poly GameCube-era avatars | opus-5-6 | 45,130 | 3,978,903 | $2.77 | 17 min |
| Map textures and baked vertex lighting | opus-5-6 | 57,903 | 2,392,331 | $2.52 | 14 min |
| GameCube-era renderer and look | opus-5-6 | 59,799 | 5,187,754 | $3.47 | 15 min |
| **Together** |  | **201,676** | **15,405,222** | **$11.15** | **45 min** |

## Ticket 11

**C-w in browser kills tab** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/11)

*A small fix made in the main conversation: C toggles crouch, so that a browser player never has to press Ctrl+W.*

The owner's prompts:

- [Prompt 48](session-1-2026-12-27.md#prompt-48) · started it: “Yeah I'm not worried about it I was just confused when my next suggested message was to have you update the …”
- [Prompt 49](session-1-2026-12-27.md#prompt-49) · approved, merged or closed it: “yes push, republish the web build, and close #11”

Steps, by prompt: closed by hand [50](session-1-2026-12-27.md#prompt-50).

Also mentioned: [50](session-1-2026-12-27.md#prompt-50), [220](session-2-2026-12-27.md#prompt-220).

## Ticket 12

**Swap primary and melee weapon positions** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/12)

*A small change made in the main conversation.*

The owner's prompts:

- [Prompt 50](session-1-2026-12-27.md#prompt-50) · started it: “Then pound out 12 real quick since it's trivial.”

Steps, by prompt: closed by hand [50](session-1-2026-12-27.md#prompt-50).

## Ticket 13

**Remove 480p and make native the default rendering** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/13)

*Native became the default. The 480p option was kept on purpose, for slow machines.*

The owner's prompts:

- [Prompt 69](session-1-2026-12-28.md#prompt-69) · approved, merged or closed it: “Let's close #13 as well and state we left 480p in to come back to later for performance reasons. Also I …”

Steps, by prompt: closed by hand [69](session-1-2026-12-28.md#prompt-69).

Also mentioned: [67](session-1-2026-12-27.md#prompt-67), [68](session-1-2026-12-28.md#prompt-68).

## Ticket 14

**Make bots choose from both male and female avatars** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/14)

*The code already picked an avatar at random, so the report could not be reproduced. Bots now get an even mix of the two.*

The owner's prompts:

- [Prompt 70](session-1-2026-12-28.md#prompt-70) · started it: “ok slam out #14 real quick since that's just a trivial coin flip”
- [Prompt 72](session-1-2026-12-28.md#prompt-72) · approved, merged or closed it: “yes commit, push, close #14, and republish the web build. Then begin iron sights.”

Also mentioned: [69](session-1-2026-12-28.md#prompt-69), [71](session-1-2026-12-28.md#prompt-71).

## Ticket 15

**Increase sprint speed** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/15)

*One number, chosen by the assistant because the ticket named none. The slide had to be retuned to keep its length.*

The owner's prompts:

- [Prompt 57](session-1-2026-12-27.md#prompt-57) · approved, merged or closed it: “yes commit, push, close #15, and republish the web build. And then start on the dodge”

Also mentioned: [56](session-1-2026-12-27.md#prompt-56).

## Ticket 16

**Players should drop health on kills** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/16)

*The brief assumed the game already had health pickups; it did not, so the agent built the drops from the weapon-pickup rules. One of its new network checks failed in the assistant's own run: the test's probe could miss a heal on a busy machine. The agent fixed the test, not the game. The merge needed two documentation lines reconciled with #26.*

The owner's prompts:

- [Prompt 232](session-1-2026-12-31.md#prompt-232) · work on it began: “Start #68, #29, #26, #16 and #73 in parallel. Let's see if you can do five at once.”
- [Prompt 238](session-1-2026-12-31.md#prompt-238) · passed on to its subagent: “Anything else waiting on my review?”
- [Prompt 242](session-1-2026-12-31.md#prompt-242) · approved, merged or closed it: “I approve 16”

Steps, by prompt: pull request [242](session-1-2026-12-31.md#prompt-242) · merge run [242](session-1-2026-12-31.md#prompt-242).

Also mentioned: [163](session-1-2026-12-29-2.md#prompt-163), [231](session-1-2026-12-31.md#prompt-231), [233](session-1-2026-12-31.md#prompt-233), [234](session-1-2026-12-31.md#prompt-234), [235](session-1-2026-12-31.md#prompt-235), [239](session-1-2026-12-31.md#prompt-239), [241](session-1-2026-12-31.md#prompt-241), [243](session-1-2026-12-31.md#prompt-243), [244](session-1-2026-12-31.md#prompt-244), [245](session-1-2026-12-31.md#prompt-245), [246](session-1-2026-12-31.md#prompt-246), [249](session-1-2026-12-31-2.md#prompt-249).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 16 health drops | opus-5-6 | 93,424 | 13,262,759 | $13.92 | 1 h 52 min |

## Ticket 17

**Katana swing does not show in third person** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/17)

*The whole upper-body animation layer had been switched off since the first version. Its test only checked that the swing was active, so it passed while nothing moved. Fixing it also brought back the firing, reloading and holding poses.*

The owner's prompts:

- [Prompt 78](session-1-2026-12-28.md#prompt-78) · had it written up: “Ohhhh dang there's just NO animation for sword swing AT ALL. Log a ticket for that then handle updating the …”
- [Prompt 79](session-1-2026-12-28.md#prompt-79) · work on it began: “I'm back. Get the sword swing animation working from third person and other players perspectives. You can …”
- [Prompt 80](session-1-2026-12-28.md#prompt-80) · approved, merged or closed it: “yes commit, push, close #17, and republish the web build”

Steps, by prompt: written up [78](session-1-2026-12-28.md#prompt-78).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Fix third-person sword swing (#17) | opus-5-6 | 28,654 | 2,008,766 | $1.74 | 12 min |

## Ticket 18

**Heavy pistol: a high-damage sidearm pickup** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/18)

*Approved at the first try. The numbers had been settled in conversation before anything was built.*

The owner's prompts:

- [Prompt 88](session-1-2026-12-28.md#prompt-88) · had it written up: “Shockwave hammer. Also open a ticket for a Glock sidearm. Standard lower ammo and higher damage than the …”
- [Prompt 90](session-1-2026-12-28.md#prompt-90) · answered a question about it: “Do it. But I do want iron sights on the heavy pistol. Also can we just leave damage drop off on the heavy …”
- [Prompt 129](session-1-2026-12-29.md#prompt-129) · answered a question about it: “yes add it, commit, push, and then add controller controls as an option to the game. I have a controller …”
- [Prompt 138](session-1-2026-12-29.md#prompt-138) · work on it began: “start #18 and #19 through the harness”

Steps, by prompt: written up [88](session-1-2026-12-28.md#prompt-88) · work started [138](session-1-2026-12-29.md#prompt-138) · pull request [139](session-1-2026-12-29.md#prompt-139) · merge run [145](session-1-2026-12-29.md#prompt-145).

Also mentioned: [89](session-1-2026-12-28.md#prompt-89), [91](session-1-2026-12-28.md#prompt-91), [92](session-1-2026-12-28.md#prompt-92), [94](session-1-2026-12-28.md#prompt-94), [128](session-1-2026-12-29.md#prompt-128), [139](session-1-2026-12-29.md#prompt-139), [143](session-1-2026-12-29.md#prompt-143), [145](session-1-2026-12-29.md#prompt-145).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Heavy pistol ticket 18 | opus-5-6 | 58,111 | 11,284,290 | $5.02 | 1 h 00 min |

## Ticket 19

**Bolt-action rifle: an iron-sighted precision primary pickup** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/19)

*The most reworked weapon: the trail, floating pieces in the sights that the assistant twice failed to see in its own screenshots, the rate of fire, the damage, ten rounds instead of five, and in the end no bolt action at all, although the ticket is called one. One of the dearest tickets for that reason.*

The owner's prompts:

- [Prompt 94](session-1-2026-12-28.md#prompt-94) · had it written up: “Based off of my preferences you now know, open a new ticket and design in it a bolt action rifle pickup. …”
- [Prompt 129](session-1-2026-12-29.md#prompt-129) · answered a question about it: “yes add it, commit, push, and then add controller controls as an option to the game. I have a controller …”
- [Prompt 138](session-1-2026-12-29.md#prompt-138) · work on it began: “start #18 and #19 through the harness”
- [Prompt 143](session-1-2026-12-29.md#prompt-143) · passed on to its subagent: “On the volt rifle: - when scoped in the trail needs to appear from the scope properly and not from the side …”
- [Prompt 144](session-1-2026-12-29.md#prompt-144) · passed on to its subagent: “Well you should make the animation look like it's coming from the muzzle. That naturally would block the view …”
- [Prompt 146](session-1-2026-12-29.md#prompt-146) · passed on to its subagent: “What is this buffer thing you speak of? ALSO SERIOUSLY CAN YOU NOT SEE IN THE IRON SIGHTS SCREENSHOT THAT WE …”
- [Prompt 149](session-1-2026-12-29.md#prompt-149) · passed on to its subagent: “I feel like the volt rifle should fire faster than the sniper?”
- [Prompt 151](session-1-2026-12-29.md#prompt-151) · passed on to its subagent: “heavy pistol as you recommended. The current firing speed now is good too.”
- [Prompt 152](session-1-2026-12-29.md#prompt-152) · passed on to its subagent: “Honestly I also think that volt rifle should require four shots on body instead of 3 like the heavy pistol's. …”
- [Prompt 153](session-1-2026-12-29.md#prompt-153) · passed on to its subagent: “We definitely need more ammo in a cartridge now. Do you think 8 or 10? What if we did 10 and made the …”
- [Prompt 154](session-1-2026-12-29.md#prompt-154) · passed on to its subagent: “Take the bolt action itself completely out of the animation. No gun turning. Nothing. I fire and the fuel …”
- [Prompt 156](session-1-2026-12-29.md#prompt-156) · passed on to its subagent: “Alright get back to it”
- [Prompt 157](session-1-2026-12-29.md#prompt-157) · passed on to its subagent: “approve the volt rifle, merge it”

Steps, by prompt: written up [94](session-1-2026-12-28.md#prompt-94) · work started [138](session-1-2026-12-29.md#prompt-138) · pull request [139](session-1-2026-12-29.md#prompt-139), [145](session-1-2026-12-29.md#prompt-145), [146](session-1-2026-12-29.md#prompt-146), [150](session-1-2026-12-29.md#prompt-150), [152](session-1-2026-12-29.md#prompt-152), [153](session-1-2026-12-29.md#prompt-153), [156](session-1-2026-12-29.md#prompt-156) · changes asked for [143](session-1-2026-12-29.md#prompt-143), [149](session-1-2026-12-29.md#prompt-149), [151](session-1-2026-12-29.md#prompt-151), [152](session-1-2026-12-29.md#prompt-152), [153](session-1-2026-12-29.md#prompt-153), [154](session-1-2026-12-29.md#prompt-154) · merge run [157](session-1-2026-12-29.md#prompt-157).

Also mentioned: [95](session-1-2026-12-28.md#prompt-95), [96](session-1-2026-12-28.md#prompt-96), [97](session-1-2026-12-28.md#prompt-97), [100](session-1-2026-12-28.md#prompt-100), [101](session-1-2026-12-28.md#prompt-101), [128](session-1-2026-12-29.md#prompt-128), [139](session-1-2026-12-29.md#prompt-139), [145](session-1-2026-12-29.md#prompt-145), [147](session-1-2026-12-29.md#prompt-147).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Volt Rifle ticket 19 | opus-5-6 | 272,733 | 37,871,479 | $33.17 | 2 h 13 min |

## Ticket 20

**Sandbox map with debug tools and saved test recipes** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/20)

*Built in two stages. The owner turned a command-line switch into an in-game setting and asked for a typed console with a panel on top.*

The owner's prompts:

- [Prompt 102](session-1-2026-12-28.md#prompt-102) · had it written up: “Also new tickets for you: 1) sandbox map available in debug mode so I can easily go out and test gameplay …”
- [Prompt 104](session-1-2026-12-28.md#prompt-104) · named it: “Make #20 be a precursor to #23”
- [Prompt 124](session-1-2026-12-28-2.md#prompt-124) · work on it began: “Make it so. Then begin work on ticket #20”
- [Prompt 125](session-1-2026-12-28-2.md#prompt-125) · passed on to its subagent: “I actually do want this to just be an in game switch. Source engine style. Rather than a cli flag or env var.”
- [Prompt 126](session-1-2026-12-28-2.md#prompt-126) · passed on to its subagent: “Yeah let's do full typed console for flexibility for future things we'd do here.”
- [Prompt 128](session-1-2026-12-29.md#prompt-128) · approved, merged or closed it: “Let's go with your recommendations and then yes commit to both, update ledgers, push, close #20, run release …”

Steps, by prompt: written up [102](session-1-2026-12-28.md#prompt-102).

Also mentioned: [103](session-1-2026-12-28.md#prompt-103), [127](session-1-2026-12-28-2.md#prompt-127).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Sandbox stage 1: core | opus-5-6 | 121,604 | 7,477,208 | $5.62 | 28 min |
| Sandbox stage 2: console and GUI | opus-5-6 | 114,625 | 6,339,483 | $5.17 | 33 min |
| **Together** |  | **236,229** | **13,816,691** | **$10.80** | **1 h 01 min** |

## Ticket 21

**New map: rooftops of a 2000s metro city at night** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/21)

*The ticket asked for a few small style studies to choose from first. The assistant's brief left that step out and the whole map was built at once; the owner liked the look, so it stayed. Bots fell off the roofs often, which became #44.*

The owner's prompts:

- [Prompt 102](session-1-2026-12-28.md#prompt-102) · had it written up: “Also new tickets for you: 1) sandbox map available in debug mode so I can easily go out and test gameplay …”
- [Prompt 163](session-1-2026-12-29-2.md#prompt-163) · work on it began: “Um you did NOT check gh issues”

Steps, by prompt: written up [102](session-1-2026-12-28.md#prompt-102) · merge run [171](session-1-2026-12-29-2.md#prompt-171).

Also mentioned: [159](session-1-2026-12-29.md#prompt-159), [162](session-1-2026-12-29.md#prompt-162), [165](session-1-2026-12-29-2.md#prompt-165), [166](session-1-2026-12-29-2.md#prompt-166), [168](session-1-2026-12-29-2.md#prompt-168), [169](session-1-2026-12-29-2.md#prompt-169), [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 21 rooftop map | opus-5-6 | 132,606 | 13,538,901 | $8.25 | 50 min |

## Ticket 22

**Lighthouse map: open the edges so players can fall into the sea** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/22)

The owner's prompts:

- [Prompt 102](session-1-2026-12-28.md#prompt-102) · had it written up: “Also new tickets for you: 1) sandbox map available in debug mode so I can easily go out and test gameplay …”
- [Prompt 160](session-1-2026-12-29.md#prompt-160) · work on it began: “I think the semi auto fire buffer is fine for now btw. Someone spam clicking fire on a semi auto should just …”

Steps, by prompt: written up [102](session-1-2026-12-28.md#prompt-102) · work started [160](session-1-2026-12-29.md#prompt-160) · pull request [163](session-1-2026-12-29-2.md#prompt-163) · merge run [170](session-1-2026-12-29-2.md#prompt-170).

Also mentioned: [104](session-1-2026-12-28.md#prompt-104), [118](session-1-2026-12-28.md#prompt-118), [159](session-1-2026-12-29.md#prompt-159), [161](session-1-2026-12-29.md#prompt-161), [162](session-1-2026-12-29.md#prompt-162), [163](session-1-2026-12-29-2.md#prompt-163), [165](session-1-2026-12-29-2.md#prompt-165), [166](session-1-2026-12-29-2.md#prompt-166), [168](session-1-2026-12-29-2.md#prompt-168), [169](session-1-2026-12-29-2.md#prompt-169), [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171), [172](session-1-2026-12-30.md#prompt-172).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 22 open map edges | opus-5-6 | 66,775 | 10,797,267 | $6.60 | 50 min |

## Ticket 23

**Agent harness: build tickets in parallel, review each from its own playable preview** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/23)

*Built so that tickets can be worked on side by side. Controller support (#27) was its first real run.*

The owner's prompts:

- [Prompt 103](session-1-2026-12-28.md#prompt-103) · had it written up: “Hmm I have another ticket we should do: agent harness. Because I see that like the vast majority of our open …”
- [Prompt 104](session-1-2026-12-28.md#prompt-104) · named it: “Make #20 be a precursor to #23”
- [Prompt 126](session-1-2026-12-28-2.md#prompt-126) · answered a question about it: “Yeah let's do full typed console for flexibility for future things we'd do here.”
- [Prompt 128](session-1-2026-12-29.md#prompt-128) · work on it began: “Let's go with your recommendations and then yes commit to both, update ledgers, push, close #20, run release …”
- [Prompt 139](session-1-2026-12-29.md#prompt-139) · named it: “Also why didn't ticket #23 get closed?”

Steps, by prompt: written up [103](session-1-2026-12-28.md#prompt-103) · closed by hand [157](session-1-2026-12-29.md#prompt-157).

Also mentioned: [125](session-1-2026-12-28-2.md#prompt-125), [129](session-1-2026-12-29.md#prompt-129), [137](session-1-2026-12-29.md#prompt-137), [145](session-1-2026-12-29.md#prompt-145), [157](session-1-2026-12-29.md#prompt-157).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Agent harness ticket 23 | opus-5-6 | 116,423 | 9,015,881 | $5.46 | 51 min |

## Ticket 24

**Implement proper third person mode** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/24)

*Merged together with six other tickets in one go.*

The owner's prompts:

- [Prompt 163](session-1-2026-12-29-2.md#prompt-163) · work on it began: “Um you did NOT check gh issues”

Steps, by prompt: merge run [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171).

Also mentioned: [165](session-1-2026-12-29-2.md#prompt-165), [168](session-1-2026-12-29-2.md#prompt-168), [169](session-1-2026-12-29-2.md#prompt-169), [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 24 third person mode | opus-5-6 | 70,913 | 7,701,756 | $4.51 | 37 min |

## Ticket 25

**Increase pickup range** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/25)

*The first version doubled the reach. The owner had only meant a little more, and it was cut back to 1.5 m after the merge.*

The owner's prompts:

- [Prompt 163](session-1-2026-12-29-2.md#prompt-163) · work on it began: “Um you did NOT check gh issues”

Steps, by prompt: merge run [170](session-1-2026-12-29-2.md#prompt-170).

Also mentioned: [165](session-1-2026-12-29-2.md#prompt-165), [168](session-1-2026-12-29-2.md#prompt-168), [169](session-1-2026-12-29-2.md#prompt-169), [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171), [172](session-1-2026-12-30.md#prompt-172).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 25 pickup range | sonnet-5-6 | 15,128 | 1,615,290 | $0.81 | 25 min |

## Ticket 26

**Stop deleting power weapons once they are spent** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/26)

*Built by one agent alongside five other tickets and merged as built. The agent also found that any empty weapon vanished when swapped for one on the ground, and fixed that too.*

The owner's prompts:

- [Prompt 232](session-1-2026-12-31.md#prompt-232) · work on it began: “Start #68, #29, #26, #16 and #73 in parallel. Let's see if you can do five at once.”

Steps, by prompt: pull request [236](session-1-2026-12-31.md#prompt-236) · merge run [238](session-1-2026-12-31.md#prompt-238).

Also mentioned: [163](session-1-2026-12-29-2.md#prompt-163), [231](session-1-2026-12-31.md#prompt-231), [233](session-1-2026-12-31.md#prompt-233), [234](session-1-2026-12-31.md#prompt-234), [235](session-1-2026-12-31.md#prompt-235), [236](session-1-2026-12-31.md#prompt-236), [238](session-1-2026-12-31.md#prompt-238), [239](session-1-2026-12-31.md#prompt-239), [240](session-1-2026-12-31.md#prompt-240), [241](session-1-2026-12-31.md#prompt-241), [242](session-1-2026-12-31.md#prompt-242), [246](session-1-2026-12-31.md#prompt-246), [249](session-1-2026-12-31-2.md#prompt-249).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 26 spent weapons stay | opus-5-6 | 34,210 | 5,396,429 | $5.10 | 58 min |

## Ticket 27

**Controller support** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/27)

*The first ticket through the harness of #23. The brief had also hidden the menu's focus frame for mouse players, which nobody had asked for; it was put back.*

The owner's prompts:

- [Prompt 129](session-1-2026-12-29.md#prompt-129) · had it written up: “yes add it, commit, push, and then add controller controls as an option to the game. I have a controller …”

Steps, by prompt: written up [129](session-1-2026-12-29.md#prompt-129) · work started [129](session-1-2026-12-29.md#prompt-129) · pull request [135](session-1-2026-12-29.md#prompt-135) · merge run [135](session-1-2026-12-29.md#prompt-135).

Also mentioned: [130](session-1-2026-12-29.md#prompt-130), [137](session-1-2026-12-29.md#prompt-137), [139](session-1-2026-12-29.md#prompt-139).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Controller support ticket 27 | opus-5-6 | 94,533 | 8,110,199 | $6.47 | 31 min |

## Ticket 29

**Let players rebind keys and pad buttons** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/29)

*Built by one agent and approved after one look. Its first merge stopped on a LAN check that fails by timing when the machine is busy (six tickets were being tested at once); the retry passed.*

The owner's prompts:

- [Prompt 136](session-1-2026-12-29.md#prompt-136) · had it written up: “write up another ticket for enabling players to rebind bindings. We won't work on it yet but we should do …”
- [Prompt 163](session-1-2026-12-29-2.md#prompt-163) · answered a question about it: “Um you did NOT check gh issues”
- [Prompt 232](session-1-2026-12-31.md#prompt-232) · work on it began: “Start #68, #29, #26, #16 and #73 in parallel. Let's see if you can do five at once.”

Steps, by prompt: written up [136](session-1-2026-12-29.md#prompt-136) · pull request [235](session-1-2026-12-31.md#prompt-235) · merge run [235](session-1-2026-12-31.md#prompt-235), [241](session-1-2026-12-31.md#prompt-241).

Also mentioned: [137](session-1-2026-12-29.md#prompt-137), [159](session-1-2026-12-29.md#prompt-159), [162](session-1-2026-12-29.md#prompt-162), [231](session-1-2026-12-31.md#prompt-231), [233](session-1-2026-12-31.md#prompt-233), [234](session-1-2026-12-31.md#prompt-234), [235](session-1-2026-12-31.md#prompt-235), [236](session-1-2026-12-31.md#prompt-236), [238](session-1-2026-12-31.md#prompt-238), [239](session-1-2026-12-31.md#prompt-239), [240](session-1-2026-12-31.md#prompt-240), [241](session-1-2026-12-31.md#prompt-241), [242](session-1-2026-12-31.md#prompt-242), [246](session-1-2026-12-31.md#prompt-246), [249](session-1-2026-12-31-2.md#prompt-249).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 29 rebinding | opus-5-6 | 78,695 | 7,193,532 | $4.26 | 40 min |

## Ticket 32

**Make shock hammer radius wider** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/32)

*Accepted as built.*

The owner's prompts:

- [Prompt 163](session-1-2026-12-29-2.md#prompt-163) · work on it began: “Um you did NOT check gh issues”

Steps, by prompt: pull request [163](session-1-2026-12-29-2.md#prompt-163) · merge run [170](session-1-2026-12-29-2.md#prompt-170).

Also mentioned: [165](session-1-2026-12-29-2.md#prompt-165), [168](session-1-2026-12-29-2.md#prompt-168), [169](session-1-2026-12-29-2.md#prompt-169), [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 32 hammer radius | sonnet-5-6 | 21,120 | 2,662,734 | $0.83 | 15 min |

## Ticket 33

**Iron sights: remove the cut-out effect from the SMG, pistol and heavy pistol** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/33)

*Grew out of #19: the effect that cut part of the gun away left floating and sliced pieces. All sights are now open by their real shape.*

The owner's prompts:

- [Prompt 147](session-1-2026-12-29.md#prompt-147) · had it written up: “Yes”
- [Prompt 160](session-1-2026-12-29.md#prompt-160) · work on it began: “I think the semi auto fire buffer is fine for now btw. Someone spam clicking fire on a semi auto should just …”
- [Prompt 161](session-1-2026-12-29.md#prompt-161) · approved, merged or closed it: “approve 33, merge it”

Steps, by prompt: written up [147](session-1-2026-12-29.md#prompt-147) · work started [160](session-1-2026-12-29.md#prompt-160) · pull request [160](session-1-2026-12-29.md#prompt-160) · merge run [161](session-1-2026-12-29.md#prompt-161).

Also mentioned: [157](session-1-2026-12-29.md#prompt-157), [159](session-1-2026-12-29.md#prompt-159), [162](session-1-2026-12-29.md#prompt-162).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 33 sight cut-out removal | opus-5-6 | 36,819 | 5,400,183 | $3.19 | 17 min |

## Ticket 35

**Make breaker sound stronger** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/35)

*Accepted as built.*

The owner's prompts:

- [Prompt 163](session-1-2026-12-29-2.md#prompt-163) · work on it began: “Um you did NOT check gh issues”

Steps, by prompt: pull request [163](session-1-2026-12-29-2.md#prompt-163) · merge run [170](session-1-2026-12-29-2.md#prompt-170).

Also mentioned: [165](session-1-2026-12-29-2.md#prompt-165), [168](session-1-2026-12-29-2.md#prompt-168), [169](session-1-2026-12-29-2.md#prompt-169), [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 35 breaker sound | sonnet-5-6 | 19,258 | 1,852,952 | $0.63 | 15 min |

## Ticket 36

**Put two breakers on lighthouse map near volt rifle spawners** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/36)

*The ticket asked for two more; the owner made it four, two in each team's yard.*

The owner's prompts:

- [Prompt 167](session-1-2026-12-29-2.md#prompt-167) · work on it began: “Nah breaker isn't OP. Put four on the map. In each team's home like the volt rifle is.”

Steps, by prompt: work started [167](session-1-2026-12-29-2.md#prompt-167) · merge run [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171).

Also mentioned: [163](session-1-2026-12-29-2.md#prompt-163), [166](session-1-2026-12-29-2.md#prompt-166), [168](session-1-2026-12-29-2.md#prompt-168), [169](session-1-2026-12-29-2.md#prompt-169), [170](session-1-2026-12-29-2.md#prompt-170), [171](session-1-2026-12-29-2.md#prompt-171).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 36 BREAKER pads | sonnet-5-6 | 13,264 | 1,041,234 | $0.47 | 8 min |

## Ticket 44

**Rooftops: bots keep away from the roof edges, one death per fall** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/44)

*Approved, though the owner noticed in the same match that the bots all gathered in one area. That became #55.*

The owner's prompts:

- [Prompt 171](session-1-2026-12-29-2.md#prompt-171) · had it written up: “Also, why does falling off the map trigger two deaths?”
- [Prompt 182](session-1-2026-12-30.md#prompt-182) · approved, merged or closed it: “I approve 44 as it stands and yes write up a gh issue for the new bot tactics and begin working on it in …”

Steps, by prompt: written up [171](session-1-2026-12-29-2.md#prompt-171) · work started [171](session-1-2026-12-29-2.md#prompt-171) · merge run [182](session-1-2026-12-30.md#prompt-182).

Also mentioned: [172](session-1-2026-12-30.md#prompt-172), [173](session-1-2026-12-30.md#prompt-173), [175](session-1-2026-12-30.md#prompt-175), [180](session-1-2026-12-30.md#prompt-180), [181](session-1-2026-12-30.md#prompt-181).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 44 rooftop bots | opus-5-6 | 33,230 | 4,373,940 | $3.40 | 34 min |

## Ticket 45

**LAN multiplayer, stage 1: host, join, see each other move** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/45)

*Started without looking up how other shooters do their networking, which the owner called out. The build also changed each player's own frame pacing, to help with testing two windows on one PC. That was taken out again for the window being played in.*

The owner's prompts:

- [Prompt 171](session-1-2026-12-29-2.md#prompt-171) · had it written up: “Also, why does falling off the map trigger two deaths?”
- [Prompt 173](session-1-2026-12-30.md#prompt-173) · passed on to its subagent: “I'm sorry did you just like lock people's fps together!? Did you not refer to ANY prior art on arena shooter …”
- [Prompt 177](session-1-2026-12-30.md#prompt-177) · answered a question about it: “Yes”

Steps, by prompt: written up [171](session-1-2026-12-29-2.md#prompt-171) · work started [171](session-1-2026-12-29-2.md#prompt-171) · merge run [177](session-1-2026-12-30.md#prompt-177).

Also mentioned: [172](session-1-2026-12-30.md#prompt-172), [175](session-1-2026-12-30.md#prompt-175), [176](session-1-2026-12-30.md#prompt-176), [179](session-1-2026-12-30.md#prompt-179), [180](session-1-2026-12-30.md#prompt-180).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 45 LAN stage 1 | opus-5-6 | 115,695 | 12,404,149 | $11.04 | 48 min |

## Ticket 48

**Hammer shockwave: the throw wins over the victim's movement** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/48)

*Found by the owner: bots walked into the blast and hardly moved.*

The owner's prompts:

- [Prompt 174](session-1-2026-12-30.md#prompt-174) · had it written up: “The shock hammer shockwave needs to take precedence over player movement. I noticed the bots effectively …”

Steps, by prompt: written up [174](session-1-2026-12-30.md#prompt-174) · work started [174](session-1-2026-12-30.md#prompt-174) · merge run [184](session-1-2026-12-30.md#prompt-184).

Also mentioned: [175](session-1-2026-12-30.md#prompt-175), [179](session-1-2026-12-30.md#prompt-179), [180](session-1-2026-12-30.md#prompt-180), [181](session-1-2026-12-30.md#prompt-181), [182](session-1-2026-12-30.md#prompt-182), [183](session-1-2026-12-30.md#prompt-183), [184](session-1-2026-12-30.md#prompt-184).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 48 shockwave throw | opus-5-6 | 32,510 | 2,675,524 | $2.06 | 17 min |

## Ticket 49

**A weapon you just dropped cannot be taken back at once** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/49)

The owner's prompts:

- [Prompt 175](session-1-2026-12-30.md#prompt-175) · had it written up: “We also need a slight lag on when a weapon can get picked up after dropping it so you can't spam weapon …”

Steps, by prompt: written up [175](session-1-2026-12-30.md#prompt-175) · work started [175](session-1-2026-12-30.md#prompt-175) · merge run [184](session-1-2026-12-30.md#prompt-184).

Also mentioned: [179](session-1-2026-12-30.md#prompt-179), [180](session-1-2026-12-30.md#prompt-180), [181](session-1-2026-12-30.md#prompt-181), [182](session-1-2026-12-30.md#prompt-182), [183](session-1-2026-12-30.md#prompt-183), [184](session-1-2026-12-30.md#prompt-184).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 49 drop pickup delay | opus-5-6 | 21,990 | 2,066,488 | $1.40 | 16 min |

## Ticket 50

**Performance report: match stats and hardware the owner can send back** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/50)

*Lets the game record a match without a player and write a report. It showed that the laptop's processor, not its graphics chip, was the limit.*

The owner's prompts:

- [Prompt 178](session-1-2026-12-30.md#prompt-178) · had it written up: “I also have a new gh issue associated with performance: metrics. I just opened up the Linux godot build on my …”
- [Prompt 179](session-1-2026-12-30.md#prompt-179) · work on it began: “No prioritize this one so I can start performance benchmarking as we get back to the rest of the multiplayer …”
- [Prompt 182](session-1-2026-12-30.md#prompt-182) · answered a question about it: “I approve 44 as it stands and yes write up a gh issue for the new bot tactics and begin working on it in …”
- [Prompt 184](session-1-2026-12-30.md#prompt-184) · passed on to its subagent: “I approve it all. Merge them all, cut the release, then give me exact instructions on getting the benchmark …”

Steps, by prompt: written up [178](session-1-2026-12-30.md#prompt-178) · work started [179](session-1-2026-12-30.md#prompt-179) · merge run [184](session-1-2026-12-30.md#prompt-184).

Also mentioned: [180](session-1-2026-12-30.md#prompt-180), [181](session-1-2026-12-30.md#prompt-181), [183](session-1-2026-12-30.md#prompt-183).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 50 performance report | opus-5-6 | 101,763 | 7,558,811 | $6.15 | 35 min |

## Ticket 53

**LAN multiplayer, stage 2: shooting, death, respawn and score between players** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/53)

*Shooting, death, respawn and score between players. The pause menu does not protect anybody.*

The owner's prompts:

- [Prompt 180](session-1-2026-12-30.md#prompt-180) · had it written up: “I had approved the pickup distance tho right? It felt good.”

Steps, by prompt: written up [180](session-1-2026-12-30.md#prompt-180) · work started [180](session-1-2026-12-30.md#prompt-180) · merge run [184](session-1-2026-12-30.md#prompt-184).

Also mentioned: [182](session-1-2026-12-30.md#prompt-182), [183](session-1-2026-12-30.md#prompt-183), [184](session-1-2026-12-30.md#prompt-184).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 53 LAN stage 2 | opus-5-6 | 98,232 | 7,402,872 | $4.86 | 29 min |

## Ticket 55

**Bot tactics: roles, vantage points and team spread** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/55)

*Written up after the owner saw bots gather in one place. Measured first, then given roles and vantage points. Snipers still do not climb to the best spots, which is #58.*

The owner's prompts:

- [Prompt 182](session-1-2026-12-30.md#prompt-182) · had it written up: “I approve 44 as it stands and yes write up a gh issue for the new bot tactics and begin working on it in …”

Steps, by prompt: written up [182](session-1-2026-12-30.md#prompt-182) · work started [182](session-1-2026-12-30.md#prompt-182) · merge run [185](session-1-2026-12-30.md#prompt-185).

Also mentioned: [183](session-1-2026-12-30.md#prompt-183), [184](session-1-2026-12-30.md#prompt-184), [185](session-1-2026-12-30.md#prompt-185), [186](session-1-2026-12-30.md#prompt-186), [197](session-1-2026-12-30-2.md#prompt-197).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 55 bot tactics | opus-5-6 | 98,797 | 10,415,951 | $7.47 | 1 h 06 min |

## Ticket 58

**Bots platform their way to higher vantage points** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/58)

The owner's prompts:

- [Prompt 185](session-1-2026-12-30.md#prompt-185) · had it written up: “Everything is super fun! Ship it! But write up a gh issue for later to address snipers not going for high …”

Steps, by prompt: written up [185](session-1-2026-12-30.md#prompt-185).

Also mentioned: [231](session-1-2026-12-31.md#prompt-231), [253](session-1-2026-12-31-2.md#prompt-253).

## Ticket 59

**LAN multiplayer, stage 3: bots fill the seats** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/59)

*Bots hold every seat that no person has. Somebody who joins takes a bot's place, and a bot takes it back when they leave.*

The owner's prompts:

- [Prompt 185](session-1-2026-12-30.md#prompt-185) · had it written up: “Everything is super fun! Ship it! But write up a gh issue for later to address snipers not going for high …”
- [Prompt 186](session-1-2026-12-30.md#prompt-186) · work on it began: “Should we build a server browser too? That way anyone on LAN can turn on a server and my friends can easily …”
- [Prompt 189](session-1-2026-12-30.md#prompt-189) · approved, merged or closed it: “I approve 59”
- [Prompt 191](session-1-2026-12-30.md#prompt-191) · passed on to its subagent: “Keep me well informed of what game changes are happening to improve battery performance. Since now that I …”

Steps, by prompt: written up [185](session-1-2026-12-30.md#prompt-185) · work started [186](session-1-2026-12-30.md#prompt-186) · merge run [189](session-1-2026-12-30.md#prompt-189), [191](session-1-2026-12-30.md#prompt-191).

Also mentioned: [187](session-1-2026-12-30.md#prompt-187), [188](session-1-2026-12-30.md#prompt-188), [197](session-1-2026-12-30-2.md#prompt-197).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 59 LAN stage 3 | opus-5-6 | 95,991 | 12,003,158 | $7.55 | 57 min |

## Ticket 60

**LAN server browser: hosts on the network show up in JOIN** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/60)

*The owner's idea, so that friends on the same network do not have to type an address. Its merge stopped once on one of the chance-dependent tests of #63.*

The owner's prompts:

- [Prompt 186](session-1-2026-12-30.md#prompt-186) · had it written up: “Should we build a server browser too? That way anyone on LAN can turn on a server and my friends can easily …”
- [Prompt 188](session-1-2026-12-30.md#prompt-188) · approved, merged or closed it: “I approve #60 for merge, and open the ticket for the flaky bot tests but do not start it yet. Check the …”

Steps, by prompt: written up [186](session-1-2026-12-30.md#prompt-186) · work started [186](session-1-2026-12-30.md#prompt-186) · merge run [188](session-1-2026-12-30.md#prompt-188), [189](session-1-2026-12-30.md#prompt-189).

Also mentioned: [189](session-1-2026-12-30.md#prompt-189), [191](session-1-2026-12-30.md#prompt-191), [197](session-1-2026-12-30-2.md#prompt-197).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 60 LAN server browser | sonnet-5-6 | 47,133 | 3,666,137 | $1.23 | 24 min |

## Ticket 63

**Make the chance-dependent bot tests robust** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/63)

*These tests failed now and then and stopped the merges of #60 and #65 before the owner had them dealt with.*

The owner's prompts:

- [Prompt 188](session-1-2026-12-30.md#prompt-188) · had it written up: “I approve #60 for merge, and open the ticket for the flaky bot tests but do not start it yet. Check the …”
- [Prompt 195](session-1-2026-12-30-2.md#prompt-195) · work on it began: “Mannnn address this flakey test that continually wastes our time!”
- [Prompt 198](session-1-2026-12-30-2.md#prompt-198) · approved, merged or closed it: “I approve 63. Merge but we don't need a release since it's tests only right? And what is stage 4 for …”
- [Prompt 199](session-1-2026-12-30-2.md#prompt-199) · approved, merged or closed it: “Yeah after 63 finishes, do stage 4 in parallel with what I'll tell you to do next. So I'm running the …”

Steps, by prompt: written up [188](session-1-2026-12-30.md#prompt-188) · work started [195](session-1-2026-12-30-2.md#prompt-195) · pull request [198](session-1-2026-12-30-2.md#prompt-198) · merge run [198](session-1-2026-12-30-2.md#prompt-198).

Also mentioned: [189](session-1-2026-12-30.md#prompt-189), [193](session-1-2026-12-30.md#prompt-193), [194](session-1-2026-12-30.md#prompt-194), [196](session-1-2026-12-30-2.md#prompt-196), [197](session-1-2026-12-30-2.md#prompt-197), [238](session-1-2026-12-31.md#prompt-238).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Fix flaky tests #63 | opus-5-6 | 39,462 | 9,897,499 | $12.52 | 1 h 23 min |

## Ticket 64

**Performance: cut the cost of a game tick (the laptop's limit is the processor)** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/64)

*The build-up of lag after a slow frame is fixed and a game step became about a quarter cheaper without changing play. The goal of a third of the cost was not reached. The owner had one item cut, a short cut in how bots move, because it changed game logic.*

The owner's prompts:

- [Prompt 188](session-1-2026-12-30.md#prompt-188) · had it written up: “I approve #60 for merge, and open the ticket for the flaky bot tests but do not start it yet. Check the …”
- [Prompt 190](session-1-2026-12-30.md#prompt-190) · passed on to its subagent: “I also uploaded the AC power laptop perf report”
- [Prompt 191](session-1-2026-12-30.md#prompt-191) · passed on to its subagent: “Keep me well informed of what game changes are happening to improve battery performance. Since now that I …”
- [Prompt 196](session-1-2026-12-30-2.md#prompt-196) · named it: “I feel like #64 of 9 is shortsighted. Cut it out. We will come back to game logic changes later since it does …”
- [Prompt 197](session-1-2026-12-30-2.md#prompt-197) · approved, merged or closed it: “I approve 64”

Steps, by prompt: written up [188](session-1-2026-12-30.md#prompt-188) · work started [188](session-1-2026-12-30.md#prompt-188) · merge run [197](session-1-2026-12-30-2.md#prompt-197).

Also mentioned: [192](session-1-2026-12-30.md#prompt-192), [193](session-1-2026-12-30.md#prompt-193), [195](session-1-2026-12-30-2.md#prompt-195), [199](session-1-2026-12-30-2.md#prompt-199).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 64 tick cost | opus-5-6 | 160,688 | 27,125,484 | $14.30 | 1 h 48 min |

## Ticket 65

**HOST A MATCH: a row to turn bots off** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/65)

*Accepted as built. Its merge needed a second run because of a chance-dependent test (#63).*

The owner's prompts:

- [Prompt 192](session-1-2026-12-30.md#prompt-192) · had it written up: “I also wanna be able to turn off bots too. Also can players choose which team to join from the menu?”
- [Prompt 194](session-1-2026-12-30.md#prompt-194) · approved, merged or closed it: “number 65 is approved. Also discuss row 9 of 64 with me more.”

Steps, by prompt: written up [192](session-1-2026-12-30.md#prompt-192) · work started [192](session-1-2026-12-30.md#prompt-192) · merge run [194](session-1-2026-12-30.md#prompt-194).

Also mentioned: [193](session-1-2026-12-30.md#prompt-193), [195](session-1-2026-12-30-2.md#prompt-195), [197](session-1-2026-12-30-2.md#prompt-197).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 65 bots off row | sonnet-5-6 | 20,915 | 2,455,599 | $0.84 | 14 min |

## Ticket 68

**Falling off map should not fall out of world** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/68)

*The street under the rooftops was drawn but not solid; it is now. The assistant's own network test failed twice on the busy machine and passed on a quieter one, without the failing check being captured the first times. The merge needed one comment line reconciled with #26.*

The owner's prompts:

- [Prompt 232](session-1-2026-12-31.md#prompt-232) · work on it began: “Start #68, #29, #26, #16 and #73 in parallel. Let's see if you can do five at once.”
- [Prompt 237](session-1-2026-12-31.md#prompt-237) · approved, merged or closed it: “I approve 68 too”

Steps, by prompt: pull request [237](session-1-2026-12-31.md#prompt-237) · merge run [238](session-1-2026-12-31.md#prompt-238), [241](session-1-2026-12-31.md#prompt-241).

Also mentioned: [231](session-1-2026-12-31.md#prompt-231), [233](session-1-2026-12-31.md#prompt-233), [234](session-1-2026-12-31.md#prompt-234), [235](session-1-2026-12-31.md#prompt-235), [238](session-1-2026-12-31.md#prompt-238), [239](session-1-2026-12-31.md#prompt-239), [240](session-1-2026-12-31.md#prompt-240), [241](session-1-2026-12-31.md#prompt-241), [246](session-1-2026-12-31.md#prompt-246), [249](session-1-2026-12-31-2.md#prompt-249).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 68 fall floor | sonnet-5-6 | 39,286 | 7,597,371 | $1.65 | 41 min |

## Ticket 70

**LAN multiplayer, stage 4: weapons on the map, drops and the hammer over the network** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/70)

*Weapon pads, drops and the hammer work over the network.*

The owner's prompts:

- [Prompt 198](session-1-2026-12-30-2.md#prompt-198) · had it written up: “I approve 63. Merge but we don't need a release since it's tests only right? And what is stage 4 for …”
- [Prompt 199](session-1-2026-12-30-2.md#prompt-199) · work on it began: “Yeah after 63 finishes, do stage 4 in parallel with what I'll tell you to do next. So I'm running the …”
- [Prompt 204](session-1-2026-12-30-2.md#prompt-204) · approved, merged or closed it: “I approve stage 4 of #70. Cut a release so I can properly test it across laptops. On performance: no to the …”

Steps, by prompt: written up [198](session-1-2026-12-30-2.md#prompt-198) · work started [199](session-1-2026-12-30-2.md#prompt-199) · pull request [204](session-1-2026-12-30-2.md#prompt-204) · merge run [204](session-1-2026-12-30-2.md#prompt-204).

Also mentioned: [201](session-1-2026-12-30-2.md#prompt-201), [202](session-1-2026-12-30-2.md#prompt-202), [203](session-1-2026-12-30-2.md#prompt-203), [209](session-1-2026-12-30-3.md#prompt-209).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| LAN stage 4 weapons (#70) | opus-5-6 | 86,784 | 7,052,446 | $4.71 | 25 min |

## Ticket 71

**Performance, round 2: research prior art first, then make 16 characters cheap** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/71)

*Started after the laptop was still too slow, this time with research first. A game step costs about half of what it did, much of it by moving code to C++. The target for the laptop on battery, 2 ms a step, was not reached: the last estimate was 3.3 ms and nobody had measured it at that point. The owner found the bots less sharp afterwards, which is #80.*

The owner's prompts:

- [Prompt 199](session-1-2026-12-30-2.md#prompt-199) · had it written up: “Yeah after 63 finishes, do stage 4 in parallel with what I'll tell you to do next. So I'm running the …”
- [Prompt 206](session-1-2026-12-30-2.md#prompt-206) · passed on to its subagent: “I installed it.”
- [Prompt 207](session-1-2026-12-30-2.md#prompt-207) · passed on to its subagent: “Hey let's kill the browser requirement for now. Remove it and the github pages stuff from the repo.”
- [Prompt 209](session-1-2026-12-30-3.md#prompt-209) · passed on to its subagent: “I missed a bunch of your convo turns since you started the current optimization implementation. Summarize for …”
- [Prompt 211](session-1-2026-12-31.md#prompt-211) · passed on to its subagent: “Movement feels right, make native\_mover the default”

Steps, by prompt: written up [199](session-1-2026-12-30-2.md#prompt-199) · work started [199](session-1-2026-12-30-2.md#prompt-199) · pull request [213](session-1-2026-12-31.md#prompt-213) · merge run [213](session-1-2026-12-31.md#prompt-213).

Also mentioned: [203](session-1-2026-12-30-2.md#prompt-203), [204](session-1-2026-12-30-2.md#prompt-204), [212](session-1-2026-12-31.md#prompt-212), [214](session-1-2026-12-31.md#prompt-214), [227](session-1-2026-12-31.md#prompt-227).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Research: Godot internals and C++ | opus-5-6 | 38,668 | 4,207,457 | $3.61 | 9 min |
| Research: GoldSrc/Source 1 era | opus-5-6 | 35,181 | 4,036,320 | $3.02 | 12 min |
| Profile tick per function (#71) | opus-5-6 | 74,278 | 12,679,430 | $5.66 | 37 min |
| Research: Source 2 and modern shooters | opus-5-6 | 33,579 | 3,053,313 | $2.54 | 10 min |
| Research: crowds, data-oriented, Blow | opus-5-6 | 58,669 | 6,908,473 | $5.89 | 27 min |
| GDExtension toolchain (#71 native) | opus-5-6 | 72,722 | 10,375,548 | $5.86 | 1 h 09 min |
| Perf stages 1-2 (#71) | opus-5-6 | 144,101 | 21,904,332 | $12.34 | 1 h 41 min |
| Perf stage 3: bots on timers (#71) | opus-5-6 | 165,342 | 25,188,485 | $18.16 | 3 h 01 min |
| Perf stage 4: C++ mover (#71) | opus-5-6 | 173,214 | 19,251,852 | $12.44 | 1 h 45 min |
| Perf stage 5: remaining script to C++ (#71) | opus-5-6 | 137,876 | 18,438,470 | $11.36 | 1 h 41 min |
| **Together** |  | **933,630** | **126,043,680** | **$80.87** | **10 h 53 min** |

## Ticket 72

**Add Grenades** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/72)

Also mentioned: [231](session-1-2026-12-31.md#prompt-231), [253](session-1-2026-12-31-2.md#prompt-253).

## Ticket 73

**Running animation** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/73)

*The first version carried every weapon in one hand while sprinting. The owner played it and asked for a two-handed carry for long guns and the hammer, which the agent then built. The assistant's own check ran once on the half-changed branch and failed for that reason only.*

The owner's prompts:

- [Prompt 232](session-1-2026-12-31.md#prompt-232) · work on it began: “Start #68, #29, #26, #16 and #73 in parallel. Let's see if you can do five at once.”
- [Prompt 240](session-1-2026-12-31.md#prompt-240) · approved, merged or closed it: “I approve 73”
- [Prompt 241](session-1-2026-12-31.md#prompt-241) · passed on to its subagent: “Hmm on two handed weapons they should hold it two handed rifle sprint style actually when they sprint. same …”
- [Prompt 244](session-1-2026-12-31.md#prompt-244) · approved, merged or closed it: “I approve 73”

Steps, by prompt: pull request [240](session-1-2026-12-31.md#prompt-240), [244](session-1-2026-12-31.md#prompt-244) · merge run [246](session-1-2026-12-31.md#prompt-246).

Also mentioned: [231](session-1-2026-12-31.md#prompt-231), [233](session-1-2026-12-31.md#prompt-233), [234](session-1-2026-12-31.md#prompt-234), [235](session-1-2026-12-31.md#prompt-235), [238](session-1-2026-12-31.md#prompt-238), [239](session-1-2026-12-31.md#prompt-239), [242](session-1-2026-12-31.md#prompt-242), [243](session-1-2026-12-31.md#prompt-243), [245](session-1-2026-12-31.md#prompt-245), [246](session-1-2026-12-31.md#prompt-246), [249](session-1-2026-12-31-2.md#prompt-249).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 73 sprint animation | opus-5-6 | 106,781 | 19,514,921 | $17.84 | 2 h 29 min |

## Ticket 75

**Vehicles** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/75)

Also mentioned: [231](session-1-2026-12-31.md#prompt-231), [253](session-1-2026-12-31-2.md#prompt-253).

## Ticket 76

**Drop the browser build and GitHub Pages for now** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/76)

*The owner dropped the browser version for the time being.*

The owner's prompts:

- [Prompt 207](session-1-2026-12-30-2.md#prompt-207) · had it written up: “Hey let's kill the browser requirement for now. Remove it and the github pages stuff from the repo.”

Steps, by prompt: written up [207](session-1-2026-12-30-2.md#prompt-207) · pull request [207](session-1-2026-12-30-2.md#prompt-207) · merge run [207](session-1-2026-12-30-2.md#prompt-207).

Also mentioned: [209](session-1-2026-12-30-3.md#prompt-209).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Remove web build (#76) | sonnet-5-6 | 20,368 | 2,074,429 | $0.75 | 15 min |

## Ticket 79

**Performance, round 3: map collision from convex blocks, and the body's shape** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/79)

*Not built. The research phase showed the ticket's premise was out of date: since the C++ mover, collision questions are about 17 % of a tick, so both levers together would have saved an estimated 8 to 14 %. The owner closed it and asked for instrumentation instead (#96). The write-up and measuring tools were merged for readers; a trial C++ class was left out, so some of its figures cannot be reproduced from the repo.*

The owner's prompts:

- [Prompt 214](session-1-2026-12-31.md#prompt-214) · had it written up: “Also write up another ticket about bot intelligence since we definitely noticed it dropped after these …”
- [Prompt 245](session-1-2026-12-31.md#prompt-245) · approved, merged or closed it: “Cut a release once all three are merged. Then begin #79.”
- [Prompt 246](session-1-2026-12-31.md#prompt-246) · work on it began: “You could probably start #79's research phase now though.”
- [Prompt 247](session-1-2026-12-31.md#prompt-247) · approved, merged or closed it: “Ok it sounds like #79 we should actually close since it won't gain us anything. Then we should have a new gh …”
- [Prompt 252](session-1-2026-12-31-2.md#prompt-252) · started it: “#79: yes make it so. LAN timing: yes. #96: go all the way from the start actually and then we'll start …”

Steps, by prompt: written up [214](session-1-2026-12-31.md#prompt-214) · work started [246](session-1-2026-12-31.md#prompt-246) · pull request [252](session-1-2026-12-31-2.md#prompt-252) · merge run [252](session-1-2026-12-31-2.md#prompt-252) · closed by hand [247](session-1-2026-12-31.md#prompt-247).

Also mentioned: [227](session-1-2026-12-31.md#prompt-227), [231](session-1-2026-12-31.md#prompt-231), [248](session-1-2026-12-31.md#prompt-248), [249](session-1-2026-12-31-2.md#prompt-249), [251](session-1-2026-12-31-2.md#prompt-251), [253](session-1-2026-12-31-2.md#prompt-253).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 79 research phase | opus-5-6 | 103,946 | 10,612,816 | $8.63 | 43 min |

## Ticket 80

**Bots seem less sharp since the performance work: find out why** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/80)

The owner's prompts:

- [Prompt 214](session-1-2026-12-31.md#prompt-214) · had it written up: “Also write up another ticket about bot intelligence since we definitely noticed it dropped after these …”

Steps, by prompt: written up [214](session-1-2026-12-31.md#prompt-214).

Also mentioned: [231](session-1-2026-12-31.md#prompt-231), [253](session-1-2026-12-31-2.md#prompt-253), [273](session-1-2026-12-31-2.md#prompt-273).

## Ticket 81

**Ledger: readable in the browser, an index by ticket, and tokens per subagent** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/81)

*Built by one agent in one go and merged as built. The check that every prompt of the old single-file ledger is in the new parts word for word found none missing.*

The owner's prompts:

- [Prompt 224](session-1-2026-12-31.md#prompt-224) · had it written up: “Do 1 and 2. Also are we reporting a token breakdown amongst the subagents we're using? That's super useful …”

Steps, by prompt: written up [224](session-1-2026-12-31.md#prompt-224) · pull request [228](session-1-2026-12-31.md#prompt-228) · merge run [228](session-1-2026-12-31.md#prompt-228).

Also mentioned: [225](session-1-2026-12-31.md#prompt-225), [227](session-1-2026-12-31.md#prompt-227), [228](session-1-2026-12-31.md#prompt-228).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ledger split and indexes (#81) | opus-5-6 | 88,875 | 5,756,282 | $6.02 | 34 min |

## Ticket 82

**An FPS counter in the top left corner, switched on from the settings page** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/82)

*Asked for on the spot while reading laptop results, built by one agent and merged as built. The settings page needed tighter row spacing to fit the new row at 720 lines.*

The owner's prompts:

- [Prompt 225](session-1-2026-12-31.md#prompt-225) · had it written up: “Shoot we SERIOUSLY need an fps counter in the top left corner of the game that I can turn on if I want”

Steps, by prompt: written up [225](session-1-2026-12-31.md#prompt-225) · pull request [228](session-1-2026-12-31.md#prompt-228) · merge run [228](session-1-2026-12-31.md#prompt-228).

Also mentioned: [227](session-1-2026-12-31.md#prompt-227), [228](session-1-2026-12-31.md#prompt-228).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| FPS counter setting (#82) | sonnet-5-6 | 28,376 | 2,713,399 | $0.97 | 16 min |

## Ticket 83

**Shotgun** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/83)

*The shotgun as a pad weapon, built to the design agreed in the issue. The agent's own table shows it missing the design at 20 m and beyond (3 to 8 shots where about three were wanted) and a strict one-shot range; merged anyway on the owner's word to judge it in a full match with friends, and the issue was reopened as pending review. At the merge the warm-up check from ticket 105 caught that the new weapon was not on its list, which is what that check is for; the push then timed out once on the network.*

The owner's prompts:

- [Prompt 256](session-1-2026-12-31-2.md#prompt-256) · had it written up: “Write up the ticket for doing your A and B suggestions for the SMG. And then I agree on your design for the …”
- [Prompt 270](session-1-2026-12-31-2.md#prompt-270) · work on it began: “When 96 is done go ahead and do a dev build release with it. Then give me the instructions to run automated …”

Steps, by prompt: written up [256](session-1-2026-12-31-2.md#prompt-256) · pull request [278](session-1-2027-01-01.md#prompt-278) · merge run [278](session-1-2027-01-01.md#prompt-278).

Also mentioned: [231](session-1-2026-12-31.md#prompt-231), [253](session-1-2026-12-31-2.md#prompt-253), [257](session-1-2026-12-31-2.md#prompt-257), [259](session-1-2026-12-31-2.md#prompt-259), [260](session-1-2026-12-31-2.md#prompt-260), [263](session-1-2026-12-31-2.md#prompt-263), [264](session-1-2026-12-31-2.md#prompt-264), [265](session-1-2026-12-31-2.md#prompt-265), [273](session-1-2026-12-31-2.md#prompt-273), [276](session-1-2027-01-01.md#prompt-276), [277](session-1-2027-01-01.md#prompt-277), [278](session-1-2027-01-01.md#prompt-278).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 83 shotgun | opus-5-6 | 140,349 | 26,564,634 | $13.09 | 2 h 11 min |

## Ticket 86

**Hosting over the internet: a button that asks the router to open the port (UPnP)** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/86)

The owner's prompts:

- [Prompt 234](session-1-2026-12-31.md#prompt-234) · had it written up: “Do all parts of #9 except the router button. Write that up as a separate gh issue and defer working on it for …”

Steps, by prompt: written up [234](session-1-2026-12-31.md#prompt-234).

Also mentioned: [239](session-1-2026-12-31.md#prompt-239), [241](session-1-2026-12-31.md#prompt-241), [243](session-1-2026-12-31.md#prompt-243), [246](session-1-2026-12-31.md#prompt-246), [253](session-1-2026-12-31-2.md#prompt-253).

## Ticket 96

**Observability: instrument the game so performance hot spots are measured, not guessed** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/96)

*Started as a prior-art check of what the shooters of around 2000 did, which corrected the assistant's first list (coarse zones first, a line for unnamed time, the same match every time, switch a thing off and look). The first build made every match about 1.5 to 3 % slower by default, so the assistant sent it back. The owner then set the design: recording fired off to a helper thread, zones as macros, and two builds, a normal one with nothing in it and a dev one that measures. Coarse measuring still costs 0.9 % and the detailed levels about 8 %, both over the targets, in the dev build only. An early test run by the agent touched the owner's real game user folder for a few seconds. Drawing and graphics-card timing could not be checked before the merge because the desktop was locked.*

The owner's prompts:

- [Prompt 247](session-1-2026-12-31.md#prompt-247) · had it written up: “Ok it sounds like #79 we should actually close since it won't gain us anything. Then we should have a new gh …”
- [Prompt 248](session-1-2026-12-31.md#prompt-248) · work on it began: “I want you to actually start #96 as a prior art check what 2000s shooters did for performance metrics before …”
- [Prompt 252](session-1-2026-12-31-2.md#prompt-252) · started it: “#79: yes make it so. LAN timing: yes. #96: go all the way from the start actually and then we'll start …”
- [Prompt 264](session-1-2026-12-31-2.md#prompt-264) · approved, merged or closed it: “Queue up those three to begin once you finish 96. I approve you, Fable, to review and merge and release 96 on …”
- [Prompt 265](session-1-2026-12-31-2.md#prompt-265) · passed on to its subagent: “Weapon tickets should all be in parallel. Why would they be one at a time??”
- [Prompt 266](session-1-2026-12-31-2.md#prompt-266) · passed on to its subagent: “Can't literally ALL of the performance metrics code be async fired off to other cores so we don't take a …”
- [Prompt 267](session-1-2026-12-31-2.md#prompt-267) · passed on to its subagent: “Also for true off can't you use C++ macro system for this? I know it ain't lisp but that would let you …”
- [Prompt 268](session-1-2026-12-31-2.md#prompt-268) · passed on to its subagent: “We can literally just choose to release debug builds with this on. It's fine for us to do it python style …”

Steps, by prompt: written up [247](session-1-2026-12-31.md#prompt-247) · work started [248](session-1-2026-12-31.md#prompt-248) · pull request [270](session-1-2026-12-31-2.md#prompt-270) · merge run [270](session-1-2026-12-31-2.md#prompt-270).

Also mentioned: [249](session-1-2026-12-31-2.md#prompt-249), [250](session-1-2026-12-31-2.md#prompt-250), [251](session-1-2026-12-31-2.md#prompt-251), [253](session-1-2026-12-31-2.md#prompt-253), [256](session-1-2026-12-31-2.md#prompt-256), [260](session-1-2026-12-31-2.md#prompt-260), [263](session-1-2026-12-31-2.md#prompt-263), [270](session-1-2026-12-31-2.md#prompt-270), [271](session-1-2026-12-31-2.md#prompt-271), [273](session-1-2026-12-31-2.md#prompt-273), [277](session-1-2027-01-01.md#prompt-277).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 96 prior art research | opus-5-6 | 46,725 | 3,770,123 | $3.66 | 10 min |
| Ticket 96 build observability | opus-5-6 | 533,385 | 59,523,772 | $36.54 | 4 h 08 min |
| **Together** |  | **580,110** | **63,293,895** | **$40.20** | **4 h 18 min** |

## Ticket 97

**LAN test: checks that fail by timing when the machine is busy** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/97)

The owner's prompts:

- [Prompt 252](session-1-2026-12-31-2.md#prompt-252) · had it written up: “#79: yes make it so. LAN timing: yes. #96: go all the way from the start actually and then we'll start …”

Steps, by prompt: written up [252](session-1-2026-12-31-2.md#prompt-252).

Also mentioned: [253](session-1-2026-12-31-2.md#prompt-253), [273](session-1-2026-12-31-2.md#prompt-273).

## Ticket 99

**SMG: less damage at long range, and spraying while aimed no longer stays tight** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/99)

*The SMG nerf the owner asked for: damage now falls off from 15 m to 40 m down to 40 %, and shots built up while spraying stay wider in the sights. One agent, no corrections; the main session re-ran the tests and looked at the recipe in a short windowed run before handing it over. The main session had first told the owner a full magazine reaches the spread limit, which was wrong (it builds up 2.8 of 3.2 degrees).*

The owner's prompts:

- [Prompt 256](session-1-2026-12-31-2.md#prompt-256) · had it written up: “Write up the ticket for doing your A and B suggestions for the SMG. And then I agree on your design for the …”
- [Prompt 270](session-1-2026-12-31-2.md#prompt-270) · work on it began: “When 96 is done go ahead and do a dev build release with it. Then give me the instructions to run automated …”
- [Prompt 274](session-1-2027-01-01.md#prompt-274) · approved, merged or closed it: “I approve 99”

Steps, by prompt: written up [256](session-1-2026-12-31-2.md#prompt-256) · work started [270](session-1-2026-12-31-2.md#prompt-270) · pull request [276](session-1-2027-01-01.md#prompt-276) · merge run [276](session-1-2027-01-01.md#prompt-276).

Also mentioned: [260](session-1-2026-12-31-2.md#prompt-260), [263](session-1-2026-12-31-2.md#prompt-263), [264](session-1-2026-12-31-2.md#prompt-264), [265](session-1-2026-12-31-2.md#prompt-265), [273](session-1-2026-12-31-2.md#prompt-273), [275](session-1-2027-01-01.md#prompt-275), [276](session-1-2027-01-01.md#prompt-276), [277](session-1-2027-01-01.md#prompt-277).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 99 SMG balance | opus-5-6 | 35,378 | 5,035,305 | $3.79 | 39 min |

## Ticket 100

**Shock Hammer: a real power weapon: faster swing, faster recovery, wider arc, and a lunge** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/100)

*The hammer as a power weapon: faster swing and blow, wider arc, and a lunge only when aimed at an enemy. One agent; its performance runs wrote four reports into the owner's real game folder, which it moved out again. Merged on the owner's word to try it in a full match with friends, so the issue was reopened as pending review. Conflicted with the SMG ticket in four files; both sides kept.*

The owner's prompts:

- [Prompt 260](session-1-2026-12-31-2.md#prompt-260) · had it written up: “Hammer is supposed to be a POWER WEAPON. It's there to wipe out crowds and be strictly superior to the …”
- [Prompt 270](session-1-2026-12-31-2.md#prompt-270) · work on it began: “When 96 is done go ahead and do a dev build release with it. Then give me the instructions to run automated …”

Steps, by prompt: written up [260](session-1-2026-12-31-2.md#prompt-260) · pull request [278](session-1-2027-01-01.md#prompt-278) · merge run [278](session-1-2027-01-01.md#prompt-278).

Also mentioned: [261](session-1-2026-12-31-2.md#prompt-261), [262](session-1-2026-12-31-2.md#prompt-262), [263](session-1-2026-12-31-2.md#prompt-263), [264](session-1-2026-12-31-2.md#prompt-264), [265](session-1-2026-12-31-2.md#prompt-265), [273](session-1-2026-12-31-2.md#prompt-273), [276](session-1-2027-01-01.md#prompt-276), [277](session-1-2027-01-01.md#prompt-277), [278](session-1-2027-01-01.md#prompt-278).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 100 hammer power weapon | opus-5-6 | 92,172 | 10,255,639 | $9.05 | 1 h 12 min |

## Ticket 103

**Releases built on this machine in a container, for quick Linux and Windows drops** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/103)

*The owner asked whether building releases on this machine would be faster; the assistant first proposed path remapping plus a scan, and the owner pointed at the obvious answer, a container. One agent built the script: four zips in about 70 seconds without the tests, 15 minutes with them, matching the workflow's zips apart from ids and the version. First used for real for the release after this merge.*

The owner's prompts:

- [Prompt 273](session-1-2026-12-31-2.md#prompt-273) · had it written up: “What? No? Podman. Come on...”

Steps, by prompt: written up [273](session-1-2026-12-31-2.md#prompt-273) · pull request [278](session-1-2027-01-01.md#prompt-278) · merge run [278](session-1-2027-01-01.md#prompt-278).

Also mentioned: [275](session-1-2027-01-01.md#prompt-275), [276](session-1-2027-01-01.md#prompt-276), [277](session-1-2027-01-01.md#prompt-277), [278](session-1-2027-01-01.md#prompt-278).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 103 local container release | opus-5-6 | 42,224 | 3,189,875 | $3.31 | 41 min |

## Ticket 105

**Hitches: the freeze on a match's first tick, and on a weapon's first shot** · closed · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/105)

*Came out of the first laptop reports with the dev build. The 1.6 s freeze on the first tick turned out to exist only in seeded measuring runs, never in a played match; it was fixed anyway. For the first-shot freeze a warm-up draws everything once before the match; nobody could measure its effect before the merge, because headless runs draw nothing and the desktop session was locked both times the main session tried. The same laptop reports then showed that the laptop's power profile, not the game, was what held it at 50 fps.*

The owner's prompts:

- [Prompt 277](session-1-2027-01-01.md#prompt-277) · had it written up: “Yes write up the hitch fixes and start working on it. Then give me the exact commands to run to test out your …”

Steps, by prompt: written up [277](session-1-2027-01-01.md#prompt-277) · work started [277](session-1-2027-01-01.md#prompt-277) · pull request [278](session-1-2027-01-01.md#prompt-278) · merge run [278](session-1-2027-01-01.md#prompt-278).

Also mentioned: [278](session-1-2027-01-01.md#prompt-278).

| Subagent | Model | Output tokens | All tokens | Est. cost | Time |
|---|---|---:|---:|---:|---:|
| Ticket 105 hitch fixes | opus-5-6 | 69,727 | 13,000,955 | $10.07 | 1 h 11 min |

## Ticket 106

**Tell the player when a power-saving profile is what makes the game choppy** · open · [issue on GitHub](https://github.com/soniccyclone/neon-arena/issues/106)

Also mentioned: [278](session-1-2027-01-01.md#prompt-278).

## By cost

Subagents only, dearest first.

| Ticket | Title | Subagents | All tokens | Est. cost |
|---|---|---:|---:|---:|
| [71](#ticket-71) | Performance, round 2: research prior art first, then make 16 characters cheap | 10 | 126,043,680 | $80.87 |
| [96](#ticket-96) | Observability: instrument the game so performance hot spots are measured, not guessed | 2 | 63,293,895 | $40.20 |
| [19](#ticket-19) | Bolt-action rifle: an iron-sighted precision primary pickup | 1 | 37,871,479 | $33.17 |
| [73](#ticket-73) | Running animation | 1 | 19,514,921 | $17.84 |
| [64](#ticket-64) | Performance: cut the cost of a game tick (the laptop's limit is the processor) | 1 | 27,125,484 | $14.30 |
| [16](#ticket-16) | Players should drop health on kills | 1 | 13,262,759 | $13.92 |
| [9](#ticket-9) | Online multiplayer (peer-to-peer) | 2 | 16,338,757 | $13.87 |
| [83](#ticket-83) | Shotgun | 1 | 26,564,634 | $13.09 |
| [63](#ticket-63) | Make the chance-dependent bot tests robust | 1 | 9,897,499 | $12.52 |
| [10](#ticket-10) | Performance: run on very low-end hardware, with a deliberate GameCube-era look | 4 | 15,405,222 | $11.15 |
| [6](#ticket-6) | Dodge roll | 1 | 12,724,966 | $11.04 |
| [45](#ticket-45) | LAN multiplayer, stage 1: host, join, see each other move | 1 | 12,404,149 | $11.04 |
| [20](#ticket-20) | Sandbox map with debug tools and saved test recipes | 2 | 13,816,691 | $10.80 |
| [105](#ticket-105) | Hitches: the freeze on a match's first tick, and on a weapon's first shot | 1 | 13,000,955 | $10.07 |
| [4](#ticket-4) | Map pickups, with a sniper rifle as the first pickup weapon | 2 | 10,833,866 | $9.67 |
| [5](#ticket-5) | Shockwave hammer: heavy melee pickup with area knockback | 2 | 11,407,549 | $9.50 |
| [100](#ticket-100) | Shock Hammer: a real power weapon: faster swing, faster recovery, wider arc, and a lunge | 1 | 10,255,639 | $9.05 |
| [79](#ticket-79) | Performance, round 3: map collision from convex blocks, and the body's shape | 1 | 10,612,816 | $8.63 |
| [21](#ticket-21) | New map: rooftops of a 2000s metro city at night | 1 | 13,538,901 | $8.25 |
| [59](#ticket-59) | LAN multiplayer, stage 3: bots fill the seats | 1 | 12,003,158 | $7.55 |
| [55](#ticket-55) | Bot tactics: roles, vantage points and team spread | 1 | 10,415,951 | $7.47 |
| [22](#ticket-22) | Lighthouse map: open the edges so players can fall into the sea | 1 | 10,797,267 | $6.60 |
| [27](#ticket-27) | Controller support | 1 | 8,110,199 | $6.47 |
| [50](#ticket-50) | Performance report: match stats and hardware the owner can send back | 1 | 7,558,811 | $6.15 |
| [81](#ticket-81) | Ledger: readable in the browser, an index by ticket, and tokens per subagent | 1 | 5,756,282 | $6.02 |
| [23](#ticket-23) | Agent harness: build tickets in parallel, review each from its own playable preview | 1 | 9,015,881 | $5.46 |
| [26](#ticket-26) | Stop deleting power weapons once they are spent | 1 | 5,396,429 | $5.10 |
| [18](#ticket-18) | Heavy pistol: a high-damage sidearm pickup | 1 | 11,284,290 | $5.02 |
| [3](#ticket-3) | Iron sights (aim down sights) on all non-melee weapons | 1 | 5,143,495 | $4.99 |
| [53](#ticket-53) | LAN multiplayer, stage 2: shooting, death, respawn and score between players | 1 | 7,402,872 | $4.86 |
| [70](#ticket-70) | LAN multiplayer, stage 4: weapons on the map, drops and the hammer over the network | 1 | 7,052,446 | $4.71 |
| [24](#ticket-24) | Implement proper third person mode | 1 | 7,701,756 | $4.51 |
| [29](#ticket-29) | Let players rebind keys and pad buttons | 1 | 7,193,532 | $4.26 |
| [99](#ticket-99) | SMG: less damage at long range, and spraying while aimed no longer stays tight | 1 | 5,035,305 | $3.79 |
| [44](#ticket-44) | Rooftops: bots keep away from the roof edges, one death per fall | 1 | 4,373,940 | $3.40 |
| [103](#ticket-103) | Releases built on this machine in a container, for quick Linux and Windows drops | 1 | 3,189,875 | $3.31 |
| [8](#ticket-8) | Crouch slide out of a sprint | 1 | 4,530,492 | $3.29 |
| [33](#ticket-33) | Iron sights: remove the cut-out effect from the SMG, pistol and heavy pistol | 1 | 5,400,183 | $3.19 |
| [48](#ticket-48) | Hammer shockwave: the throw wins over the victim's movement | 1 | 2,675,524 | $2.06 |
| [17](#ticket-17) | Katana swing does not show in third person | 1 | 2,008,766 | $1.74 |
| [68](#ticket-68) | Falling off map should not fall out of world | 1 | 7,597,371 | $1.65 |
| [7](#ticket-7) | Stamina for sprinting | 1 | 1,173,799 | $1.52 |
| [49](#ticket-49) | A weapon you just dropped cannot be taken back at once | 1 | 2,066,488 | $1.40 |
| [60](#ticket-60) | LAN server browser: hosts on the network show up in JOIN | 1 | 3,666,137 | $1.23 |
| [82](#ticket-82) | An FPS counter in the top left corner, switched on from the settings page | 1 | 2,713,399 | $0.97 |
| [65](#ticket-65) | HOST A MATCH: a row to turn bots off | 1 | 2,455,599 | $0.84 |
| [32](#ticket-32) | Make shock hammer radius wider | 1 | 2,662,734 | $0.83 |
| [25](#ticket-25) | Increase pickup range | 1 | 1,615,290 | $0.81 |
| [76](#ticket-76) | Drop the browser build and GitHub Pages for now | 1 | 2,074,429 | $0.75 |
| [35](#ticket-35) | Make breaker sound stronger | 1 | 1,852,952 | $0.63 |
| [36](#ticket-36) | Put two breakers on lighthouse map near volt rifle spawners | 1 | 1,041,234 | $0.47 |
