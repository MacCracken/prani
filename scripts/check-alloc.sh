#!/bin/sh
# check-alloc.sh -- every allocation prani makes goes through its funnel (2.2.0).
#
# ADR-0008: prani reports a refused allocation as PRANI_ERR_ALLOC, and it can only
# do that for allocations made through the five helpers in src/error.cyr
# (prani_alloc, prani_vec_new, prani_vec_with_capacity, prani_vec_reserve,
# prani_vec_push) and their forms with an Allocator, `..._a` (2.4.2, ADR-0019). A raw `alloc` returns 0, which the caller stores through; a raw
# `vec_new` or `vec_with_capacity` returns 0, which the caller uses as a vec; a raw
# `vec_push` exits the process on a refused grow. tests/allocrefused.tcyr
# proves the helpers' callers report -- but only for the allocations it can see,
# which are exactly the ones made through the helpers. So this gate fails on any
# other allocating call in src/.
#
# Banned outside src/error.cyr: alloc vec_new vec_push vec_with_capacity and
# vec_from_buf, and the allocator-taking forms, alloc_via realloc_via vec_new_a
# vec_push_a vec_with_capacity_a vec_reserve_a vec_from_buf_a, called by any spelling
# the compiler accepts: `name(`, `name (`, the name at the end of one line with its
# `(` opening the next, and `&name` (a pointer to it, for fncall). Through 2.2.0 the
# gate matched only `name(` on one line, and the other three compiled and ran
# clean past it (audit D4, 2026-11-17). Comment text is ignored. In src/error.cyr
# six may each appear once, in their helper: prani_alloc_raw's alloc(size),
# prani_alloc_a's alloc_via, prani_vec_new_a's vec_new_a, prani_vec_with_capacity_a's
# vec_with_capacity_a, prani_vec_reserve_a's vec_reserve_a and prani_vec_push_a's
# vec_push_a.
#
# Usage: sh scripts/check-alloc.sh   (from anywhere; exit 0 clean, 1 with a list)
set -eu
cd "$(dirname "$0")/.."

NAMES='(alloc|alloc_via|realloc_via|vec_new|vec_push|vec_with_capacity|vec_from_buf|vec_new_a|vec_push_a|vec_with_capacity_a|vec_reserve_a|vec_from_buf_a)'
BAN="(^|[^A-Za-z0-9_])$NAMES[[:space:]]*\\("

# Code only: drop whole-line comments and trailing `# ...` comments. prani's
# sources hold no `#` inside a string literal on an allocating line; if one ever
# does, this over-strips and the gate under-reports, so it is checked below.
code() {
    sed -e 's/^[[:space:]]*#.*$//' -e 's/[[:space:]]#.*$//' "$1"
}

# hits FILE -- "line: text" for every banned call in FILE's code: on one line,
# split across lines (a blank or comment-only line between is skipped), or taken
# by address.
hits() {
    code "$1" | scan
}

# The five helpers' own calls, by their exact text (with the regex escapes grep -E
# needs). In the funnel they are counted by OCCURRENCE and then removed, so that
# anything else on their lines is still read (audit A5, 2.3.2: through 2.3.1 the
# whole line of a helper call was exempt, so `vec_new_a(prani_allocator()); var s =
# alloc(4096);` on one line passed).
HELPERS='alloc\(size\)
alloc_via\(al, size\)
vec_new_a\(al\)
vec_with_capacity_a\(al, n\)
vec_reserve_a\(al, v, room - vec_len\(v\)\)
vec_push_a\(al, v, x\)'

# scan -- hits' matcher, over code on stdin.
scan() {
    awk -v names="$NAMES" '
        { line[NR] = $0 }
        END {
            call = "(^|[^A-Za-z0-9_])" names "[[:space:]]*[(]"
            tail = "(^|[^A-Za-z0-9_])" names "[[:space:]]*$"
            addr = "&" names "([^A-Za-z0-9_]|$)"
            for (i = 1; i <= NR; i++) {
                s = line[i]
                if (s ~ call || s ~ addr) { print i ": " s; continue }
                if (s ~ tail) {
                    j = i + 1
                    while (j <= NR && line[j] ~ /^[[:space:]]*$/) j++
                    if (j <= NR && line[j] ~ /^[[:space:]]*[(]/) print i ": " s
                }
            }
        }'
}

fail=0
# Every .cyr under src/, at any depth: src/ is flat today, and a module moved into
# a subdirectory must not leave the gate by moving (audit 2026-11-17).
FUNNEL="src/error.cyr"
for f in $(find src -name '*.cyr' | sort); do
    [ "$f" = "$FUNNEL" ] && continue
    hits=$(hits "$f")
    if [ -n "$hits" ]; then
        echo "$hits" | sed "s|^|$f:|"
        fail=1
    fi
done

# The funnel: exactly one OCCURRENCE of each helper's own call, and, with those five
# removed, nothing else that allocates.
while IFS= read -r pat; do
    n=$(code "$FUNNEL" | grep -o -E "(^|[^A-Za-z0-9_])$pat" | wc -l | tr -d ' ')
    if [ "$n" != "1" ]; then
        echo "$FUNNEL: expected exactly one '$pat', found $n"
        fail=1
    fi
done <<EOF
$HELPERS
EOF
alts=$(printf '%s\n' "$HELPERS" | paste -sd'|' -)
others=$(code "$FUNNEL" | sed -E "s/$alts/@helper@/g" | scan)
if [ -n "$others" ]; then
    echo "$others" | sed "s|^|$FUNNEL:|"
    fail=1
fi

# The comment stripping above must not be hiding a call behind a `#` in a string.
strs=$(find src -name '*.cyr' -exec grep -n -E '"[^"]*#[^"]*"' {} + | grep -E "$BAN" || true)
if [ -n "$strs" ]; then
    echo "a '#' inside a string on an allocating line; check-alloc.sh cannot read it:"
    echo "$strs"
    fail=1
fi

if [ "$fail" -ne 0 ]; then
    echo "check-alloc: allocate through prani_alloc or a prani_vec_* helper (src/error.cyr, ADR-0008)"
    exit 1
fi
echo "check-alloc: every allocation in src/ goes through prani's funnel"
