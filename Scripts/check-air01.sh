#!/bin/bash
source "$(dirname "$0")/environment.sh"
"${compiler[@]}" -O -D QA Sources/Core/*.swift Sources/Capture/*.swift Tests/Hardware/AirCheck.swift -o .build/AirCheck
.build/AirCheck
