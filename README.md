# Cobbleseum

A local-first 3D Pokémon battle game built with Godot 4. Pokémon fight in real time in a small arena, one-on-one, in teams of up to six or in doubles, rendered with Cobblemon's models and animations and driven by Pokémon Showdown's data. Battles can be player-vs-AI or AI-vs-AI, AI-vs-AI battles can be recorded as vertical 1080×1920 clips, and many simulated battles feed a local ranking of every species.

The repository contains only original code and data. Third-party assets are downloaded into a local, git-ignored cache and never committed.

Status: every planned milestone (M1–M19) is done. What's left is playtesting in a real window, listed in the [playtest checklist](playtest_checklist.md). The design and its open questions are in the [concept brief](concepts_brief.md).

## Getting started

Prerequisites:

- [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) (standard build, not .NET). Put it on your `PATH` as `godot`, or substitute its full path below.
- Node.js 20 or later, for the asset pipeline's Showdown data export.
- ffmpeg, for encoding recorded clips to MP4. It's needed only for recording.
- For the native move-effect runtime: Python 3 with SCons (`pip install scons==4.9.1`) and a C++ compiler (Visual Studio 2022 Build Tools on Windows, the Xcode Command Line Tools on macOS, GCC or Clang on Linux).

The commands below are written for a POSIX shell. On Windows, run `tools/*.sh` from Git Bash; the `godot` commands work the same in PowerShell. [Platform support](#platform-support) says what is checked where.

Build the native move-effect runtime (a GDExtension in `game/native/`; the first build fetches the pinned godot-cpp into `cache/` and compiles it, a few minutes):

```bash
tools/native/build.sh
```

Without it the game still runs, drawing every move in our own styles.

Fetch and prepare the assets (about 205 MB to download the first time):

```bash
godot --headless --path . --script res://tools/assets.gd
```

This downloads the pinned sources listed in [sources.json](sources.json), verifies their size and SHA-256, extracts the parts the game uses into `cache/`, checks their layout, exports Showdown's data to JSON, and converts every Pokémon with a Cobblemon model (1,005 species and forms) to a Godot scene. It also writes the roster (`cache/build/cobblemon/<version>/roster.json`: model, scale, height, hitbox, whether Cobblemon lets it fly, animations, QA flags and licence per species) and a QA report (`report.json`). It renders the battle music from the scores in `tools/music/scores/` with the GeneralUser GS SoundFont (about 6 minutes) and fetches the crowd and ambience recordings and the trainer sprites. Extracting Cobblemon's roughly 12,000 files and the first conversion take a few minutes each (about 7 minutes to convert on a desktop PC). Re-running skips finished steps; models are cached per species, so a rebuild converts only species whose inputs changed, and an interrupted build picks up where it stopped. Pass `-- --offline` to fail instead of downloading when something isn't cached, or name sources to process only those (`-- showdown`).

Print species' standard movesets, or generate them all into `cache/build/movesets.json` with a summary (failures, common moves, agreement with Showdown's random-battle sets):

```bash
godot --headless --path . --script res://tools/movesets.gd -- garchomp breloom
```

Run a battle headless (prints the result, length and a checksum per seed). In a battle spec, a fighter without `moves` uses its species' standard moveset, and `"ai"` picks its controller (`easy`, `normal`, `hard`, `ranked` (the default) or `stand_in`). A spec with `rules_version` or `data_versions` runs only under those versions and otherwise stops with an error:

```bash
godot --headless --path . --script res://tools/battle.gd -- game/data/battles/showcase.json --seeds=10
```

Run a balance report: seeded random matchups of the whole roster with standard movesets. It prints battle length, draw rate, how often type advantage wins, move-kind use and side bias, and writes everything to `results/`:

```bash
godot --headless --path . --script res://tools/batch.gd -- --battles=500 --seed=1
```

