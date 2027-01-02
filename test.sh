#!/bin/bash
cd "$(dirname "$0")"
mkdir -p .build
log=.build/tests.log
swift test --scratch-path .build/tests > "$log" 2>&1
status=$?
grep -E 'error:|✘|✔ Suite|✔ Test run|recorded an issue' "$log" | grep -v 'Command line' | cut -c1-260
if ! grep -qE 'Test run with [1-9][0-9]* tests' "$log"; then
    echo "No tests ran. See $log"
    exit 1
fi
exit $status
