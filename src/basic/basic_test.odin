#+build !js
package basic

import "core:strings"
import "core:testing"
import "card:trs80"

PAGE :: #load("../../web/index.html", string)

@(private = "file")
row :: proc(m: ^Machine, r: int) -> string {
	return strings.trim_space(string(m.screen.c[r][:]))
}

// Runs until the program stops or is about to run `stop`.
@(private = "file")
run_to :: proc(m: ^Machine, source: string, stop := -1) {
	load(m, source)
	run(m, 12345)
	for _ in 0 ..< 200_000 {
		if !m.running || line_number(m) == stop {return}
		step(m)
	}
}

@(private = "file")
lit :: proc(m: ^Machine) -> (n: int) {
	for y in 0 ..< trs80.GH {
		for x in 0 ..< trs80.GW {if trs80.point(&m.screen, x, y) {n += 1}}
	}
	return
}

@(test)
the_card_draws_the_tree :: proc(t: ^testing.T) {
	m := new(Machine, context.temp_allocator)
	run_to(m, listing("", ""), TREE_DONE)
	testing.expect_value(t, m.err, "")
	testing.expect_value(t, line_number(m), TREE_DONE)
	for y in 3 ..= 32 {
		n := y - 3
		w := (n - n / 10 * 6) * 3 / 2
		for x in 0 ..< trs80.GW {
			testing.expectf(t, trs80.point(&m.screen, x, y) == (abs(x - 64) <= w), "pixel %d,%d", x, y)
		}
	}
	testing.expect_value(t, row(m, 0), "*")
	testing.expect_value(t, row(m, 12), "")
	testing.expect_value(t, row(m, 13)[:16], "MERRY CHRISTMAS,")
	testing.expect_value(t, row(m, 13), "MERRY CHRISTMAS, CLANKERS AND MEATBAGS")
	testing.expect_value(t, row(m, 14), "FROM SPLORR!!")
}

@(test)
the_lights_run_forever_without_wearing_the_tree_out :: proc(t: ^testing.T) {
	m := new(Machine, context.temp_allocator)
	run_to(m, listing("", ""), TREE_DONE)
	whole := lit(m)
	for _ in 0 ..< 300_000 {step(m)}
	testing.expect_value(t, m.err, "")
	testing.expect(t, m.running)
	out := whole - lit(m)
	testing.expectf(t, out >= 15 && out <= 16, "%d lights", out)
}

@(test)
names_are_made_safe :: proc(t: ^testing.T) {
	testing.expect_value(t, clean_name("  Nicky\"b ", "X"), "NICKYB")
	testing.expect_value(t, clean_name("\"\n", "X"), "X")
	testing.expect_value(t, len(clean_name("ABCDEFGHIJKLMNOPQRSTUVWXYZABCDEFG", "X")), NAME_MAX)
	m := new(Machine, context.temp_allocator)
	run_to(m, listing("{FROM}\":GOTO 10", "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"), TREE_DONE)
	testing.expect_value(t, m.err, "")
	testing.expect_value(t, line_number(m), TREE_DONE)
	for l in strings.split_lines(listing("WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW", ""), context.temp_allocator) {
		testing.expect(t, len(l) <= 62, "a line is too wide for the card")
	}
}

@(test)
errors_stop_the_program :: proc(t: ^testing.T) {
	m := new(Machine, context.temp_allocator)
	cases := [][2]string {
		{"10 FLY", "SN"}, {"10 GOTO 99", "UL"}, {"10 NEXT I", "NF"}, {"10 SET(200,1)", "FC"},
		{"10 A(11)=1", "BS"}, {"10 A=\"B\"", "TM"}, {"10 A=1/0", "/0"}, {"10 CLS 5", "SN"},
	}
	for c in cases {
		run_to(m, c[0])
		testing.expect_value(t, m.err, c[1])
		testing.expect(t, !m.running)
	}
}

@(test)
the_page_carries_the_same_listing :: proc(t: ^testing.T) {
	testing.expect(t, strings.contains(PAGE, strings.trim_space(listing("", ""))))
}