Pit two AIs against each other over random matchups (side A's win rate shows which is stronger):

```bash
godot --headless --path . --script res://tools/batch.gd -- --battles=300 --ai-a=hard --ai-b=easy
```

Rank the species: play a sampled round robin (every species meets 20 random others, from both sides) over parallel processes, then fit Bradley–Terry ratings. `report` writes `results/rank/v<rules>/<profile>/ranking.md`. `matrix` plays the top 24 against each other (5 seeds per pairing) for the matchup matrix, and `compare` checks how much the ranking depends on the AI profile (after a `run --profile=hard`). `--limit=60` runs a small pilot:

```bash
godot --headless --path . --script res://tools/rank.gd -- run --jobs=8
godot --headless --path . --script res://tools/rank.gd -- report
godot --headless --path . --script res://tools/rank.gd -- matrix --jobs=8
godot --headless --path . --script res://tools/rank.gd -- run --jobs=8 --profile=hard
godot --headless --path . --script res://tools/rank.gd -- compare --against=hard
```

Record a battle as video clips (needs a display and ffmpeg; output goes to `recordings/`). The clip is the most exciting stretch of about `--seconds` (usually ending on the knockout), with hit-stop, slow motion and camera shots planned from the battle's events. `--format` is `vertical` (1080×1920, the default), `landscape` (1920×1080) or `both`; every format shows the same battle. A render fails if it doesn't match the headless run or logs a script error:

```bash
godot --headless --path . --script res://tools/record.gd -- game/data/battles/showcase.json --seconds=10 --format=both
```

Instead of a spec file, flags can describe an AI-vs-AI battle, here and in the window below: `--watch=<species>` against `--vs=<species>` (default Blastoise), with `--ai=<profile>` for the first and `--vs-ai=<profile>` for the second (default: the same as `--ai`). `--seed=N` picks the battle; without it, each run is a new one. For a team battle, `--team=<a,b,...>` and `--vs-team=<a,b,...>` list each side's team of 1–6 in order (then `--watch` needs no species); hand-written team specs, such as recreations of battles from the games or the anime, go in the git-ignored `specs/` folder:

```bash
godot --headless --path . --script res://tools/record.gd -- --watch=garchomp --vs=hydreigon --ai=hard --vs-ai=easy --seed=7
```

`--moves=a,b,c,d`, `--ability=<ability>` and `--item=<item>` (`none` for no ability or item) set what the first fighter brings instead of its standard moveset, ability and item; `--vs-moves`, `--vs-ability` and `--vs-item` set the foe's. Names can be IDs or written out (`--item="Life Orb"`). `tools/battle.gd` takes the same flags instead of a spec file.

Run a tournament: a single-elimination bracket of 8 (4, 16 or 32 with `--size`), seeded from the newest ranking (by base stat total until `tools/rank.gd` has made one) and played from its `--seed`. The field is drawn from the top species, one-on-one and best of 1 by default; `--best-of=3`, `--team-size=3` and `--doubles` make series, team and doubles brackets, and `--entrants=a,b,...` names the field. It plays headless in seconds and writes `results/tournaments/`; `--record` renders the whole tournament as one video per format in `recordings/`, with a bracket card before each match and a champion card at the end. `godot --path . -- --tournament [options]` watches one in the window:

```bash
godot --headless --path . --script res://tools/tournament.gd -- --seed=7
godot --headless --path . --script res://tools/tournament.gd -- --seed=7 --record --format=both
godot --path . -- --tournament --size=4 --best-of=3
```

Every run prints the battle it resolved to first (seed, arena, weather, each fighter's ability, item, moves and look), and for a battle from flags the flags that repeat it exactly. `--help` explains the options of the game and of `tools/record.gd`, `tools/battle.gd`, `tools/rank.gd` and `tools/tournament.gd`; `--list=species|arenas|moves|abilities|items|profiles` prints what can be named. An unknown option or a misspelt species, arena, move, ability, item or AI profile stops with the nearest matches:

```bash
godot --headless --path . --script res://tools/battle.gd -- --help
godot --headless --path . --script res://tools/battle.gd -- --list=arenas
```

Start the game without arguments to open the setup screen:

```bash
godot --path .
```

It sets up a battle without the command line: the mode (watch, play, record or tournament), each side's species (search the list; the model turns beside it), form and shiny, ability, item and moves (standard when left alone), each side's AI, the arena, the weather and the seed, and for a recording the format and length. It builds the battle through the same flags as below and shows the command line that repeats it. Watch and play open the battle in the window; record runs `tools/record.gd` in the background and offers the folder when it's done. Tournament swaps the two sides for the bracket's options and watches it in the window or records it. After a battle, Rematch (R) plays it again (with a new seed if none was set) and Menu (Esc) goes back to the setup screen; Esc also leaves a battle early. With the keyboard, Tab moves between controls, Enter in a species search picks the first match, and F5 or Ctrl+Enter starts. Starting the game with arguments skips the setup screen, as below.

Play against the AI (keyboard: WASD or arrows to move, Space to dodge, J K L I or 1–4 for moves, G to guard, hold Shift to feint; gamepad: left stick, A to dodge, X Y B RB for moves, RT to guard, hold LB to feint). In team battles Q (D-pad left and right) picks a bench member and E (D-pad up) switches to it; in doubles T (right stick click) changes your target. Each battle's spec, with every tick's intents and the rules and data versions it ran under, is saved to `recordings/specs/`, and `tools/record.gd` can render one like any spec (after a rules or data change it stops with an error instead of rendering a different battle):

```bash
godot --path . -- --play=cinderace --vs=blastoise --ai=normal
```

Watch the showcase battle in a window with `godot --path . -- game/data/battles/showcase.json`, or any AI-vs-AI battle with the flags above: `godot --path . -- --watch=garchomp --vs=hydreigon --ai=hard`. Add `--arena=<arena>` to pick the arena (`--list=arenas` names them); otherwise the seed picks one that suits the fighters' types. Add `--weather=rain|sun|sand|snow` to start the battle in a weather that lasts it. Press F3 to show the AI debug overlay (each side's candidate actions and their scores); `godot --path . -- --ai-debug` starts with it on, and `tools/record.gd -- <spec> --ai-debug` records it.

Run the tests:

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
```

Preview converted models (opens a window; images go to `cache/previews/`):

```bash
godot --path . --script res://tools/preview_model.gd -- 0009_blastoise --animation=physical
```

Preview roster species as they appear in battle, for converter QA (opens a window; writes a contact sheet to `cache/previews/`). Name species, or pass a QA flag from `report.json`:

```bash
godot --path . --script res://tools/preview_roster.gd -- --flag=pose_mismatch
```

Preview every move style (opens a window; images go to `cache/previews/move_<style>.png`):

```bash
godot --path . --script res://tools/preview_moves.gd
```

Preview the HUD's fighter portraits on one sheet (opens a window; the image goes to `cache/previews/portraits.png`; name species to check others):

```bash
godot --path . --script res://tools/preview_portraits.gd -- garchomp wailord
```

Preview the surges (Electric, Grassy, Misty and Psychic Terrain) on an arena in both formats (opens a window; images go to `cache/previews/surge_<arena>_<surge>.png`):

```bash
godot --path . --script res://tools/preview_surges.gd -- --arena=night_stadium
```

Screenshot the setup screen in each mode (opens a window; images go to `cache/previews/setup_<mode>.png`):

```bash
godot --path . --script res://tools/preview_setup.gd
```

Moves with a Cobblemon-style sequence (`game/presentation/move_sequences/`) can be compared with our styles, single particle effects previewed while authoring sequences, our own pixel-art particle textures (`tools/sprites/`) checked on one sheet, and the sequences' cost per frame measured. Battles and recordings draw every move in this style when the native runtime is built; `--mesh-fx` draws our mesh styles instead:

```bash
godot --path . --script res://tools/preview_moves.gd -- --compare=icebeam,shadowball
godot --path . --script res://tools/preview_moves.gd -- --pieces=bulldoze_actorquake,bite_targetspark
godot --headless --path . --script res://tools/preview_sprites.gd
godot --headless --path . --script res://tools/bench_move_fx.gd
godot --headless --path . --script res://tools/record.gd -- --watch=vulpixalola --vs=scizor --seed=7101 --mesh-fx
```

Check that no third-party assets are tracked:

```bash
tools/check_no_assets.sh
```

### Platform support

Cobbleseum is developed on Windows 11 and is meant to run the same way on macOS and Linux. The Godot binary is `Godot_v4.7.2-stable_win64_console.exe` on Windows (the console build shows the tools' output), `Godot.app/Contents/MacOS/Godot` on macOS and `Godot_v4.7.2-stable_linux.x86_64` on Linux. The native runtime builds for x86_64 on Windows and Linux and as a universal (Apple silicon and Intel) library on macOS.

| Check | Windows | macOS | Linux | Where |
| --- | --- | --- | --- | --- |
| Asset guard, native build, import, every unit and determinism test, Showdown download and Node export | Yes | Yes | Yes | `ci` on every pull request (Windows Server 2025, macOS 15 on Apple silicon, Ubuntu 24.04) |
| Full asset pipeline (every source, model conversion, music render), headless battles and a small parallel ranking | Yes | Yes | Yes | `assets`, when the pipeline changes or by hand; not a required check |
| Playing or watching in a window, the setup screen, recording clips (Movie Maker and ffmpeg) | By hand | No | No | Not in CI: they need a GPU and a display |

Battles repeat exactly on one platform, but checksums may differ between platforms (concept brief §10), so share specs rather than checksums across machines.

## Architecture

The design is described in the [concept brief](concepts_brief.md). In short:

- An asset pipeline (`tools/assets.gd`, `tools/pipeline/`, one build script per source in `tools/sources/`) fetches pinned releases of Showdown's data and Cobblemon's jar, verifies them by SHA-256, extracts and checks them, and builds what the game needs in `cache/`. Cobblemon's Bedrock models and animations become Godot scenes (`tools/convert/`): a skeleton with one rigidly skinned mesh and clips baked at 60 Hz.
- Battle music is original: scores (`tools/music/scores/`) arranged by shared rules and rendered by the pipeline with General MIDI instruments into layers the game mixes (`tools/music/`, `BattleMusic`). Crowd and field ambience comes from CC0 recordings (`ArenaSound`).
- A deterministic, fixed-tick battle simulation written in plain GDScript (`game/sim/`) runs headless for batch simulation and drives the 3D presentation. Rules constants live in `game/sim/rules.gd`; randomness comes from seeded mulberry32 streams, so a battle replays exactly from its spec.
- A utility AI controls fighters through the same intents a player uses.
- Move visuals in Cobblemon's style: each move's sequence (`MoveSequence`, its own or its style's `StyleSequence`) plays pieces, Cobblemon's own Bedrock particle effects kept in `cache/`, at our real-time phases. A native GDExtension (`native/`, C++) compiles their Molang and runs the particles; `SnowstormEmitter` draws them.
- The battle view (`game/presentation/`) replays the simulation with the converted models, a portrait camera and HP bars. `tools/record.gd` runs a battle headless, picks the clip window from its events, renders it with Godot's Movie Maker mode in a second Godot process, checks that the rendered battle's checksum matches, and encodes an MP4 with ffmpeg.
- Tournament mode (`game/tournament/`, `tools/tournament.gd`) seeds a single-elimination bracket from the ranking, plays every game as an ordinary battle spec from the tournament's seed, and shows or records it with a bracket card before each match and a champion card at the end.

## Documentation

- [concepts_brief.md](concepts_brief.md): goals, decisions, asset sources, rules, architecture, milestones and open questions.
- [playtest_checklist.md](playtest_checklist.md): what to check by hand in a real window, since CI can't.
- [GLOSSARY.md](GLOSSARY.md): the project's domain terms, which code, docs and discussion use.

## Contributing

- Branch from `main` and open a pull request. `main` is protected and merges are squash-only.
- Use [Conventional Commits](https://www.conventionalcommits.org/) for commit messages and PR titles.
- Add or update tests with behaviour changes. Tests live in `tests/` as `test_*.gd` scripts that extend `TestCase`.
- Never commit downloaded, extracted or converted third-party assets, or screenshots and videos made from them. To run the asset check before each commit:

  ```bash
  git config core.hooksPath .githooks
  ```

## License

The code and original data in this repository are licensed under the [MIT License](LICENSE).

The fonts in `game/presentation/fonts/` (Lilita One and Nunito) are under the SIL Open Font License 1.1; their licence files sit beside them. Assets fetched by the pipeline keep their own licences: Pokémon Showdown is MIT, Cobblemon's models and animations are Creative Commons Attribution-NonCommercial, and the GeneralUser GS SoundFont (S. Christian Collins), which renders the original music, is free to use in music and software. The trainer sprites are official game art as Pokémon Showdown hosts it, with no settled licence: they stay in the local cache and keep clips non-commercial.

The crowd and ambience recordings are CC0:

- "crowd int large dense arena stadium hall with cool shouting scalper left.flac" by kyles (Freesound)
- "Crowd Cheer" and "Crowd Cheer II" by FoolBoyMedia (Freesound)
- "R08-54-Large Crowd Cheering at Event.wav" by craigsmith (Freesound)
- "RoaringCrowd.wav" by benfree (Freesound)
- "Calm ocean waves" by SamsterBirdies (Freesound)
- "Lava Loop 4" by Fission9 (Freesound)
- "Birds and Wind - Ambient, Birds, Wind and Synth" by Spring Spring (OpenGameArt)
- "wind whoosh loop" by SketchMan3 (OpenGameArt)
- "Loopable Dungeon Ambience" by JaggedStone (OpenGameArt)

 Pokémon names and designs belong to Nintendo, Creatures Inc. and GAME FREAK. Cobbleseum is an unaffiliated fan project.
