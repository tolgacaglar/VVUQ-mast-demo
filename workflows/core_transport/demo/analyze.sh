#!/bin/bash
# Acceptance, error tables against the reference runs, and figures (stage analyze), from the results of run.sh and, if
# present, uq.sh. About a minute; it rewrites $WORK/analysis/<setup>/ every time.
#
#   bash analyze.sh                       # in the background
#   FOREGROUND=1 bash analyze.sh          # wait and print the summary table
#   STOP=1 bash analyze.sh                # stop the running stage
#
# Further arguments go to run.jl. Settings: see common.sh.
source "$(dirname "${BASH_SOURCE[0]:-$0}")/common.sh"
launch analyze --stage analyze --reference "$REFERENCE" "$@"
