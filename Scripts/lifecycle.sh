#!/bin/bash
source "$(dirname "$0")/environment.sh"
export KEYTRACE_LIFECYCLE=1 KEYTRACE_QA
KEYTRACE_QA="$(mktemp -d "$PWD/.local/qa.XXXXXX")"
echo "$KEYTRACE_QA" > .local/last-life
KEYTRACE_BENCH=1 Scripts/build.sh qa
.build/KeyTraceQA.app/Contents/MacOS/KeyTrace &
host=$!
while kill -0 "$host" 2>/dev/null; do
  ps -A -o ppid=,pid=,rss= | awk -v pid="$host" '$1 == pid || $2 == pid {rss+=$3; count++} END {if(count) print count, rss}' >> "$KEYTRACE_QA/rss.txt"
  sleep .25
done
wait "$host"
awk '$1==1 {last=$2; if($2 > max) max=$2} END {printf "Host alone, final %.2f MiB, sampled high %.2f MiB\n",last/1024,max/1024}' "$KEYTRACE_QA/rss.txt"
