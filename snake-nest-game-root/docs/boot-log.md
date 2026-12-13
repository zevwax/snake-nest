# Reading a Snake Nest boot failure

`app/main.rb` prints five checkpoints. Each one goes to three places — the
engine log (`logs/hello-SDL.log`), the console, and `logs/snake_nest_boot.txt`
(rewritten on every launch, so it always holds the last attempt) — and each one
names the build it came from:

```
SNAKE NEST BOOT 1/5 app/main.rb started (v0022 b479d73 2026-12-13)
SNAKE NEST BOOT 2/5 helper modules loaded (v0022 b479d73 2026-12-13)
SNAKE NEST BOOT 3/5 module Main parts loaded (v0022 b479d73 2026-12-13)
SNAKE NEST BOOT 4/5 module Main assembled (v0022 b479d73 2026-12-13)
SNAKE NEST BOOT 5/5 ready, v22 (v0022 b479d73 2026-12-13)
```

The engine reports every failure inside the load as

```
* ERROR: Exception while requiring app/main.rb.
```

no matter which file actually broke, so **the last checkpoint is the only thing
that says where it died**:

| last line seen | what was running | first thing to check |
|---|---|---|
| nothing | `app/main.rb` itself did not compile | the engine's own message above it (`codegen error`, a syntax error, or `app/xxx.rb does not exist`) |
| `1/5` | one of the helper modules below it | `mygame/app` is complete: `localization.rb` … `engine_guard.rb` |
| `2/5` | `main_part1.rb`, `main_part2.rb`, `main_part3.rb` | all three exist and are the same build as `main.rb` |
| `3/5` | the `module Main` body with its `include` list | a module that is included but never required, or a broken helper |
| `4/5` | `Main::CARDS['glitch_hacker']` and the final marker | almost always a Ruby error in the last thing loaded |
| `5/5` | boot is done; the failure is a normal tick error | `logs/exceptions/current.txt` and the console backtrace |

## `codegen error`

The engine compiles one class/module body and one method body per mruby irep and
addresses its symbols with 8 bits, so a body that interns 257 distinct symbols
does not compile at all — the window stays black. The engine prints a warning at
exactly 256 and nothing above that:

```
* WARNING: app/main.rb has a class or module using 256 distinct symbols
  (method names, ivars, constants, symbol literals). The limit is 256.
  mruby raises "too big operand" past 256. Split this class or module.
```

What to do: see [codegen-budget.md](codegen-budget.md). The short version is
`node --test snake-nest-game-root/tests/*.test.cjs` — the symbol budget guard
names the unit that is close to the ceiling; split it (a new file that reopens
`module Main`, one `require` in `main.rb`, or helper methods out of the giant
method).

## Stale folder, stale download

Check before anything else, because every symptom below is identical to a real
bug:

```bat
dir    "…\mygame\app\main_part1.rb"                 :: must exist
findstr /C:"SNAKE NEST BOOT" "…\mygame\app\main.rb" :: must print a line
type   "…\mygame\app\build_id.rb"                   :: must match the archive
dir /s /b "…\mygame\*.rbc"                          :: must be empty
```

* no `main_part1.rb` — the folder predates the Main split;
* no `SNAKE NEST BOOT` in `main.rb` — same thing, older build;
* `.rbc` files present — the engine loads a `.rbc` **instead of** the matching
  `.rb`, so stale bytecode silently wins;
* the build id in the console does not match `snake_nest_vNNNN.zip` (the
  packaging script writes it into `app/build_id.rb`) — wrong archive.

## What to send

`logs/snake_nest_boot.txt` (five lines, the quickest read),
`logs/hello-SDL.log`, `logs/exceptions/current.txt` (or `game_state_-N.txt`),
and the console screenshot. With the five checkpoints, the failing stage is
readable from the log alone.
