# A first report from the new instruments (ticket #96)

Made with the first version of them. Reports since then also say which build it is (normal or dev) and what the helper thread took; without a dev build only the frame times and the settings are in them.

`-- --perf-run=60 --perf-label=desktop-headless` on the development desktop, without a window, debug build. Shortened: settings, memory, the longest frames and the course over time are left out.

What it shows:

1. A tick is 0.83 ms, and characters (0.31, of which moving 0.18) and bots (0.34) take nearly the same; the physics engine's own step is 0.09. 6.8 % of a tick and 3.7 % of a frame have no name. It was 49 % of a laptop tick.
2. Of the scripts of a frame the dearest is the part of `animation` without a name (0.10 of 0.15 ms), which can only be what the engine does for the animation trees: our scripts there have zones. Nothing is drawn here, so drawing, the driver and the graphics card are missing: they need a window.
3. The one long frame (740 ms, at 0.2 s) is the seeded match waiting for the chart of the ground before it lets the bots go, so that it goes the same way every time. A match somebody plays does not wait. (Since ticket #105 the wait is behind the loading screen, and this frame is gone.) Otherwise no tick was over 2.7 ms.

```
NEON ARENA PERFORMANCE REPORT   2026-12-31 13:54:46

SUMMARY
  frame rate               144.9 fps average, 117.9 fps 1 % low, 112.1 fps 0.1 % low
  limited by               nothing was drawn, so only the processor's share is real
  biggest cost             scripts and animation of the other characters, 0.3 ms a frame
  hitches                  none (frames over 50 ms after the first 5 s)
  catching up              2 frames (0.0 %) ran 3 or more ticks to make up for a late one, about 2 ms of work each time
  game speed               100 % of real time

MACHINE  (no models and no names: call it something with --perf-label=NAME)
  label                    desktop-headless
  system                   Linux
  processor                16 threads, 8 cores
  processor speed          governor powersave, preference balance_performance
  power source             no battery found
  renderer                 gl_compatibility, opengl3 version not available
  build                    debug
  game                     Neon Arena dev
  engine                   Godot 4.7.1 stable
  C++ part                 linux debug, works
  clock while playing      3.74 GHz on average (lowest 3.53, highest 4.93) on the core of the game, looked at 61 times

MATCH
  map                      arena (match, normal bots)
  characters               16, 14.8 alive on average, 15 bots, and a bot plays for the player
  measured                 61 s, 0 frames while paused left out, 0 frames without the focus
  dice                     seed 1
  fingerprint              f6ba35fa after 3840 ticks
  view                     third person 0 % of the time
  network                  none, played alone

WHERE THE TIME GOES  (ms per frame, processor)
                                            average      95%    worst   share
  scripts: player, HUD, effects                0.15     0.17     0.63      2%
  scripts: other characters, animation         0.26     0.42     1.17      4%
  skeleton poses, HUD drawing, timers          0.11     0.17     0.47      2%
  ticks: bot brains, player input              0.15     0.53     0.96      2%
  ticks: characters, weapons, pickups          0.17     0.57     1.87      2%
  ticks: physics engine, navigation            0.04     0.12     0.34      1%
  drawing, may include waiting             not available
    preparing the scene                    not available
    handing it to the graphics driver      not available
    the rest: driver, graphics card, screen not available
  waiting for the screen, input, sound         6.01     6.53     7.12     87%
  whole frame                                  6.90     8.03     9.60    100%
  graphics card, at the same time          not available

TICKS  (64 a second are due; a slow machine runs several per frame)
  all ticks, ms/frame      average 0.37   95% 1.12   worst 2.70
  one tick, ms             0.83 on average, 5.3 % of all time
  ticks in a frame         0: 55.8%   1: 44.1%   2: 0.0%   3: 0.0%   4 or more: 0.0%
  limit of 3 reached       2 times: what more was due then was let go, and the game ran slower for a moment
  navigation, ms           0.00, worst of each second on average

ZONES  (after the first 5 s; the dearest first, each with what is inside it)
  ms per tick (*) or per frame         average       95%       99%     worst    times   tick  frame
  frame                                 6.9000    7.9954    8.2575     9.603      1.0        100.0%
    outside                             6.0103    6.4225    6.6847     7.119      1.0         87.1%
      waiting                           5.9510    6.4225    6.6847     7.022      1.0         86.2%
      no name                           0.0594                                                 0.9%
    tick *                              0.8321    1.2124    1.5401     2.701      1.0 100.0%   5.3%
      world                             0.3497    0.6390    0.8684     1.722      1.0  42.0%   2.2%
        character                       0.3071    0.6717    0.8028     0.932     16.0  36.9%   2.0%
          move                          0.1840    0.4342    0.7045     0.851     14.6  22.1%   1.2%
          weapon                        0.0571    0.1925    0.3359     0.503     14.6   6.9%   0.4%
          state                         0.0318    0.0358    0.0604     0.065     30.6   3.8%   0.2%
          eye                           0.0101    0.0146    0.0169     0.023     16.0   1.2%   0.1%
          no name                       0.0241                                          2.9%   0.2%
        pickup                          0.0222    0.0563    0.0604     0.067     26.4   2.7%   0.1%
        sounds                          0.0161    0.0200    0.0261     0.049     16.0   1.9%   0.1%
        no name                         0.0043                                          0.5%   0.0%
      bots                              0.3431    0.6062    0.7373     0.954      1.0  41.2%   2.2%
        bot                             0.3485    0.6390    0.7373     0.899     16.0  41.9%   2.2%
          act                           0.1249    0.3523    0.4669     0.489     14.6  15.0%   0.8%
          decide                        0.0684    0.2417    0.3195     0.341      1.2   8.2%   0.4%
          sense                         0.0533    0.1352    0.1679     0.170      1.8   6.4%   0.3%
          steer                         0.0305    0.0481    0.0625     0.066     14.6   3.7%   0.2%
          aim                           0.0170    0.0292    0.0358     0.042     14.6   2.0%   0.1%
          state                         0.0170    0.0282    0.0563     0.072     32.3   2.0%   0.1%
          blade                         0.0088    0.0115    0.0189     0.026     11.6   1.1%   0.1%
          no name                       0.0286                                          3.4%   0.2%
      physics                           0.0904    0.1249    0.1761     0.334      1.0  10.9%   0.6%
        itself                          0.0902                                         10.8%   0.6%
      sound, sparks                     0.0396    0.1290    0.2089     0.550      1.0   4.8%   0.3%
        rules                           0.0050    0.0052    0.0058     0.375      1.0   0.6%   0.0%
        itself                          0.0347                                          4.2%   0.2%
      net                               0.0076    0.0090    0.0379     0.051      1.0   0.9%   0.0%
      navigation                        0.0016    0.0019    0.0024     0.011      1.0   0.2%   0.0%
      send                              0.0001    0.0002    0.0002     0.001      1.0   0.0%   0.0%
    animation                           0.1492    0.2703    0.3195     0.497      1.0          2.2%
      shadow                            0.0492    0.0676    0.0758     0.084     16.0          0.7%
      no name                           0.1001                                                 1.5%
    deferred                            0.1095    0.1843    0.2171     0.471      1.0          1.6%
      draw hud                          0.0512    0.1044    0.1516     0.208      3.6          0.7%
      legs                              0.0065    0.0151    0.0179     0.020      3.0          0.1%
      spine                             0.0033    0.0065    0.0084     0.013      2.1          0.0%
      no name                           0.0484                                                 0.7%
    avatars                             0.0728    0.1208    0.1597     0.903      1.0          1.1%
      avatar                            0.0755    0.1249    0.2171     0.352     16.0          1.1%
    player                              0.0579    0.0758    0.0922     0.170      1.0          0.8%
      view model                        0.0453    0.0604    0.0758     0.080      1.0          0.7%
      camera                            0.0114    0.0131    0.0210     0.043      1.0          0.2%
    effects                             0.0489    0.0625    0.0840     0.173      1.0          0.7%
      fx                                0.0223    0.0338    0.0399     0.055      1.0          0.3%
      spin                              0.0112    0.0146    0.0189     0.023     10.0          0.2%
      display                           0.0047    0.0055    0.0110     0.013      1.0          0.1%
      no name                           0.0106                                                 0.2%
    others                              0.0342    0.0543    0.0799     0.117      1.0          0.5%
      spin                              0.0259    0.0399    0.0481     0.067     16.4          0.4%
      no name                           0.0083                                                 0.1%
    hud                                 0.0313    0.0379    0.0461     0.120      1.0          0.5%
    measuring                           0.0167    0.0189    0.0379     0.475      1.0          0.2%
    no name                             0.0017                                                 0.0%
  (6 lines under 0.02 % of a frame left out; the .json has them)

  no name                  6.8 % of a tick and 3.7 % of a frame are in no zone
  looked at                zones in 211 of 3576 ticks and 477 of 8099 frames, the first two levels in all

COUNTS
                                              average     most   a second
  body moves (move_and_slide), per tick          0.48        3         31
  shape tests, per tick                         16.68       43       1067
  rays, per tick                                16.81       40       1076
  navigation questions, per tick                 8.51       16        545
  bots that decided, per tick                    1.12        5         72
  bots that looked round, per tick               1.83        4        117
  shots, per tick                                0.17        4         11
  sounds started, per tick                       0.53        8         34
  rays outside ticks, per frame                  3.90       14        565
  characters posed, per frame                    4.99       12        724
  objects of the engine made                                          117
  objects of the engine there are                6678   +916 since the start
  who asks the engine (per tick; by zone, by place in the code with the switch `queries`):
  body moves               world/character/move 0.43   world/character 0.05
  shape tests              world/character/move 15.00   bots/bot/act 1.55   world/character 0.11   bots/bot/steer 0.02
  rays                     world/character/move 10.71   bots/bot/sense 3.75   animation/shadow 3.69 a frame   bots/bot/act 1.69   bots/bot/steer 0.29   world/character/weapon 0.18   sound, sparks/rules 0.09   world/character 0.08
  navigation               bots/bot/act 8.47   bots/bot/decide 0.04

MEASURING  (what looking took, by the cost of an empty zone)
  levels on                coarse
  an empty zone takes      244 ns in a script, 39 ns in C++
  in a tick                22.3 zones and marks, 3.1 us, 0.38 % of a tick
  in the rest of a frame   15.2 zones and marks, 3.7 us
  adding it all up         16.7 us a frame, the zone `measuring`
  seen from outside        about 40 us a tick on the desktop it was made on, 120 with any closer level: more than these lines add up to

THE FIRST 5 SECONDS  (kept apart: shaders compile when something is first seen)
  start of the game        1.1 s to the first menu
  loading the match        0.1 s to the end of its first frame
  frames                   622, 124.4 fps, 1 over 33.3 ms, 1 over 50 ms
       at   frame  scripts  poses  ticks   draw  outside    gpu  ticks  calls  alive  just before, * = for the first time
        s      ms       ms     ms     ms     ms       ms     ms  count
      0.2   740.7      0.4    0.1  733.8    0.0      6.4      -      1      0     16  spawn, *smg in hand
      1.3     8.3      0.9    0.1    1.4    0.0      5.9      -      1      0     16  *heavy_pistol in hand
      3.3     8.2      0.4    0.1    1.0    0.0      6.7      -      1      0     16  -
      4.0     8.2      0.4    0.1    1.4    0.0      6.3      -      1      0     16  -
```
