# Headless Ruby test runner

`mygame/tests/game_suite.rb` is the game's Ruby test suite. It is deliberately
not named `*tests.rb`: DragonRuby hot-loads every `mygame/tests/*tests.rb` file at
boot, and this suite is too large for that compiler (it dies with `codegen error`
in the first second of a dev run).
This folder runs the same file in a WASM CRuby so the suite can be executed on a
machine without the engine (Linux CI, a sandbox, a phone).

- `shim.rb` — a small stand-in for `args` (outputs, inputs, state, audio, grid),
  for the `DR` helper module and for `Kernel.tick_count`. Sprites and sounds are
  recorded, never drawn or played; `DR.read_file`/`write_file` use an in-memory
  hash and `DR.http_post_body` returns `nil`.
- `run.mjs` — splices `mygame/app/*.rb` in require order, appends the test file
  and calls every `test_*` method with a fresh `args`. Before running anything
  it refuses the sources that use `defined?`: CRuby accepts the keyword, the
  engine's mruby compiles it into a method call on main and stops the frame,
  so the suite would stay green while the shipped build shows the crash panel
  (that is how the settings screen died in v0030).

```sh
cd tools/ruby_headless
npm install
node run.mjs               # all tests
node run.mjs map shop      # substring filters
```

Tests that need the network, the audio mixer, the real font rasteriser or the
text editor's native input stay red here and are only meaningful in the engine.
Everything else (map flow, battles, bonuses, shops, progress codec) matches the
engine closely enough to catch broken game logic before a build is shipped.
