package basic

import "core:strings"

// The card itself: one program that is the greeting and draws the tree. It is written to be
// valid TRS-80 Level II BASIC. web/index.html carries a copy as plain text; a test keeps the two the same.

DEFAULT_TO :: "CLANKERS AND MEATBAGS"
DEFAULT_FROM :: "SPLORR!!"
NAME_MAX :: 24
TREE_DONE :: 130 // the line the program reaches once the tree and the words are up

LISTING :: `10 REM MERRY CHRISTMAS, WHATEVER YE RUN ON
20 REM "MRRY CHRIMMSDM" - GOROCHAN
30 CLEAR 200:CLS:DIM A(15),B(15)
40 T$="{TO}"
50 F$="{FROM}"
60 REM A TREE, POINTY END UP
70 FOR Y=3 TO 32:N=Y-3:W=INT(1.5*(N-6*INT(N/10)))
80 FOR X=64-W TO 64+W:SET(X,Y):NEXT X:NEXT Y
90 FOR Y=33 TO 35:FOR X=61 TO 67:SET(X,Y):NEXT X:NEXT Y
100 PRINT@32,"*";
110 M$="MERRY CHRISTMAS, "+T$:PRINT@864-LEN(M$)/2,M$;
120 M$="FROM "+F$:PRINT@928-LEN(M$)/2,M$;
130 REM THE LIGHTS
140 FOR I=0 TO 15:A(I)=64:B(I)=3:NEXT I
150 FOR I=0 TO 15:SET(A(I),B(I))
160 X=38+RND(51):Y=2+RND(30):IF POINT(X,Y)=0 THEN 160
170 A(I)=X:B(I)=Y:RESET(X,Y):FOR D=1 TO 90:NEXT D:NEXT I
180 REM AND TO ALL A GOOD
190 GOTO 150
`

// Upper case, only characters that are safe inside a BASIC string; def when nothing is left.
clean_name :: proc(name, def: string, allocator := context.temp_allocator) -> string {
	b := strings.builder_make(allocator)
	for i in 0 ..< len(name) {
		if strings.builder_len(b) >= NAME_MAX {break}
		c := name[i]
		if c >= 'a' && c <= 'z' {c -= 32}
		if c < 32 || c > 'Z' || c == '"' {continue}
		strings.write_byte(&b, c)
	}
	s := strings.trim_space(strings.to_string(b))
	return s == "" ? def : s
}

listing :: proc(to, from: string, allocator := context.temp_allocator) -> string {
	// Split on the markers rather than replace, so a name can never be taken for one.
	head, _, rest := strings.partition(LISTING, "{TO}")
	mid, _, tail := strings.partition(rest, "{FROM}")
	return strings.concatenate(
		{head, clean_name(to, DEFAULT_TO), mid, clean_name(from, DEFAULT_FROM), tail},
		allocator,
	)
}
