# CLAUDE.md

**Christmas Card of SPLORR!!**: a Christmas card that is a TRS-80 BASIC type-in. Odin compiled to `js_wasm32` on a 2D canvas. Commands are in `README.md`.

The vault at `/home/yermom/git/bok-of-splorr/splorr/` holds the standing rules for all SPLORR!! games; read its `Home.md` first. The note is `Games/Christmas Card of SPLORR!!.md`.

## Architecture (`-collection:card=src`)

- `src/basic`: pure. `listing.odin` is the program and the name cleaning, `basic.odin` the interpreter.
- `src/web`: the cover, the fold, the printed listing, the screen, input and the tune.
- `src/gfx`, `src/trs80`, `web/shim.js`: copied from `prototypes-of-splorr/shared`. The shim here also fits phones (scales below whole numbers) and has `cfg.ready`.
- `web/index.html` holds the listing as plain text; a test fails if it differs from `listing.odin`.

## Rules

- Keep the listing valid Level II BASIC, no line over 62 characters with the longest names.
- Never `git push`, make the repo public or ship unless the user says so.
- In page copy it is a "Toy", never a "Game".
