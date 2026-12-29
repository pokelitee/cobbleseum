# Playtest checklist

What automated tests, preview renders and recorded clips can't check: playing and watching in a real window. It collects every "not checked live" and "wasn't playtested" note in the [concept brief](concepts_brief.md) §16.1 and §17. A full pass takes one person with a display, a keyboard and, for one section, a gamepad.

**How to use it:** tick a box when it works. When it doesn't, leave it unticked and note it under [Findings](#findings) with the seed: every run prints the battle it resolved to and the flags that repeat it. Battles you play are also saved to `recordings/specs/`, and `tools/record.gd` renders them.

When a section passes, remove its "not checked live" note from the brief.

| | |
| --- | --- |
| Date and tester | |
| Commit | |
| OS, GPU, display refresh rate | |
| Gamepad | |

## 1. Before you start

- [ ] The native runtime is built (`tools/native/build.sh`) and every asset is prepared (`tools/assets.gd`), as in the [README](README.md#getting-started).
- [ ] The tests pass: `godot --headless --path . --script res://tests/run_tests.gd`.
- [ ] `ffmpeg` is on the `PATH`, for the recording checks.

Keep the terminal visible throughout. Any script error printed during a check is a finding, even if the screen looks right.

### Controls

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move | WASD or arrows | Left stick |
| Dodge | Space | A |
| Moves 1–4 | J K L I, or 1–4 | X Y B RB |
| Feint a move | Hold Shift | Hold LB |
| Guard | G | RT |
| Cycle the bench (teams) | Q | D-pad left and right |
| Switch, or send out after a knockout (teams) | E | D-pad up |
| Change target (doubles) | T | Right stick click |
| AI debug overlay | F3 | |
| Rematch, after a battle | R | |
| Leave for the setup screen | Esc | |

## 2. One-on-one play (M4, M11, M12, M14, M16)

```bash
godot --path . -- --play=cinderace --vs=blastoise --ai=normal --arena=grassland --seed=1
```

**Controls**

- [ ] Every keyboard control above works, and quick taps are never lost.
- [ ] Movement follows the camera: W always goes away from it, also after circling the foe.
- [ ] Dodging with no direction held goes sideways from the foe.
- [ ] The move bar shows the right keys, and its shading matches when a move, the feint and the guard are ready again.

**Camera and motion**

- [ ] The camera stays behind the player's shoulder and keeps both fighters in view, up close and across the arena.
- [ ] It doesn't jitter, snap, or pass through walls, terrain or either fighter.
- [ ] Fighters, camera and projectiles move smoothly, with no 30 Hz stepping.
- [ ] The pause on a big hit feels like impact, not lag, and input pressed during it still counts.

**Fighting distance:** the foe should fight at a distance that suits its moves.

- [ ] A ranged special attacker keeps away and closes in only for an opening: `--vs=gardevoir`.
- [ ] A physical brawler presses in: `--vs=machamp`.
- [ ] Both leave you room to act, and in overtime both close in.

**HUD and arena**

- [ ] Status, confusion and stat-stage badges appear under the right HP bar, are readable at a glance, and their timers drain.
- [ ] Damage numbers and callouts follow their fighter, stay on screen and don't cover each other.
- [ ] Hits leave marks and debris that sit on the ground, without flicker or a drop in frame rate late in the battle.

**Extremes:** repeat a short battle with each.

- [ ] A very large foe: `--vs=wailord`.
- [ ] A very small player: `--play=joltik`.
- [ ] A coliseum, where the stands limit the camera: `--arena=frost_coliseum`.

**After the battle**

- [ ] Rematch (R and the button) and Menu (Esc and the button) both work.
- [ ] Esc in the middle of a battle returns to the setup screen.
- [ ] The battle's spec is in `recordings/specs/`, and `tools/record.gd` renders it without a checksum error.

## 3. Gamepad

Use the battle from section 2, then the ones from sections 4 and 5.

- [ ] Every gamepad control in the table works.
- [ ] The left stick gives slow and fast movement, and doesn't drift when released.
- [ ] The controller can be plugged in after the game starts.

## 4. Team battles (M15)

```bash
godot --path . -- --play --team=garchomp,gardevoir,cinderace --vs-team=blastoise,machamp,hydreigon --ai=normal --seed=2
```

- [ ] The bench bar names the highlighted Pokémon; Q cycles through the healthy ones and wraps round.
- [ ] E switches to the highlighted one. The bar shows the 5 s cooldown, and E does nothing until it ends.
- [ ] After your fighter faints, the bar says "Send out" and the highlighted Pokémon is the one that comes out.
- [ ] The move bar, name plate and portrait change to the Pokémon that came out.
- [ ] The camera moves to the newcomer without a jarring jump.
- [ ] With no one left on the bench, the bar goes away.
- [ ] The team balls match each member's state: healthy, statused, fainted, out.
- [ ] Both trainers stand in their boxes, throw on send-outs, and never block the view.
- [ ] The music plays through the earlier knockouts and stops only at the last one.

## 5. Doubles (M17)

```bash
godot --path . -- --play --doubles --team=garchomp,gardevoir,cinderace,snorlax --vs-team=blastoise,machamp,hydreigon,pikachu --ai=normal --seed=3
```

- [ ] You control only the first fighter, and it's clear which one that is.
- [ ] The ring marks your target, and T moves it to the other foe. Your facing, attacks and guard follow.
- [ ] When your target faints, the ring moves to the other foe.
- [ ] The camera copes with changing targets and keeps the fight readable with four fighters out.
- [ ] Your AI ally fights sensibly: it picks targets, keeps out of your way and doesn't carelessly hit you with Earthquake or Surf.
- [ ] Switching works while the other three fight on, and the bench bar never offers a Pokémon that's already out.
- [ ] The four name plates, the move bar and the bench bar don't overlap.

## 6. Special moves (M18)

You choose the moves here, so each effect can be triggered on purpose. Use a weak AI to have time to look.

**Weather Ball, Future Sight, Substitute and Taunt**

```bash
godot --path . -- --play=gardevoir --vs=blastoise --ai=easy --weather=rain --seed=4 --moves="Weather Ball,Future Sight,Substitute,Taunt"
```

- [ ] Weather Ball looks like a Water move in rain. With `--weather=sun` it looks like Fire, with `sand` Rock, and with `snow` Ice.
- [ ] Future Sight says "Foresaw an attack!", the glow marks the foe, and the hit lands about 3 s later.
- [ ] Substitute shows the doll and a SUB badge. The doll takes hits, then goes away when it breaks or runs out.
- [ ] Taunt shows its callout and a TNT badge on the foe.

**Lingering effects**

```bash
godot --path . -- --play=gengar --vs=snorlax --ai=easy --seed=5 --moves="Leech Seed,Yawn,Curse,Perish Song"
```

- [ ] Each shows a callout and a badge (SEED, YAWN, CRS, PRSH) on the right fighter.
- [ ] With several badges at once, the row still fits under the HP bar and can be read.

**Field and side effects**

```bash
godot --path . -- --play=gardevoir --vs=machamp --ai=easy --seed=6 --moves="Trick Room,Gravity,Tailwind,Safeguard"
```

- [ ] Trick Room and Gravity can be told apart, and neither hides the fighters from the play camera.
- [ ] Tailwind and Safeguard show their badges (WIND, SAFE) on your side, and say when they end.

**Pivots and phazers**

```bash
godot --path . -- --play --team=scizor,gardevoir,garchomp --vs-team=blastoise,machamp,snorlax --ai=easy --seed=7 --moves="U-turn,Roar,Baton Pass,Swords Dance"
```

- [ ] U-turn and Baton Pass bring in the bench member you picked if you press E right after (within 0.5 s), and the first on the bench otherwise. That window is long enough to use.
- [ ] Baton Pass hands on the Swords Dance boost.
- [ ] Roar drags out another foe with "Dragged out!".

**In a clip:** rendering a battle played in this section covers what no recorded clip has shown yet. Replace the file name with yours from `recordings/specs/`:

```bash
godot --headless --path . --script res://tools/record.gd -- recordings/specs/<battle>.json --seconds=60 --format=both
```

- [ ] Weather Ball's colour, Future Sight's glow, and the callouts and badges read well in both formats.

## 7. Setup screen (M13, M15, M17, M19)

```bash
godot --path .
```

**Every mode**

- [ ] The screen fits the window and nothing is cut off, also after resizing it.
- [ ] It works with the mouse alone and with the keyboard alone: Tab moves on, Enter in a search picks the first match, F5 and Ctrl+Enter start, Esc quits.
- [ ] The model preview follows the species, form and shiny.
- [ ] A misspelt move disables Start and says what's wrong.
- [ ] The command line at the bottom, run in a terminal with a seed set, gives the same battle.
- [ ] Watch and Play start the battle that was set up, and Menu brings the same choices back.
- [ ] Record says it's recording, then "Saved to …", and Open folder opens the clip's folder.

**Teams and doubles**

- [ ] All six team slots can be filled, changed and removed on both sides.
- [ ] The trainer choice is the trainer that appears in the battle, and none means no trainer.
- [ ] Doubles with fewer than two Pokémon on a side disables Start and says why.
- [ ] Changing between Singles and Doubles keeps the teams.

**Tournament**

- [ ] Tournament mode swaps the two sides for its panel, and going back restores them.
- [ ] The panel says what the bracket is seeded by: your ranking, or base stat total without one.
- [ ] Size, games a match, team size, AI and field all take effect in the bracket.
- [ ] Watching starts the bracket, and ticking the video box records it instead.

## 8. Tournament in the window (M19)

```bash
godot --path . -- --tournament --size=4 --best-of=3 --seed=8
```

- [ ] The cards are readable, and the last winner moves up on the next one.
- [ ] Space and Enter skip a card, and don't skip the game after it.
- [ ] Each game follows its card without a long wait, and its intro names the round and game.
- [ ] Esc returns to the setup screen from a card and from the middle of a game. Starting an ordinary battle afterwards doesn't bring the tournament back.
- [ ] On the champion card, R shows the same tournament again and Esc goes to the menu.
- [ ] `--size=16` still gives readable cards at your window size.

## 9. Watching (M11, M16)

```bash
godot --path . -- --watch=garchomp --vs=hydreigon --ai=hard --seed=9
```

- [ ] Shots hold long enough to follow, and the cuts don't confuse who is where.
- [ ] Slow motion, the captions, the knockout replay and the victory shot run smoothly in real time.
- [ ] F3 shows and hides the AI overlay.
- [ ] Music, crowd, cries and hits are balanced, with no clicks or gaps when the music loops.

## 10. macOS and Linux

Nobody has run the window or recording there yet (concept brief §16.1). CI covers only the headless parts. On each:

| Check | macOS | Linux |
| --- | --- | --- |
| The game opens without errors, and moves use Cobblemon's effects (not the plain mesh ones) | | |
| Section 2 (one-on-one play) | | |
| Section 3 (gamepad) | | |
| Section 7 (setup screen), including Open folder | | |
| Section 8 (tournament) | | |
| Record from the setup screen and from `tools/record.gd`, in both formats | | |
| Sound plays, and recorded clips have sound | | |

When a platform passes, update the table in the README's [Platform support](README.md#platform-support) and §16.1 of the brief.

## Findings

Severity: **blocker** (crash, or can't finish a battle), **bug** (wrong, but playable) or **polish**.

| # | Section | Severity | What happened, and what should have | Flags or spec to repeat it |
| --- | --- | --- | --- | --- |
| 1 | | | | |
