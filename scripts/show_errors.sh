#!/bin/sh
# Shows the error lines of build or test logs as one note on the run, readable without signing in.
# Use: sh scripts/show_errors.sh build.log [more.log]
cat "$@" | grep -E "error:|Fatal error" | sed "s|$PWD/||g" | sort -u | head -40 \
  | awk '{ gsub(/%/, "%25"); text = text $0 "%0A" } END { if (text) print "::error title=What went wrong::" text }'
