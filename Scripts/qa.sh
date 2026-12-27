#!/bin/bash
source "$(dirname "$0")/environment.sh"
Scripts/build.sh qa
export KEYTRACE_QA
KEYTRACE_QA="$(mktemp -d "$PWD/.local/qa.XXXXXX")"
echo "$KEYTRACE_QA" > .local/last-qa
.build/KeyTraceQA.app/Contents/MacOS/KeyTrace
