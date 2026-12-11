#!/usr/bin/env bash
set -Eeuo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
# shellcheck source=../../lib/std/core.sh
source -- "$ROOT/lib/std/core.sh"
std::core::import toml

load()
{
  std::toml::load_string test "$1"
}
val()
{
  local out=
  std::toml::get out "$@" || return 1
  printf '%s' "$out"
}

assert_true "strings: escapes" load 's = "a\tb\nc\"d\\e\u00e9\U0001F600\b\f\r"'
assert_eq $'a\tb\nc"d\\e\xc3\xa9\xf0\x9f\x98\x80\b\f\r' "$(val s)" "strings: escape values"
assert_true "strings: literal" load "p = 'C:\\path\\n'"
assert_eq 'C:\path\n' "$(val p)" "strings: literal keeps backslashes"
assert_true "strings: multi-line basic" load $'m = """\nline1\nline2 \\\n   cont"""'
assert_eq $'line1\nline2 cont' "$(val m)" "strings: line-ending backslash trims whitespace"
assert_true "strings: multi-line literal" load $'m = \'\'\'\nraw \\n here\'\'\''
assert_eq 'raw \n here' "$(val m)" "strings: literal multi-line is raw"
assert_true "strings: quotes at end" load $'q = """a""""'
assert_eq 'a"' "$(val q)" "strings: up to two quotes before closing delimiter"
assert_true "strings: five quotes" load $'q = """a"""""'
assert_eq 'a""' "$(val q)" "strings: two quotes kept, closing triple"
assert_true "strings: empty multi-line" load $'q = """"""'
assert_eq '' "$(val q)" "strings: empty multi-line basic"
assert_true "strings: tab allowed" load $'t = "a\tb"'
assert_eq $'a\tb' "$(val t)" "strings: raw tab allowed in basic string"
assert_true "strings: unicode escape upper and lower" load 'u = "\u00E9\u00e9"'
assert_eq $'\xc3\xa9\xc3\xa9' "$(val u)" "strings: hex digits any case"
assert_false "strings: NUL escape rejected" load 'z = "\u0000"'
assert_contains "NUL is not supported" "$TOML_ERROR" "strings: NUL error text"
assert_false "strings: surrogate rejected" load 'z = "\uD800"'
assert_false "strings: raw control rejected" load $'z = "a\x01b"'
assert_false "strings: newline in single-line rejected" load $'z = "a\nb"'
assert_false "strings: bad escape rejected" load 'z = "\q"'
assert_true "strings: TOML 1.1 \e escape" load 'z = "\e"'
assert_eq $'\e' "$(val z)" "strings: \e is ESC"
assert_true "strings: TOML 1.1 \x escape" load 'z = "\x41\xe9"'
assert_eq $'A\xc3\xa9' "$(val z)" "strings: \xHH is a code point, UTF-8 encoded"

assert_true "keys: quoted with escape" load 'k = 1
"a\u0001b" = 2
"" = 3
"dot.ted" = 4
"x\u001fy" = 5
"p\u001eq" = 6'
assert_eq 2 "$(val "$(printf 'a\x01b')")" "keys: control char key via escape"
assert_eq 5 "$(val "$(printf 'x\x1fy')")" "keys: unit separator inside key is escaped"
assert_eq 6 "$(val "$(printf 'p\x1eq')")" "keys: record separator inside key is escaped"
assert_eq 3 "$(val "")" "keys: empty key segment"
assert_eq 4 "$(val 'dot.ted')" "keys: quoted dot is not a separator"
found_keys=()
std::toml::keys found_keys
keys_joined=$(printf '%s|' "${found_keys[@]}" | LC_ALL=C sort)
assert_contains "$(printf 'a\x01b|')" "$keys_joined" "keys: std::toml::keys decodes control char"
assert_contains "$(printf 'x\x1fy|')" "$keys_joined" "keys: std::toml::keys decodes unit separator"
assert_eq 6 "$((${#found_keys[@]}))" "keys: six root keys listed"

