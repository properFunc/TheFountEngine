#!/bin/sh
set -eu
ulimit -c 0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
odin build bench_square -collection:fount="$PWD" -o:speed -out:"$work/square"
"$work/square"
# Exercise the fatal overflow path in separate processes and expect SIGTRAP
for shape in 1 2 3; do
    odin build bench_square -collection:fount="$PWD" -o:speed -define:SQUARE_COUNT=1 -define:VERIFY_TRAP="$shape" -out:"$work/check"
    status=0
    "$work/check" >&2 || status=$?
    echo "Trap check $shape exited $status" >&2
    test "$status" -eq 133
done
