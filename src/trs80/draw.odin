#+build js
package trs80

import "card:gfx"

// Draws a screen at (x0, y0) with cells cw by ch pixels (graphics pixels cw/2 by ch/3). Text
// characters use Public Pixel at size `text_size`, centred in the cell. colours maps a tint to
// a colour (index 0 is the default).
draw :: proc(s: ^Screen, x0, y0, cw, ch: int, colours: []u32, bg: u32, text_size := 1) {
	gfx.rect(x0, y0, cw * COLS / (s.wide ? 2 : 1), ch * ROWS, bg)
	step := s.wide ? 2 : 1
	w := s.wide ? cw : cw
	for r in 0 ..< ROWS {
		for c := 0; c < COLS; c += step {
			code := s.c[r][c]
			if code == SPACE || code == BLANK || code == 0 {continue}
			col := colours[min(int(s.tint[r][c]), len(colours) - 1)]
			x := x0 + (c / step) * w
			y := y0 + r * ch
			if code >= 128 && code <= 191 {
				bits := code - 128
				px := w / 2
				for k in 0 ..< 6 {
					if bits & (1 << uint(k)) == 0 {continue}
					gx := k % 2
					gy := k / 2
					yy := y + gy * ch / 3
					hh := (gy + 1) * ch / 3 - gy * ch / 3
					gfx.rect(x + gx * px, yy, gx == 1 ? w - px : px, hh, col)
				}
			} else if code > 32 && code < 127 {
				buf := [1]u8{code}
				tw := 8 * text_size
				gfx.text(x + (w - tw) / 2, y + (ch - tw) / 2, string(buf[:]), col, text_size)
			}
		}
	}
}