assert_true "numbers: decimal forms" load 'a = 0
b = -17
c = +42
d = 1_000_000
e = 9223372036854775807
f = -9223372036854775808'
assert_eq 0 "$(val a)" "numbers: zero"
assert_eq -17 "$(val b)" "numbers: negative"
assert_eq 42 "$(val c)" "numbers: explicit plus"
assert_eq 1000000 "$(val d)" "numbers: underscores"
assert_eq 9223372036854775807 "$(val e)" "numbers: int64 max"
assert_eq -9223372036854775808 "$(val f)" "numbers: int64 min"
assert_true "numbers: negative zero" load 'z = -0'
assert_eq 0 "$(val z)" "numbers: -0 normalises to 0"
assert_true "numbers: radix forms" load 'h = 0xDEAD_beef
o = 0o755
b = 0b1010_1010'
assert_eq 3735928559 "$(val h)" "numbers: hex"
assert_eq 493 "$(val o)" "numbers: octal"
assert_eq 170 "$(val b)" "numbers: binary"
assert_false "numbers: int64 overflow rejected" load 'z = 9223372036854775808'
assert_contains "64-bit" "$TOML_ERROR" "numbers: overflow message"
assert_false "numbers: hex overflow rejected" load 'z = 0xFFFFFFFFFFFFFFFF'
assert_false "numbers: leading zero rejected" load 'z = 01'
assert_false "numbers: trailing dot rejected" load 'z = 1.'
assert_false "numbers: leading dot rejected" load 'z = .5'
assert_false "numbers: double underscore rejected" load 'z = 1__0'
assert_true "numbers: floats" load 'a = 3.5e2
b = -2.25
c = 6.02e+23
d = 1e-7
e = 0.0'
assert_eq 3.5e2 "$(val a)" "numbers: float text kept"
assert_true "numbers: inf and nan" load 'a = inf
b = -inf
c = nan
d = +nan'
assert_eq inf "$(val a)" "numbers: inf"
assert_eq -inf "$(val b)" "numbers: -inf"
assert_true "numbers: 1.0 is a float" load 'a = 1.0'
assert_eq 1.0 "$(val a)" "numbers: 1.0 keeps its text"

assert_true "datetime: forms" load 'a = 1979-05-27T07:32:00Z
b = 1979-05-27 07:32:00.999999+05:30
c = 1979-05-27
d = 07:32:00'
assert_eq 1979-05-27T07:32:00Z "$(val a)" "datetime: offset date-time"
assert_eq '1979-05-27 07:32:00.999999+05:30' "$(val b)" "datetime: space separator and fraction"
assert_eq 1979-05-27 "$(val c)" "datetime: local date"
assert_eq 07:32:00 "$(val d)" "datetime: local time"
assert_false "datetime: month 13 rejected" load 'a = 2023-13-01'
assert_false "datetime: Feb 29 non-leap rejected" load 'a = 2023-02-29'
assert_true "datetime: Feb 29 leap accepted" load 'a = 2024-02-29'
assert_false "datetime: hour 24 rejected" load 'a = 2023-01-01T24:00:00'
assert_false "datetime: leap second rejected like tomllib" load 'a = 2024-02-29T23:59:60Z'
assert_true "datetime: TOML 1.1 time without seconds" load 'a = 07:32'
assert_eq 07:32 "$(val a)" "datetime: seconds may be omitted"

assert_true "booleans" load 'a = true
b = false'
assert_eq true "$(val a)" "booleans: true"
assert_eq false "$(val b)" "booleans: false"
assert_false "booleans: yes rejected" load 'a = yes'
assert_false "booleans: 1 is not a bool" load 'a = 1 2'

assert_true "tables: header and dotted" load '[core]
log = true
dotted.key = "v"
[core.sub]
x = 1'
assert_eq v "$(val core dotted key)" "tables: dotted key inside table"
assert_eq 1 "$(val core sub x)" "tables: nested header"
assert_true "tables: implicit parent" load '[a.b.c]
x = 1
[a]
y = 2'
assert_eq 2 "$(val a y)" "tables: header defines implicit parent"
assert_false "tables: redefined table rejected" load '[a]
x = 1
[a]
y = 2'
assert_contains "defined more than once" "$TOML_ERROR" "tables: redefinition message"
assert_false "tables: header over dotted-key table rejected" load '[f]
apple.color = "red"
[f.apple]'
assert_true "tables: header below dotted-key table allowed" load '[f]
apple.color = "red"
[f.apple.texture]
smooth = true'
assert_eq true "$(val f apple texture smooth)" "tables: header under dotted table"
assert_false "tables: inline table is closed" load 'a = { x = 1 }
[a]
y = 2'
assert_false "tables: duplicate key rejected" load 'a = 1
a = 2'
assert_false "tables: dotted duplicate rejected" load 'a.b = 1
a.b = 2'
assert_false "tables: scalar then table rejected" load 'a = 1
[a]'
assert_true "tables: quoted header" load '["x y"."z"]
v = 1'
assert_eq 1 "$(val "x y" z v)" "tables: quoted segments in header"

