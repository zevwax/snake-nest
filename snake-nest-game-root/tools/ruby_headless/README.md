# Headless Ruby test runner

`mygame/tests/game_tests.rb` normally runs inside DragonRuby (`dragonruby.exe --test`).
This folder runs the same file in a WASM CRuby so the suite can be executed on a
machine without the engine (Linux CI, a sandbox, a phone).

- `shim.rb` — a small stand-in for `args` (outputs, inputs, state, audio, grid),
  for the `DR` helper module and for `Kernel.tick_count`. Sprites and sounds are
  recorded, never drawn or played; `DR.read_file`/`write_file` use an in-memory
  hash and `DR.http_post_body` returns `nil`.
- `run.mjs` — splices `mygame/app/*.rb` in require order, appends the test file
  and calls every `test_*` method with a fresh `args`.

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
