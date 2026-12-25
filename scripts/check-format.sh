#!/bin/sh
# check-format.sh -- no f64 value reaches the code the f32 build compiles (ADR-0010).
#
# prani's source is written once, over src/real.cyr's primitives (pr_mul, pr_lt, ...),
# and compiles in two float formats: f64, or f32 under -D PRANI_F32. The compiler
# cannot tell a real of the wrong format from a right one, because both are words. So
# an f64_* call, an F64_* constant or a 16-digit hex literal in the shared code is an
# f64 value handed to f32 arithmetic, and this gate fails on it. Exempt are:
#   - src/real.cyr, the format layer itself;
#   - both arms of an `#ifdef PRANI_F32` block, each written for its own format;
#   - a literal inside pr_of64(...), which converts it;
#   - a line that carries `# f64-ok: <why>`: svara's and naad's units are f64 in
#     both builds.
# Comments and strings are not read.
#
# It also fails when a module of src/ is missing from cyrius.cyml's [lib].modules (all
# but src/main.cyr, the smoke entry): the suites include src/ directly, so they would
# pass without it, and a consumer's bundle would lack it.
#
# Through 2.3.3 both checks were part of gen-f64.sh, which also wrote a generated f64
# build that cyrius 6.7.23 made unnecessary (ADR-0010).
#
# Usage: sh scripts/check-format.sh   (from anywhere; exit 0 clean, 1 with a list)
set -eu
cd "$(dirname "$0")/.."

# lint FILE -- one line of report per f64 value in FILE's shared code. A string may
# span lines, so the string state INSTR is carried from line to line.
lint() {
    awk -v SRC="$1" '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    # code(s) -- s without its strings and its comment, which is left in COM.
    function code(s,    i, c, o) {
        o = ""; COM = ""
        i = 1
        while (i <= length(s)) {
            c = substr(s, i, 1)
            if (INSTR) {
                if (c == "\\") { i += 2; continue }
                if (c == "\"") INSTR = 0
                i++; continue
            }
            if (c == "\"") { INSTR = 1; o = o " "; i++; continue }
            if (c == "#") { COM = substr(s, i); break }
            o = o c; i++
        }
        return o
    }
    BEGIN { INSTR = 0; depth = 0; bad = 0 }
    {
        line = $0
        if (INSTR) { t = "" } else { t = trim(line) }
        if (substr(t, 1, 1) == "#") {
            split(t, w, /[ \t]+/)
            if (w[1] == "#if" || w[1] == "#ifdef" || w[1] == "#ifndef") {
                arm[++depth] = (w[2] == "PRANI_F32")
            } else if (w[1] == "#endif") {
                if (depth == 0) { printf "%s:%d: #endif with no open block\n", SRC, FNR; bad = 1 } else depth--
            }
            next
        }
        s = " " code(line)
        for (k = 1; k <= depth; k++) if (arm[k]) next
        if (COM ~ /f64-ok:/) next
        why = ""
        if (s ~ /[^A-Za-z0-9_]f64_[a-z0-9_]+[ \t]*\(/) why = "an f64_* call"
        else if (s ~ /[^A-Za-z0-9_]F64_[A-Z0-9_]+/) why = "an F64_* constant"
        else {
            r = s
            while (match(r, /0x[0-9A-Fa-f_]+/)) {
                h = substr(r, RSTART + 2, RLENGTH - 2); gsub(/_/, "", h)
                if (length(h) >= 16 && substr(r, RSTART - 8, 8) != "pr_of64(") { why = "a raw 16-digit hex literal"; break }
                r = substr(r, RSTART + RLENGTH)
            }
        }
        if (why != "") { printf "%s:%d: %s in code the f32 build compiles: %s\n", SRC, FNR, why, trim(line); bad = 1 }
    }
    END {
        if (INSTR) { printf "%s: a string is still open at the end\n", SRC; bad = 1 }
        if (depth != 0) { printf "%s: a conditional block is still open at the end\n", SRC; bad = 1 }
        exit bad
    }' "$1"
}

fail=0
n=0
mods=$(awk '/^\[lib\]/ { on = 1; next } on && /^\[/ { exit } on' cyrius.cyml |
    grep -o '^[[:space:]]*"src/[A-Za-z0-9_/]*\.cyr"' | tr -d '" \t')
for f in $(find src -name '*.cyr' | sort); do
    if [ "$f" != "src/real.cyr" ]; then
        lint "$f" || fail=1
        n=$((n + 1))
    fi
    if [ "$f" != "src/main.cyr" ] && ! echo "$mods" | grep -qx "$f"; then
        echo "$f: not in cyrius.cyml's [lib].modules, so the bundle lacks it"
        fail=1
    fi
done
if [ "$fail" -ne 0 ]; then
    echo "check-format: write a real through src/real.cyr's primitives, or mark a deliberate f64 with '# f64-ok: <why>' (ADR-0010)"
    exit 1
fi
echo "check-format: no f64 value in the shared code of $n modules, and [lib].modules lists every one"
