# clutch

![Clutch on norns. Four rotors form two pairs at 96 BPM. The first and third rotors drive the others.](docs/clutch.gif)

Dots are notes. A long underline marks a motor. The short bar at the top of each link marks its parent. Follow the line to the other end to find its follower. Negative rates mean the rotor is spinning backwards.

## Install

Clutch includes its own four-voice percussion engine. Connect a **grid 256** or a **grid 128** and an **arc 4** on port 1 of each divice type.

In the [Maiden](https://monome.org/docs/norns/maiden/) command line, run

~~~text
;install https://github.com/ikeadrift/clutch
~~~

Wait for installation to finish, restart norns once so it finds the engine, then choose **SELECT → clutch**. For a manual install, put the whole folder at `dust/code/clutch/` with `clutch.lua` and `lib/` side by side.

## First two rotors

Clutch opens stopped. A fresh install has a few hits on each rotor.

**Start empty.** In **PARAMETERS → EDIT**, select **new pattern**. Press K3, then press K3 again within four seconds to confirm. Wait four seconds or leave the menu to cancel. This stops all rotors, releases MIDI notes and clears hits, accents, tunings, links, directions and timing offsets. Levels, MIDI routing, tempo and sound settings stay put. There is no undo.

1. **Start the bass.** Tap column **8** on the first gear row. Rotor 1 makes one turn in four beats.
2. **Add the second rotor.** Hold that same pad. While it’s down, tap column **4** on the second gear row. Release both. Rotor 2 runs twice as fast. Each rotor keeps its own direction.
3. **Bend the pair.** Turn ring 1 against the motion, then let go. Both rotors ease back to speed.
4. **Move just one part.** Nudge ring 2. Its hits shift against the bass while the motor keeps time. Tap the first gear row’s **8** again to line them back up.

The first two gear rows are **3 and 7** on grid 256, **2 and 4** on grid 128. Count rows from the top and columns from the left.

## Grid 256

Each ring gets four rows. The bright pitch stripe ends each block.

[Print the one-page grid 256 guide](docs/clutch.pdf)

![Grid 256 map. Rings one through four occupy rows 1–4, 5–8, 9–12 and 13–16. Each block contains steps, accents, gears and pitch.](docs/grid-256.png)

| Rows | Control | Gesture |
| --- | --- | --- |
| 1 · 5 · 9 · 13 | Steps | Tap to add or remove a hit. Hold a step to tune it. |
| 2 · 6 · 10 · 14 | Accents | Tap for a stronger hit. Hold one end of a range and tap the other to loop it. |
| 3 · 7 · 11 · 15 | Gears | Tap for speed. Hold across rows to link. Hold a gear and turn its ring to set direction. |
| 4 · 8 · 12 · 16 | Pitch | Tap to transpose a rotor. The dark gap is its tuning. Each sounding pitch briefly lights up. |

**Tune one hit.** Hold row 1, column 7. Tap row 4, column 13, then release the step. Only step 7 goes up an octave. Hold it and tap pitch column 7 to remove its offset. Tuning an empty step adds a hit.

**Five against sixteen.** Light the first pad of the accent row if it’s dark. Hold it and tap column 5 on the same row. The five lit positions repeat over all 16 steps, counting rests too. Try 7 or 11. Hold 1 and tap 16 to restore the full row. Accents outside the loop are remembered.

**Mix the rotors.** Hold **K2** to turn the four accent rows into level bars. Tap column 1 to mute, 10 for 60%, or 16 for full level. Muted rotors still drive their partners.

## Grid 128

Each ring gets a step row and a gear row. Hold **K2** and tap a step to toggle its accent. Set rotor pitch and level in **PARAMETERS → EDIT**. The dedicated pitch and accent-loop gestures use the extra rows on the 256.

![Grid 128 map. Odd rows hold steps. Even rows hold gears. Each pair belongs to one ring.](docs/grid-128.png)

## Motors and gears

A motor sets the speed relative to the norns clock. A link sets how two rotors move relative to each other. The same columns do different things depending on whether your fingers are on one row or two.

![Grid 256 gestures. Hold 1 and tap 8 on row 3 for reverse. With rotor 1 at 1×, hold row 3 column 8 and tap row 7 column 4 to link a forward rotor 2 at 2×.](docs/gears.png)

| Gesture | Result |
| --- | --- |
| Tap a speed | Run at that speed in the rotor’s current direction. A tap is shorter than 0.35 seconds. |
| Hold any gear and turn its **matching arc ring** | Clockwise sets forward. Counterclockwise sets reverse. Only that rotor changes direction. |
| Hold 1 and tap a speed on the **same row** | Start a reverse motor. The motor pad breathes gently. |
| Tap 1 alone | Stop the group and keep its links. |
| Repeat the same speed and direction | Clear the group’s timing offsets and sync to the clock. |
| Hold a gear without K2 | The other rows dim. Look for the motor and the held gear’s partners. Release without tapping to keep the links. |
| Hold a gear and tap another **rotor’s** gear | Link the rotors. Repeat the exact pair to unlink just those two. |
| K2 + quick gear tap | Remove every link from that rotor. |
| K2 + gear hold | Brake the group without breaking its links. |

**Reverse a follower.** With 1 driving 2, hold any pad on row 7 (row 4 on a 128). Turn ring 2 counterclockwise, then release the pad. The playhead turns back where it is. Rotor 1 keeps the motor. Turn clockwise with the pad held to go forward again. A speed tap keeps the selected direction. You can also set each rotor in **PARAMETERS → EDIT → direction**.

**Try a second link.** With 1 driving 2 at 8:4, hold column 6 on rotor 1’s gear row and tap column 4 on rotor 3’s. Rotor 3 now turns three times for every two turns of rotor 1. Hold 8 or 6 to see the two pairs separately. If links share a pad, that pad shows all its partners.

**Which motor leads?** If both sides have motors, hold the side you want to keep first. Its motor drives the whole group. With only one motor, you can change the ratio from either end. Tap a speed on a follower to make it the new driver.

In a **1 → 2 → 3** chain, rotor 1 has the motor underline. Rotor 2 has a plain connector from 1 and a short bar on its link to 3. Start a motor on 3 and the bars switch ends.

**Try different ratios.** Start rotor 1 at column 8. Hold that pad and tap columns 4, 6 and 8 in turn on rotor 2’s gear row. Rotor 2 moves through 2×, 4/3× and 1× while rotor 1 keeps the motor. Repeat the same pair to unlink it. Release the first pad before tapping a new motor speed.

**Slip a branch.** If 1 drives 2 and 3, and 3 drives 4, turn ring 3 to shift 3 and 4 together. Rotors 1 and 2 keep time. With 4 running twice as fast, a one-step shift on 3 moves 4 by two steps. If their directions differ, the steps go opposite ways. Turn ring 4 to shift only 4. Turn ring 1 to bend all four.

Links change speed. Each rotor keeps its direction, even through a stop or a session reload. New rotors start forward. Divide the driving gear’s column by the other gear’s column to get the multiplier. At **10:2**, a **1×** motor stays at **1×** and its follower runs at **5×** or **−5×**, whichever direction you chose. Links can branch or form chains. Clutch ignores links that would close a circle.

At extreme ratios, a rotor can cross several notes in one timer tick. Clutch plays up to four of the latest hits from that turn and counts every step for timing and accents.

### Settle

Link two moving rotors to hear the follower ease into the new speed and line up with the driver. The motor keeps time. Only the steps you wrote make sound.

![Two motors at 1×. A 6 to 3 link brings rotor 2 up to 2×. The hands meet at the top on each turn of rotor 1.](docs/settle.gif)

1. Start with rotors 1 and 2 unlinked. Tap **column 8** on both gear rows, one at a time. Use rows **3 and 7** on grid 256, **2 and 4** on grid 128.
2. Hold **column 6** on the first gear row. Tap **column 3** on the second, then release both.
3. Watch the hands. Once rotor 2 reaches **2×**, they pass step 1 together on every turn of rotor 1. Try **6 and 4** for a 3:2 ratio. They meet at step 1 every two turns of rotor 1.

**PARAMETERS → EDIT → settle** scales the transition from **0.0× to 4.0×** in tenths. **0.0×** links instantly. Try **0.5×** for a quick catch, **1.0×** for the default or **2.0×** for a longer drift.

Clutch uses the gap between the starting and target speeds and the distance to the shared downbeat to work out how many beats it needs. The shift follows tempo changes while it’s happening. At **1.0×**, the move above from 1× to 2× takes **2.4 beats** at any tempo.

Linking a stopped rotor is always immediate. After the rotors settle, turn the follower by hand to shift its timing.

### Read the gear lights

Each powered group has one motor. In the example above, look at these three pads.

| Brightness | Pad | Role |
| --- | --- | --- |
| Brightest | First gear row, column 8 | Motor speed |
| Medium | First gear row, column 6 | Driver’s gear |
| Dim | Second gear row, column 3 | Follower’s gear |

If the motor and a link share one pad, it stays brightest. Hold a linked pad to isolate its partners. Turn on **link pulse** with **K2 + ring 3** to see partners pulse together at different brightnesses. When the group has no motor, its linked pads are equally bright with pulse off.

### Column reference

Speeds are turns per four beats. Pitch values are semitones from the rotor’s base note. The four starting notes are D2, D3, A3 and F4.

| Column | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Speed | stop | ¼ | ⅓ | ½ | ⅔ | ¾ | ⅞ | 1 |
| Pitch | −12 | −10 | −9 | −7 | −5 | −2 | 0 | +2 |

| Column | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Speed | 9/8 | 5/4 | 4/3 | 3/2 | 5/3 | 7/4 | 15/8 | 2 |
| Pitch | +3 | +5 | +7 | +10 | +12 | +14 | +15 | +19 |

## MIDI output

Connect a USB MIDI synth or interface. In **PARAMETERS → EDIT → MIDI output**, each number identifies a rotor. Set **1 port** to the connected device, then set **1 output** to **both** to hear the first rotor on norns and the synth together.

| Setting | What it does |
| --- | --- |
| Output | **internal** (default), **MIDI** or **both** |
| Port | Shows the device name or **offline**. Check port assignments in **SYSTEM → DEVICES → MIDI**. |
| Channel | 1–16. Each rotor starts on its own channel, 1 through 4. |
| Length | 10–2000 ms. Each note ends after this interval or at the next hit on that rotor, whichever comes first. The default is 100 ms. |

MIDI follows step pitch, rotor tuning and transpose. Accents, speed and rotor level shape velocity. Muting a rotor ends its note. If several hits land in one timer tick, that rotor sends the latest one. **K2 + K3** saves routing with the session.

## Arc and norns

Each arc ring plays one rotor. Faster rotors strike harder. Hold **K2** to switch the rings to settings.

<img src="docs/arc.png" width="408" alt="Norns settings screen with ring 1 controlling BPM, 2 speed mode, 3 link pulse and 4 space.">

| Hold K2 and turn | Control |
| --- | --- |
| Ring 1 | BPM with the internal clock |
| Ring 2 | Free or clocked speed mode |
| Ring 3 | Matching pulses on linked pads |
| Ring 4 | Reverb amount |

**Free.** Flick an unpowered ring to set it spinning. E2 sets friction and E3 sets push. Zero friction lets a rotor coast indefinitely.

**Clocked.** Turn an unpowered ring to step through ratios, past zero into reverse. E2 selects a rotor. E3 takes over its speed from the motor. Grid motors work in either mode.

**E1** sets the overall level. **K3** stops all moving rotors. When stopped, K3 pushes the selected rotor. **K2 + K3** saves the session. Leaving the script also saves it. Patterns, tunings, links, directions, accent ranges, levels and timing offsets return with the rotors stopped.

In **PARAMETERS → EDIT**, adjust **motor return ms** for a longer or shorter rebound. **Gear slip** determines when you can shift a follower and everything it drives. Choose **on** for any moving group, **motors only** for powered groups, or **off** to move the group together from any ring.
