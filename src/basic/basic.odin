package basic

import "core:fmt"
import "core:math"
import "core:strconv"
import "core:strings"
import "card:trs80"

// A small interpreter for the part of TRS-80 Level II BASIC the card uses. Pure: no platform
// imports. Variables are single letters (A, A$, A(n)).
// Statements: REM CLEAR CLS DIM LET FOR NEXT IF..THEN GOTO PRINT PRINT@ SET RESET END.
// Functions: INT RND LEN POINT. Expression strings live in context.temp_allocator.

MAX_LINES :: 64
STR_CAP :: 128
ARRAY_CAP :: 101

Line :: struct {num: int, text: string}
Loop :: struct {var: int, limit, step: f64, line, pos: int}
Value :: struct {is_str: bool, n: f64, s: string}
Str :: struct {buf: [STR_CAP]u8, len: int}

Machine :: struct {
	screen:  trs80.Screen,
	lines:   [MAX_LINES]Line,
	count:   int,
	line:    int, // where the next statement is
	pos:     int,
	num:     [26]f64,
	str:     [26]Str,
	arr:     [26][ARRAY_CAP]f64,
	size:    [26]int, // highest subscript + 1; 0 = not made yet
	loops:   [16]Loop,
	depth:   int,
	cursor:  int,
	seed:    u32,
	running: bool,
	err:     string, // two letters, as the TRS-80 gave them
	err_num: int,
}

// The program text must outlive the machine's use of it.
load :: proc(m: ^Machine, source: string) {
	m.count = 0
	m.running = false
	rest := source
	for text in strings.split_lines_iterator(&rest) {
		i := 0
		for i < len(text) && digit(text[i]) {i += 1}
		if i == 0 || m.count == MAX_LINES {continue}
		n, _ := strconv.parse_int(text[:i], 10)
		m.lines[m.count] = {n, text[i:]}
		m.count += 1
	}
}

run :: proc(m: ^Machine, seed: u32) {
	clear_vars(m)
	m.line, m.pos, m.cursor = 0, 0, 0
	m.seed = seed | 1
	m.err = ""
	m.running = m.count > 0
}

line_number :: proc(m: ^Machine) -> int {
	return m.line < m.count ? m.lines[m.line].num : max(int)
}

// Runs one statement.
step :: proc(m: ^Machine) {
	if !m.running {return}
	if m.line >= m.count {
		m.running = false
		return
	}
	at := m.lines[m.line].num
	statement(m)
	if m.err != "" {
		m.err_num = at
		m.running = false
		m.cursor = trs80.print_at(&m.screen, m.cursor, fmt.tprintf("?%s ERROR IN %d", m.err, at), true)
	}
}

@(private)
clear_vars :: proc(m: ^Machine) {
	m.num, m.arr, m.size, m.str = {}, {}, {}, {}
	m.depth = 0
}

@(private)
digit :: proc(c: u8) -> bool {return c >= '0' && c <= '9'}

@(private)
fail :: proc(m: ^Machine, code: string) {
	if m.err == "" {m.err = code}
}

@(private)
peek :: proc(m: ^Machine) -> u8 {
	t := m.lines[m.line].text
	for m.pos < len(t) && t[m.pos] == ' ' {m.pos += 1}
	return m.pos < len(t) ? t[m.pos] : 0
}

@(private)
accept :: proc(m: ^Machine, word: string) -> bool {
	peek(m)
	if !strings.has_prefix(m.lines[m.line].text[m.pos:], word) {return false}
	m.pos += len(word)
	return true
}

@(private)
expect :: proc(m: ^Machine, word: string) {
	if !accept(m, word) {fail(m, "SN")}
}

@(private)
next_line :: proc(m: ^Machine) {
	m.line += 1
	m.pos = 0
}

@(private)
letter :: proc(m: ^Machine) -> int {
	c := peek(m)
	if c < 'A' || c > 'Z' {
		fail(m, "SN")
		return 0
	}
	m.pos += 1
	return int(c - 'A')
}

@(private)
jump :: proc(m: ^Machine) {
	n := int(number(m))
	if m.err != "" {return}
	for l, i in m.lines[:m.count] {
		if l.num == n {
			m.line, m.pos = i, 0
			return
		}
	}
	fail(m, "UL")
}

