# clutch

Four 16-step wheels for monome norns, grid and arc. Give one wheel a motor, link a second wheel to it, then turn either ring. The driver bends the whole rhythm. A follower slips between the beats and stays where you leave it.

![Clutch on norns. Four rotating wheels form two pairs at 96 BPM. The first and third wheels drive the others.](docs/clutch.gif)

Dots are hits. The hands show position. An underline marks a motor, and a line below two wheels shows a link. A negative rate means the wheel is turning backward.

## Install

Clutch includes its own four-voice percussion engine. Connect a **grid 256** or a **horizontal grid 128** and an **arc 4** on port 1 of each type.

In the [Maiden](https://monome.org/docs/norns/maiden/) command line, run

~~~text
;install https://github.com/ikeadrift/clutch
~~~

Wait for installation to finish, restart norns once so it finds the engine, then choose **SELECT → clutch**. For a manual install, put the whole folder at `dust/code/clutch/` with `clutch.lua` and `lib/` side by side.

## First two wheels

Clutch opens stopped. A fresh install has a few hits on each wheel.

1. **Start the bass.** Tap column **8** on the first gear row. Wheel 1 makes one turn in four beats.
2. **Add the second wheel.** Hold that same pad. While it’s down, tap column **4** on the second gear row. Release both. Wheel 2 runs backward twice as fast.
3. **Bend the pair.** Turn ring 1 against the motion, then let go. Both wheels ease back to speed.
4. **Move just one part.** Nudge ring 2. Its hits shift against the bass while the motor keeps time. Tap the first gear row’s **8** again to line them back up.

The first two gear rows are **3 and 7** on grid 256, **2 and 4** on grid 128. Count rows from the top and columns from the left.

## Grid 256

Each ring gets four rows. The bright pitch stripe ends each block.

![Grid 256 map. Rings one through four occupy rows 1–4, 5–8, 9–12 and 13–16. Each block contains steps, accents, gears and pitch.](docs/grid-256.png)

| Rows | Control | Gesture |
| --- | --- | --- |
| 1 · 5 · 9 · 13 | Steps | Tap to add or remove a hit. Hold a step to tune it. |
| 2 · 6 · 10 · 14 | Accents | Tap for a stronger hit. Hold one end of a range and tap the other to loop it. |
| 3 · 7 · 11 · 15 | Gears | Tap for speed. Hold across two gear rows to link wheels. |
| 4 · 8 · 12 · 16 | Pitch | Tap to transpose a wheel. The dark gap is its tuning. Each sounding pitch briefly lights up. |

**Tune one hit.** Hold row 1, column 7. Tap row 4, column 13, then release the step. Only step 7 goes up an octave. Hold it and tap pitch column 7 to remove its offset. Tuning an empty step adds a hit.

**Five against sixteen.** Light the first pad of the accent row if it’s dark. Hold it and tap column 5 on the same row. The five lit positions repeat over all 16 steps, counting rests too. Try 7 or 11. Hold 1 and tap 16 to restore the full row. Accents outside the loop are remembered.

**Mix the wheels.** Hold **K2** to turn the four accent rows into level bars. Tap column 1 to mute, 10 for 60%, or 16 for full level. Muted wheels still drive their partners.

## Grid 128

Each ring gets a step row and a gear row. Hold **K2** and tap a step to toggle its accent. Set wheel pitch and level in **PARAMETERS → EDIT**. The dedicated pitch and accent-loop gestures use the extra rows on the 256.

![Grid 128 map. Odd rows hold steps. Even rows hold gears. Each pair belongs to one ring.](docs/grid-128.png)

## Motors and gears

A motor sets the speed relative to the norns clock. A link sets how two wheels move relative to each other. The same columns do different things depending on whether your fingers are on one row or two.

![Grid 256 gestures. Hold 1 and tap 8 on row 3 for reverse. With wheel 1 at 1×, hold row 3 column 8 and tap row 7 column 4 to link wheel 2 at −2×.](docs/gears.png)

| Gesture | Result |
| --- | --- |
| Tap a speed | Run forward. A tap is shorter than 0.35 seconds. |
| Hold 1 and tap a speed on the **same row** | Run backward. The motor pad breathes gently. |
| Tap 1 alone | Stop the group and keep its links. |
| Repeat the same speed and direction | Clear the group’s timing offsets and sync to the clock. |
| Hold a gear without K2 | All gear rows light up. The brightest pads show the held gear and its partners. Release to leave them alone. |
| Hold a gear and tap another **wheel’s** gear | Link the wheels. Repeat the exact pair to unlink just those two. |
| K2 + quick gear tap | Remove every link from that wheel. |
| K2 + gear hold | Brake the group without breaking its links. |

**Try a second link.** With 1 driving 2 at 8:4, hold column 6 on wheel 1’s gear row and tap column 4 on wheel 3’s. Wheel 3 now turns backward three times for every two turns of wheel 1. Hold 8 or 6 to see the two pairs separately. If links share a pad, that pad shows all its partners.

Each link reverses direction. The first column divided by the second gives the speed multiplier from the first wheel to the second. If two motors meet, the first wheel held keeps its motor. Selecting a speed on a follower makes it the driver. Links can branch or form chains. A link that would close a circle is ignored.

### Column reference

Speeds are turns per four beats. Pitch values are semitones from the wheel’s base note. The four starting notes are D2, D3, A3 and F4.

| Column | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Speed | stop | ¼ | ⅓ | ½ | ⅔ | ¾ | ⅞ | 1 |
| Pitch | −12 | −10 | −9 | −7 | −5 | −2 | 0 | +2 |

| Column | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Speed | 9/8 | 5/4 | 4/3 | 3/2 | 5/3 | 7/4 | 15/8 | 2 |
| Pitch | +3 | +5 | +7 | +10 | +12 | +14 | +15 | +19 |

## Arc and norns

Each arc ring plays one wheel. Faster wheels strike harder. Hold **K2** to switch the rings to settings.

<img src="docs/arc.png" width="408" alt="Norns settings screen with ring 1 controlling BPM, 2 speed mode, 3 link pulse and 4 space.">

| Hold K2 and turn | Control |
| --- | --- |
| Ring 1 | BPM with the internal clock |
| Ring 2 | Free or clocked speed mode |
| Ring 3 | Matching pulses on linked pads |
| Ring 4 | Reverb amount |

**Free.** Flick an unpowered ring to set it spinning. E2 sets friction and E3 sets push. Zero friction lets a wheel coast indefinitely.

**Clocked.** Turn an unpowered ring to step through ratios, past zero into reverse. E2 selects a wheel. E3 takes over its speed from the motor. Grid motors work in either mode.

**E1** sets the overall level. **K3** stops all moving wheels. When stopped, K3 pushes the selected wheel. **K2 + K3** saves the session. Leaving the script also saves it. Patterns, tunings, links, accent ranges, levels and timing offsets return with the wheels stopped.

In **PARAMETERS → EDIT**, adjust **motor return ms** for a longer or shorter rebound. **Gear slip** determines when you can shift a follower independently. Choose **on** for any moving group, **motors only** for powered groups, or **off** to move the group together from any ring.
