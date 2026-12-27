#!/bin/bash
source "$(dirname "$0")/environment.sh"
"${compiler[@]}" -O Sources/Core/*.swift Tests/*.swift -o .build/tests
.build/tests "$@"