@(private)
xy :: proc(m: ^Machine) -> (x, y: int) {
	expect(m, "(")
	x = int(number(m))
	expect(m, ",")
	y = int(number(m))
	expect(m, ")")
	if x < 0 || x >= trs80.GW || y < 0 || y >= trs80.GH {fail(m, "FC")}
	return
}

@(private)
element :: proc(m: ^Machine, v: int) -> ^f64 {
	expect(m, "(")
	i := int(number(m))
	expect(m, ")")
	if m.size[v] == 0 {m.size[v] = 11} // an array used before DIM gets 0 to 10
	if i < 0 || i >= m.size[v] {
		fail(m, "BS")
		return &m.arr[v][0]
	}
	return &m.arr[v][i]
}

@(private)
statement :: proc(m: ^Machine) {
	c := peek(m)
	if c == 0 {
		next_line(m)
		return
	}
	if c == ':' {
		m.pos += 1
		return
	}
	switch {
	case accept(m, "REM"):
		next_line(m)
		return
	case accept(m, "CLEAR"):
		number(m)
		clear_vars(m)
	case accept(m, "CLS"):
		trs80.cls(&m.screen)
		m.cursor = 0
	case accept(m, "DIM"):
		for m.err == "" {
			v := letter(m)
			expect(m, "(")
			n := int(number(m))
			expect(m, ")")
			if n < 0 || n >= ARRAY_CAP {fail(m, "OM")} else if m.size[v] != 0 {fail(m, "DD")} else {m.size[v] = n + 1}
			if !accept(m, ",") {break}
		}
	case accept(m, "FOR"):
		v := letter(m)
		expect(m, "=")
		start := number(m)
		expect(m, "TO")
		limit := number(m)
		by := accept(m, "STEP") ? number(m) : 1
		if m.err != "" {return}
		for i in 0 ..< m.depth {
			if m.loops[i].var == v {
				m.depth = i
				break
			}
		}
		if m.depth == len(m.loops) {
			fail(m, "OM")
			return
		}
		m.num[v] = start
		m.loops[m.depth] = {v, limit, by, m.line, m.pos}
		m.depth += 1
	case accept(m, "NEXT"):
		v := -1
		if n := peek(m); n >= 'A' && n <= 'Z' {v = letter(m)}
		for m.depth > 0 && v >= 0 && m.loops[m.depth - 1].var != v {m.depth -= 1}
		if m.depth == 0 {
			fail(m, "NF")
			return
		}
		l := m.loops[m.depth - 1]
		m.num[l.var] += l.step
		// The test is at the bottom, so a loop body always runs once, as on the TRS-80.
		if l.step >= 0 ? m.num[l.var] <= l.limit : m.num[l.var] >= l.limit {
			m.line, m.pos = l.line, l.pos
			return
		}
		m.depth -= 1
	case accept(m, "IF"):
		yes := number(m)
		expect(m, "THEN")
		if m.err != "" {return}
		if yes == 0 {next_line(m)} else if digit(peek(m)) {jump(m)}
		return // what follows THEN is the next statement
	case accept(m, "GOTO"):
		jump(m)
		return
	case accept(m, "PRINT"):
		if accept(m, "@") {
			at := int(number(m))
			expect(m, ",")
			if at < 0 || at >= trs80.COLS * trs80.ROWS {fail(m, "FC")}
			if m.err != "" {return}
			m.cursor = at
		}
		newline := true
		for m.err == "" {
			p := peek(m)
			if p == 0 || p == ':' {break}
			if accept(m, ";") {
				newline = false
				continue
			}
			newline = true
			v := expression(m)
			if m.err != "" {return}
			s := v.is_str ? v.s : fmt.tprintf("%s%v ", v.n < 0 ? "" : " ", v.n)
			m.cursor = trs80.print_at(&m.screen, m.cursor, s)
		}
		if newline {m.cursor = trs80.print_at(&m.screen, m.cursor, "", true)}
	case accept(m, "RESET"):
		x, y := xy(m)
		if m.err == "" {trs80.reset(&m.screen, x, y)}
	case accept(m, "SET"):
		x, y := xy(m)
		if m.err == "" {trs80.set(&m.screen, x, y)}
	case accept(m, "END"):
		m.running = false
		return
	case:
		accept(m, "LET")
		v := letter(m)
		if accept(m, "$") {
			expect(m, "=")
			e := expression(m)
			if !e.is_str {fail(m, "TM")}
			if len(e.s) > STR_CAP {fail(m, "LS")}
			if m.err != "" {return}
			m.str[v].len = copy(m.str[v].buf[:], e.s)
		} else {
			target := peek(m) == '(' ? element(m, v) : &m.num[v]
			expect(m, "=")
			n := number(m)
			if m.err == "" {target^ = n}
		}
	}
	if m.err != "" {return}
	if p := peek(m); p != 0 && p != ':' {fail(m, "SN")}
}

