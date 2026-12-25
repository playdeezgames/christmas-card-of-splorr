# Christmas Card of SPLORR!!

A Christmas card for clankers and meatbags. The front is a tree. Inside is a BASIC listing to type in, and a TRS-80 screen to run it on, where it draws the same tree.

The program is real: the card has a small interpreter for the part of TRS-80 Level II BASIC the listing uses (`src/basic`), and the picture on the front is that program's screen, coloured in. The listing is also on the page as text.

A card can be signed: "Send this card to somebody" puts the two names in the link, after the `#`.

```bash
tools/test.sh            # interpreter and listing natively, then the wasm build
tools/build.sh [--size]  # wasm build into build/web
tools/serve.sh           # build and serve on http://localhost:${PORT:-8000}/
tools/pages.sh           # tests, size build, copy into docs/ for GitHub Pages; never commits or pushes
```

Code and words made by an AI agent (Claude Code) at TheGrumpyGameDev's direction. Line 20 is by gorochan. Font: Public Pixel by GGBotNet (CC0). Tune: "Jingle Bells" by James Lord Pierpont (1857).
