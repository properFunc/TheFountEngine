#!/bin/sh
set -eu
ulimit -c 0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
odin build bench_square -o:speed -out:"$work/square"
"$work/square"
for shape in 1 2 3; do
    odin build bench_square -o:speed -define:SQUARE_COUNT=1 -define:VERIFY_TRAP="$shape" -out:"$work/check"
    status=0
    "$work/check" >&2 || status=$?
    echo "Trap check $shape exited $status" >&2
    test "$status" -eq 133
done
