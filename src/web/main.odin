#+build js
package main

// The page side of the card: the cover, the fold, the printed listing and the TRS-80 screen.
// The program and its interpreter are in ../basic.

import "base:runtime"
import "core:fmt"
import "core:strings"
import "card:basic"
import "card:gfx"
import "card:trs80"

W :: 544
H :: 640
FOLD :: 300
SX :: 16 // the TRS-80 screen
SY :: 316
CH :: 16

PAPER :: 0xf6efdc
INK :: 0x3a2f28
FAINT :: 0xb9ab93
MARK :: 0xf3cf62
RED :: 0xb3202c
GREEN :: 0x1f6b3a
NIGHT :: 0x14213d
SNOW :: 0xeef4ff
GOLD :: 0xffd048
CASE :: 0x23232b
GLASS :: 0x0c1014
PHOSPHOR :: 0xdfe8f0

SPEED :: 1500 // statements a second
TYPING :: 260 // characters a second when the card types itself
OPENING :: 0.6 // seconds

State :: enum {Cover, Typing, Ready, Running}

ID_OPEN :: 1
ID_TYPE :: 2
ID_RUN :: 3
ID_BREAK :: 4
ID_CLOSE :: 5
ID_SOUND :: 6
ID_SCREEN :: 7

App :: struct {
	state:  State,
	auto:   bool,
	typed:  int, // characters of the listing typed so far
	carry:  f32,
	lift:   f32, // 0 closed, 1 open
	t:      f32,
	quiet:  bool,
	played: bool,
	source: string,
	src:    [4096]u8,
	name:   [2][64]u8, // to, from
	nlen:   [2]int,
	front:  basic.Machine, // the cover's picture is the same program, already run
	m:      basic.Machine,
}
app: App

main :: proc() {reset_card()}

reset_card :: proc() {
	s := basic.listing(string(app.name[0][:app.nlen[0]]), string(app.name[1][:app.nlen[1]]))
	app.source = string(app.src[:copy(app.src[:], s)])
	app.state = .Cover
	app.lift = 0
	basic.load(&app.front, app.source)
	basic.run(&app.front, seed())
	for _ in 0 ..< 20_000 {
		if basic.line_number(&app.front) >= basic.TREE_DONE {break}
		basic.step(&app.front)
	}
	for _ in 0 ..< 3500 {basic.step(&app.front)} // light all sixteen lamps
	start_typing()
}

seed :: proc() -> u32 {return u32(gfx.random() * 4e9)}

start_typing :: proc() {
	trs80.cls(&app.m.screen)
	app.m.running = false
	app.m.cursor = 0
	app.typed = 0
	app.auto = false
	say("READY")
	put(">")
}

put :: proc(s: string) {app.m.cursor = trs80.print_at(&app.m.screen, app.m.cursor, s)}
say :: proc(s: string) {app.m.cursor = trs80.print_at(&app.m.screen, app.m.cursor, s, true)}

type_in :: proc(n: int) {
	for _ in 0 ..< n {
		if app.typed >= len(app.source) {break}
		c := app.source[app.typed:app.typed + 1]
		app.typed += 1
		if c == "\n" {
			say("")
			put(">")
		} else {
			put(c)
		}
	}
	if !app.quiet {gfx.tone(1400 + f32(app.typed % 5) * 90, 8, .Square, 0.02)}
	if app.typed >= len(app.source) {
		app.state = .Ready
		app.auto = false
	}
}

run_card :: proc() {
	say("RUN")
	basic.load(&app.m, app.source)
	basic.run(&app.m, seed())
	app.state = .Running
	app.played = false
	app.carry = 0
}

stop_card :: proc() {
	line := basic.line_number(&app.m)
	app.m.running = false
	app.m.cursor = 0
	trs80.cls(&app.m.screen)
	say(fmt.tprintf("BREAK IN %d", line))
	say("READY")
	put(">")
	app.state = .Ready
}

// Jingle Bells (James Lord Pierpont, 1857), the chorus. Pitch in hertz, length in beats.
TUNE := [?][2]f32 {
	{659, 1}, {659, 1}, {659, 2}, {659, 1}, {659, 1}, {659, 2}, {659, 1}, {784, 1}, {523, 1.5}, {587, 0.5}, {659, 4},
	{698, 1}, {698, 1}, {698, 1.5}, {698, 0.5}, {698, 1}, {659, 1}, {659, 1}, {659, 0.5}, {659, 0.5},
	{784, 1}, {784, 1}, {698, 1}, {587, 1}, {523, 4},
}

carol :: proc() {
	if app.quiet {return}
	at: f32 = 0
	for n in TUNE {
		gfx.tone(n[0], n[1] * 230 - 30, .Square, 0.035, at)
		at += n[1] * 230
	}
}