assert_true "arrays of tables" load '[[job]]
name = "a"
[[job]]
name = "b"
[job.extra]
n = 1'
n=
std::toml::len n job && assert_eq 2 "$n" "arrays of tables: length"
assert_eq b "$(val job 1 name)" "arrays of tables: element field"
assert_eq 1 "$(val job 1 extra n)" "arrays of tables: sub-table binds to last element"
assert_false "arrays of tables: header over table rejected" load '[a]
[[a]]'
assert_false "arrays of tables: table over array rejected" load '[[a]]
[a]
x = 1
[[a]]
[a]'
assert_true "arrays of tables: nested" load '[[a]]
[[a.b]]
v = 1
[[a.b]]
v = 2
[[a]]
[[a.b]]
v = 3'
std::toml::len n a 0 b && assert_eq 2 "$n" "arrays of tables: nested first element length"
std::toml::len n a 1 b && assert_eq 1 "$n" "arrays of tables: nested second element length"

assert_true "arrays: heterogeneous and nested" load 'x = [1, "two", [3.0, 4], [], { k = "v" },]'
std::toml::len n x && assert_eq 5 "$n" "arrays: heterogeneous length"
assert_eq "v" "$(val x 4 k)" "arrays: inline table element"
std::toml::len n x 2 && assert_eq 2 "$n" "arrays: nested array length"
assert_true "arrays: multi-line with comments" load 'y = [
  1, # one
  # comment line
  2,
]'
std::toml::len n y && assert_eq 2 "$n" "arrays: multi-line with comments"
assert_false "arrays: missing comma rejected" load 'z = [1 2]'
assert_false "arrays: leading comma rejected" load 'z = [, 1]'

assert_true "inline tables" load 'p = { x = 1, y.z = "w" }
e = {}'
assert_eq w "$(val p y z)" "inline tables: dotted key inside"
assert_true "inline tables: TOML 1.1 newline inside braces" load 'p = {
  x = 1 }'
assert_true "inline tables: TOML 1.1 trailing comma" load 'p = { x = 1, }'
assert_false "inline tables: double comma rejected" load 'p = { x = 1,, }'
assert_false "inline tables: leading comma rejected" load 'p = { , x = 1 }'
assert_false "inline tables: unterminated rejected" load 'p = { x = 1'
assert_false "strings: NUL escape still rejected" load 'z = "\x00"'
assert_false "strings: one-digit \\x rejected" load 'z = "\x4"'

assert_true "comments and whitespace" load '  # head
	a = 1   # trailing
b="x"#tight
'
assert_eq 1 "$(val a)" "comments: trailing after value"
assert_eq x "$(val b)" "comments: tight comment"
assert_false "comments: control char rejected" load $'a = 1 # bad\x01'
assert_true "line endings: CRLF" load $'a = 1\r\nb = 2\r\n'
assert_eq 2 "$(val b)" "line endings: CRLF accepted"
assert_false "line endings: lone CR rejected" load $'a = 1\rb = 2'
assert_false "encoding: BOM rejected" load $'\xef\xbb\xbfa = 1'
assert_false "syntax: missing equals" load 'a 1'
assert_false "syntax: unterminated string" load 'a = "abc'
assert_false "syntax: trailing junk" load 'a = 1 b'
assert_true "syntax: empty document" load ''
assert_true "syntax: whitespace only" load '   '

assert_false "error position: missing value" load 'a = 1
b = '
assert_contains "test:2:5: error: expected a value" "$TOML_ERROR" "error position: line and column"
assert_false "error position: duplicate" load 'a = 1
a = 2'
assert_contains "test:2:5: error: duplicate key" "$TOML_ERROR" "error position: duplicate key"

assert_true "api: std::toml::has and std::toml::type" load 'a = { b = 1 }'
assert_true "api: has nested" std::toml::has a b
assert_false "api: has missing" std::toml::has a c
ty=
std::toml::type ty a && assert_eq inline "$ty" "api: inline type"
std::toml::type ty a b && assert_eq integer "$ty" "api: scalar type"
assert_false "api: get on table fails" val a

test_finish