@(private)
number :: proc(m: ^Machine) -> f64 {
	v := expression(m)
	if v.is_str {fail(m, "TM")}
	return v.n
}

// comparison < sum < product < atom. True is -1, as in Level II.
@(private)
expression :: proc(m: ^Machine) -> Value {
	a := sum(m)
	op := ""
	for o in ([?]string{"<>", "<=", ">=", "<", ">", "="}) {
		if accept(m, o) {
			op = o
			break
		}
	}
	if op == "" {return a}
	b := sum(m)
	if a.is_str != b.is_str {
		fail(m, "TM")
		return {}
	}
	order := a.is_str ? strings.compare(a.s, b.s) : (a.n < b.n ? -1 : a.n > b.n ? 1 : 0)
	yes: bool
	switch op {
	case "<>": yes = order != 0
	case "<=": yes = order <= 0
	case ">=": yes = order >= 0
	case "<": yes = order < 0
	case ">": yes = order > 0
	case "=": yes = order == 0
	}
	return {n = yes ? -1 : 0}
}

@(private)
sum :: proc(m: ^Machine) -> Value {
	a := product(m)
	for m.err == "" {
		plus := accept(m, "+")
		if !plus && !accept(m, "-") {break}
		b := product(m)
		if a.is_str != b.is_str || (a.is_str && !plus) {
			fail(m, "TM")
			break
		}
		if a.is_str {
			a.s = strings.concatenate({a.s, b.s}, context.temp_allocator)
		} else {
			a.n += plus ? b.n : -b.n
		}
	}
	return a
}

@(private)
product :: proc(m: ^Machine) -> Value {
	a := atom(m)
	for m.err == "" {
		times := accept(m, "*")
		if !times && !accept(m, "/") {break}
		b := atom(m)
		if a.is_str || b.is_str {
			fail(m, "TM")
			break
		}
		if !times && b.n == 0 {
			fail(m, "/0")
			break
		}
		a.n = times ? a.n * b.n : a.n / b.n
	}
	return a
}

@(private)
atom :: proc(m: ^Machine) -> Value {
	c := peek(m)
	t := m.lines[m.line].text
	switch {
	case m.err != "":
		return {}
	case accept(m, "-"):
		v := atom(m)
		if v.is_str {fail(m, "TM")}
		return {n = -v.n}
	case accept(m, "("):
		v := expression(m)
		expect(m, ")")
		return v
	case c == '"':
		start := m.pos + 1
		end := start
		for end < len(t) && t[end] != '"' {end += 1}
		m.pos = min(end + 1, len(t))
		return {is_str = true, s = t[start:end]}
	case digit(c) || c == '.':
		start := m.pos
		for m.pos < len(t) && (digit(t[m.pos]) || t[m.pos] == '.') {m.pos += 1}
		n, ok := strconv.parse_f64(t[start:m.pos])
		if !ok {fail(m, "SN")}
		return {n = n}
	case accept(m, "INT"):
		expect(m, "(")
		n := number(m)
		expect(m, ")")
		return {n = math.floor(n)}
	case accept(m, "RND"):
		expect(m, "(")
		n := int(number(m))
		expect(m, ")")
		if n < 1 {
			fail(m, "FC")
			return {}
		}
		// xorshift32
		m.seed ~= m.seed << 13
		m.seed ~= m.seed >> 17
		m.seed ~= m.seed << 5
		return {n = f64(m.seed % u32(n) + 1)}
	case accept(m, "LEN"):
		expect(m, "(")
		v := expression(m)
		expect(m, ")")
		if !v.is_str {fail(m, "TM")}
		return {n = f64(len(v.s))}
	case accept(m, "POINT"):
		x, y := xy(m)
		return {n = m.err == "" && trs80.point(&m.screen, x, y) ? -1 : 0}
	}
	v := letter(m)
	if m.err != "" {return {}}
	if accept(m, "$") {return {is_str = true, s = string(m.str[v].buf[:m.str[v].len])}}
	if peek(m) == '(' {return {n = element(m, v)^}}
	return {n = m.num[v]}
}