@(export)
step :: proc(dt: f64) -> bool {
	context = runtime.default_context()
	defer free_all(context.temp_allocator)
	d := f32(min(dt, 0.05))
	app.t += d
	app.lift = clamp(app.lift + (app.state == .Cover ? -d : d) / OPENING, 0, 1)
	if app.lift < 1 {
		for _ in 0 ..< int(SPEED * d) {basic.step(&app.front)}
	}
	if app.state == .Typing && app.auto {
		app.carry += TYPING * d
		n := int(app.carry)
		app.carry -= f32(n)
		if n > 0 {type_in(n)}
	}
	if app.state == .Running {
		app.carry += SPEED * d
		for app.carry >= 1 {
			app.carry -= 1
			basic.step(&app.m)
			if !app.played && basic.line_number(&app.m) == basic.TREE_DONE {
				app.played = true
				carol()
			}
		}
		if !app.m.running {
			say("READY")
			put(">")
			app.state = .Ready
		}
	}
	draw()
	return true
}

draw :: proc() {
	gfx.begin_buttons()
	gfx.clear(PAPER)
	if app.lift > 0 {draw_inside()}
	if app.lift < 1 {
		// A closing or opening cover covers the buttons under it.
		if app.state == .Cover {gfx.zone(0, 0, W, H, ID_OPEN)}
		ease := app.lift * app.lift * (3 - 2 * app.lift)
		draw_cover(-int(ease * H))
	}
}

LAMPS := [?]u32{0xff5a5a, 0xffd048, 0x5ab8ff, 0xff8ad8, 0xffffff}

draw_cover :: proc(oy: int) {
	gfx.rect(0, oy, W, H, RED)
	gfx.rect(12, oy + 12, W - 24, H - 24, PAPER)
	gfx.rect(18, oy + 18, W - 36, H - 36, NIGHT)
	for i in 0 ..< 70 {
		x := 24 + (i * 197) % (W - 52)
		fall := int(app.t * f32(14 + i % 5 * 5)) + i * 83
		y := 22 + fall % (H - 48)
		s := 2 + i % 3
		gfx.rect(x, oy + y, s, s, i % 3 == 0 ? SNOW : 0x8fa3c8)
	}
	gfx.text_c(W / 2, oy + 44, "MERRY CHRISTMAS", SNOW, 3)
	// The tree: pixels the program SET are needles, the ones it RESET are lamps.
	PX :: 8
	PY :: 12
	x0 := W / 2 - 64 * PX - PX / 2
	y0 := oy + 82
	gfx.rect(18, y0 + 36 * PY, W - 36, oy + H - 18 - (y0 + 36 * PY), SNOW)
	for y in 3 ..< 36 {
		n := y - 3
		w := y < 33 ? (n - n / 10 * 6) * 3 / 2 : 3
		for x in 64 - w ..= 64 + w {
			col: u32 = y >= 33 ? 0x7a4a2a : (x * 7 + y * 13) % 5 == 0 ? 0x2f8a4e : GREEN
			if !trs80.point(&app.front.screen, x, y) {col = LAMPS[(x * 3 + y * 5) % len(LAMPS)]}
			gfx.rect(x0 + x * PX, y0 + y * PY, PX, PY, col)
		}
	}
	cx := W / 2
	gfx.rect(cx - 4, y0 + 4, 8, 32, GOLD)
	gfx.rect(cx - 16, y0 + 14, 32, 8, GOLD)
	gfx.rect(cx - 9, y0 + 9, 18, 18, GOLD)
	to := basic.clean_name(string(app.name[0][:app.nlen[0]]), basic.DEFAULT_TO)
	gfx.text_c(cx, oy + 540, fmt.tprintf("TO %s", to), RED, 2)
	label := "OPEN THE CARD"
	w := gfx.text_width(label, 2) + 16
	gfx.rect(cx - w / 2, oy + 572, w, 30, RED)
	gfx.text_c(cx, oy + 579, label, PAPER, 2)
}

