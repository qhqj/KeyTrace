#!/bin/bash
source "$(dirname "$0")/environment.sh"
# This is a regression alarm. Inspect changes to the adapter and schema in review as well.
if grep -REn '(URLSession|NWConnection|NSPasteboard|CGWindowList|keyGetUnicodeString|charactersIgnoringModifiers|\.characters\b|\.location\b|\.timestamp\b|post\(tap:|IOHIDValueGetTimeStamp|NSLog\(|print\()' Sources; then
  echo "Review unexpected potentially sensitive API or logging in application code." >&2
  exit 1
fi
if git ls-files | grep -Ei '(\.p12|\.pem|\.mobileprovision|\.sqlite([a-z-]*)?|\.db|\.env|\.cer|\.key)$'; then
  echo "Sensitive file is tracked." >&2
  exit 1
fi
echo "PASS source privacy regression scan"

