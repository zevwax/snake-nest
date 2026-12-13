# The engine's 256 symbol ceiling

DragonRuby compiles one class or module body into one mruby irep, and mruby
addresses that irep's symbols with an 8 bit operand. A body that touches 256
distinct symbols (method names, constants, symbol literals, ivars) is the last
one that compiles; 257 dies with:

```
* WARNING: app/main.rb has a class or module using 256 distinct symbols
  (method names, ivars, constants, symbol literals). The limit is 256.
  mruby raises "too big operand" past 256. Split this class or module.

* ERROR: Exception while requiring app/main.rb.
codegen error
```

The warning is printed only at exactly 256. Over the limit there is no warning,
just `codegen error`, and the game never draws a frame.

## Measured history of `Main`

Numbers come from the engine's own compiler (mruby 3.0.0 plus the ten
`dragonruby-mruby-*.patch` files in DragonRuby's `docs/oss/mruby`), counting the
`syms=` of the `Main` body irep:

| build | `Main` body | headroom |
|---|---|---|
| release 0016 (`1df8148`) | 234 | 22 |
| release 0017 (`3b1ebd2`) | 255 | 1 |
| release 0018 (`154fb0a`) | 255 | 1 |
| release 0021 (`14591c6`) | 249 | 7 |
| release 0022 (`9e463a4`) | 246 | 10 |
| 0022 + linear map (`3d9d1d3`) | 254 | 2 |
| 0022 + crash panel (`d612ffd`) | 256 | 0 (warning) |
| 0022 + engine guard (`2d61ec6`) | — | over the limit, game dies |

So 0021 did not "work because it was small": it ran with seven symbols to spare.
The same `snake_nest_v0022.zip` was rebuilt four times as features landed, and
the last rebuild crossed the cliff.

## What the split does

`Main` is reopened in `main.rb` (requires and includes only), `main_part1.rb`,
`main_part2.rb` and `main_part3.rb`. Every body is now a separate irep, the
largest one at 113 symbols.

## What the ceiling gives and what it doesn't

The limit cannot be raised from inside the game: it is the engine's own bytecode
format (8 bit symbol operand), there is no cvar or metadata flag for it, and
Pro's `compile_ruby` only precompiles the same codegen. So the budget always
exists; what can be changed is how far from it the code lives and who notices
first.

Measured with the engine's compiler on the split tree:

| unit | symbols |
|---|---|
| `main_part2.rb#update_battle_animation` (largest method) | 113 |
| `main_part2.rb` body (largest class/module body) | 106 |
| `main_part3.rb` body | 52 |
| `main.rb` body (requires + includes) | 23 |

`../tests/symbol_budget.test.cjs` re-counts every class/module body **and every
method body** on each `node --test` run, because both go into their own irep,
and fails at 210 proxy symbols (it reads about 14% high, so ~185 by the engine's
own count). A feature that pushes any single irep near the ceiling therefore
fails the test suite, not the player's launch.

When a file starts feeling heavy, split it the same way: a new file that opens
`module Main` and defines part of it, plus one `require` in `main.rb`. A single
method that grows past ~150 symbols should be split into helpers.