draw_inside :: proc() {
	gfx.text(SX, 14, "TYPE THIS IN, THEN RUN IT", RED, 1)
	gfx.text(W - SX - gfx.text_width("LEVEL II BASIC"), 14, "LEVEL II BASIC", FAINT)
	gfx.rect(SX, 27, W - 2 * SX, 1, RED)
	now := app.state == .Running ? basic.line_number(&app.m) : -1
	rest := app.source
	at := 0
	y := 36
	for l in strings.split_lines_iterator(&rest) {
		if app.state == .Running && at_line(l, now) {gfx.rect(SX - 4, y - 2, W - 2 * SX + 8, 12, MARK)}
		done := clamp(app.typed - at, 0, len(l))
		gfx.text(SX, y, l[:done], INK)
		gfx.text(SX + done * gfx.CELL, y, l[done:], app.state == .Typing && app.typed > 0 ? 0x8d7f6b : INK)
		at += len(l) + 1
		y += 13
	}
	gfx.rect(0, FOLD - 1, W, 1, FAINT)
	gfx.rect(0, FOLD, W, 1, 0xffffff)

	gfx.rect(SX - 10, SY - 10, 532, trs80.ROWS * CH + 20, CASE)
	colours := [1]u32{PHOSPHOR}
	trs80.draw(&app.m.screen, SX, SY, 8, CH, colours[:], GLASS)
	if app.state != .Running && int(app.t * 3) % 2 == 0 {
		c := min(app.m.cursor, trs80.ROWS * trs80.COLS - 1)
		gfx.rect(SX + c % trs80.COLS * 8, SY + c / trs80.COLS * CH + 12, 8, 2, PHOSPHOR)
	}
	gfx.zone(SX, SY, 512, trs80.ROWS * CH, ID_SCREEN)

	by := 594
	x := SX - 6
	switch app.state {
	case .Typing:
		x += button(x, by, app.auto ? "TYPING..." : "TYPE IT FOR ME", ID_TYPE, GREEN)
	case .Ready:
		x += button(x, by, "RUN", ID_RUN, GREEN)
	case .Running:
		x += button(x, by, "BREAK", ID_BREAK, RED)
	case .Cover:
	}
	cw := gfx.text_width("CLOSE") + 24
	button(W - SX + 6 - cw, by, "CLOSE", ID_CLOSE, INK)
	sound := app.quiet ? "SOUND OFF" : "SOUND ON"
	sw := gfx.text_width(sound) + 24
	button(W - SX - cw - sw - 2, by, sound, ID_SOUND, INK)
	if app.state == .Typing && !app.auto {gfx.text(x + 10, by + 10, "MASH KEYS OR TAP SCREEN", RED)}
}

at_line :: proc(l: string, n: int) -> bool {
	return strings.has_prefix(l, fmt.tprintf("%d ", n))
}

button :: proc(x, y: int, label: string, id: int, col: u32) -> int {
	w := gfx.text_width(label) + 24
	gfx.rect(x, y, w, 28, col)
	gfx.text(x + 12, y + 10, label, PAPER)
	gfx.zone(x, y, w, 28, id)
	return w
}

act :: proc(id: int) {
	switch id {
	case ID_OPEN:
		app.state = .Typing
		start_typing()
	case ID_TYPE:
		app.auto = true
		app.carry = 0
	case ID_SCREEN:
		if app.state == .Typing && !app.auto {type_in(4)}
	case ID_RUN:
		run_card()
	case ID_BREAK:
		stop_card()
	case ID_CLOSE:
		app.state = .Cover
	case ID_SOUND:
		app.quiet = !app.quiet
	}
}

@(export)
on_key :: proc "c" (code: i32, down: i32) {
	context = runtime.default_context()
	if down == 0 {return}
	c := int(code)
	switch app.state {
	case .Cover:
		if down == 1 && c != gfx.KEY_ESCAPE && c != gfx.KEY_TAB {act(ID_OPEN)}
	case .Typing:
		if c == gfx.KEY_ESCAPE {act(ID_CLOSE)} else if c != gfx.KEY_TAB && !app.auto {type_in(4)}
	case .Ready:
		// Not any key: somebody mashing the program in would run it by accident.
		if down == 1 && (c == gfx.KEY_ENTER || c == 'R') {act(ID_RUN)}
		if c == gfx.KEY_ESCAPE {act(ID_CLOSE)}
	case .Running:
		if c == gfx.KEY_ESCAPE && down == 1 {act(ID_BREAK)}
	}
}

@(export)
on_pointer :: proc "c" (x, y: f32, kind: i32) {
	context = runtime.default_context()
	if kind == 0 {act(gfx.hit(x, y))}
}

// The page writes a name here (which: 0 to, 1 from), then calls names_ready.
@(export)
name_ptr :: proc "c" (which: i32) -> [^]u8 {return raw_data(app.name[which & 1][:])}

@(export)
names_ready :: proc "c" (to_len, from_len: i32) {
	context = runtime.default_context()
	app.nlen = {clamp(int(to_len), 0, 64), clamp(int(from_len), 0, 64)}
	reset_card()
	free_all(context.temp_allocator)
}

@(export)
source_ptr :: proc "c" () -> [^]u8 {return raw_data(app.src[:])}
@(export)
source_len :: proc "c" () -> i32 {return i32(len(app.source))}
