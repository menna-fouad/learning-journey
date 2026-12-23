#!/bin/bash
# Runs `make sim` in every drill
    # prints PASS or FAIL for each,
    # exits nonzero if any drill failed.

cd "$(dirname "$0")/.." || exit 1     # go to the repo root, wherever we were called from

failed=""

for d in drills/*/; do
    name=$(basename "$d")
    output=$(make -C "$d" test 2>&1)   # run make in that folder, capture everything it prints
    status=$?                         # make's exit code; must come right after the command

    if [ $status -eq 0 ]; then
        echo "PASS  $name"
    else
        echo "FAIL  $name"
        echo "$output"                # only show the log when something failed
        failed="$failed $name"
    fi
done

d=common/tb/
output=$(make -C "$d" test 2>&1)   # run make in common/tb/ folder, capture everything it prints
status=$?
name="axi4_mem_model"

if [ $status -eq 0 ]; then
    echo "PASS  $name"
else
    echo "FAIL  $name"
    echo "$output"                # only show the log when something failed
    failed="$failed $name"
fi

if [ -n "$failed" ]; then
    echo "FAILED:$failed"
    exit 1
fi
echo "all drills passed"
