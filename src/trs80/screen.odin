package trs80

// A TRS-80 Level II text screen, for ports that lean on how it behaved: 64 by 16 characters
// (32 by 16 in the wide mode CHR$(23) gives), codes 128 to 191 the 2-by-3 block graphics.
// PRINT@ with the cursor controls the listings use (24 back one, 26 down one, 25 forward,
// 27 up), scrolling when a PRINT without a semicolon ends on the bottom line, and the graphics
// statements SET, RESET and POINT on the 128 by 48 grid.
// Pure: no platform imports. Drawing is in draw.odin (web builds only).

COLS :: 64
ROWS :: 16
GW :: 128
GH :: 48
SPACE :: 32
BLANK :: 128 // the empty graphics character

Screen :: struct {
	c:    [ROWS][COLS]u8,
	wide: bool, // 32 characters a line: only even addresses are shown
	// colour hints a page may use (0 = default), per character
	tint: [ROWS][COLS]u8,
}

cls :: proc(s: ^Screen) {
	for r in 0 ..< ROWS {
		for c in 0 ..< COLS {
			s.c[r][c] = SPACE
			s.tint[r][c] = 0
		}
	}
}

// Moves everything up a line and blanks the bottom one.
scroll :: proc(s: ^Screen) {
	for r in 0 ..< ROWS - 1 {
		s.c[r] = s.c[r + 1]
		s.tint[r] = s.tint[r + 1]
	}
	for c in 0 ..< COLS {
		s.c[ROWS - 1][c] = SPACE
		s.tint[ROWS - 1][c] = 0
	}
}

// PRINT@pos, str; (newline=false) or PRINT@pos, str (newline=true, which scrolls on the last
// line). Returns the cursor address after printing.
print_at :: proc(s: ^Screen, pos: int, str: string, newline := false, tint: u8 = 0) -> int {
	p := clamp(pos, 0, ROWS * COLS - 1)
	step := s.wide ? 2 : 1
	if s.wide {p &~= 1}
	for i in 0 ..< len(str) {
		ch := str[i]
		switch ch {
		case 24:
			p -= step
		case 25:
			p += step
		case 26:
			p += COLS
		case 27:
			p -= COLS
		case:
			for p >= ROWS * COLS {
				scroll(s)
				p -= COLS
			}
			if p >= 0 {
				s.c[p / COLS][p % COLS] = ch
				s.tint[p / COLS][p % COLS] = tint
			}
			p += step
		}
	}
	if newline {
		p = (p / COLS + 1) * COLS
		if p >= ROWS * COLS {
			scroll(s)
			p -= COLS
		}
	}
	return p
}

peek :: proc(s: ^Screen, pos: int) -> u8 {
	if pos < 0 || pos >= ROWS * COLS {return 0}
	return s.c[pos / COLS][pos % COLS]
}

@(private)
cell_bit :: proc(x, y: int) -> (r, c: int, bit: u8, ok: bool) {
	if x < 0 || x >= GW || y < 0 || y >= GH {return}
	r = y / 3
	c = x / 2
	bit = u8(1) << uint((y % 3) * 2 + x % 2)
	ok = true
	return
}

set :: proc(s: ^Screen, x, y: int, tint: u8 = 0) {
	r, c, bit, ok := cell_bit(x, y)
	if !ok {return}
	ch := s.c[r][c]
	if ch < 128 || ch > 191 {ch = BLANK}
	s.c[r][c] = ch | bit
	s.tint[r][c] = tint
}

reset :: proc(s: ^Screen, x, y: int) {
	r, c, bit, ok := cell_bit(x, y)
	if !ok {return}
	ch := s.c[r][c]
	if ch < 128 || ch > 191 {ch = BLANK}
	s.c[r][c] = ch &~ bit
}

// POINT: lit if the character there is a graphics one with that pixel on.
point :: proc(s: ^Screen, x, y: int) -> bool {
	r, c, bit, ok := cell_bit(x, y)
	if !ok {return false}
	ch := s.c[r][c]
	return ch >= 128 && ch <= 191 && ch & bit != 0
}

// STRING$(n, ch).
repeat :: proc(n: int, ch: u8, allocator := context.temp_allocator) -> string {
	b := make([]u8, n, allocator)
	for i in 0 ..< n {b[i] = ch}
	return string(b)
}

// Joins character codes into a string, as CHR$(a)+CHR$(b)+... does.
chrs :: proc(codes: ..u8, allocator := context.temp_allocator) -> string {
	b := make([]u8, len(codes), allocator)
	copy(b, codes)
	return string(b)
}
