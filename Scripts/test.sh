#!/bin/bash
source "$(dirname "$0")/environment.sh"
"${compiler[@]}" -O -D QA Sources/Core/*.swift Sources/Capture/*.swift Tests/*.swift -o .build/tests
.build/tests "$@"
