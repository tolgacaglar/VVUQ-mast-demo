#!/bin/bash
# Progress of the work folder: whether a stage is running, how far each stage got, and the end of the latest log.
#
#   bash status.sh
source "$(dirname "${BASH_SOURCE[0]:-$0}")/common.sh"
count() { find "$@" 2>/dev/null | wc -l | tr -d ' '; }

n_list=$(grep -c '^MAST' "$WORKFLOW_DIR/$LIST" || true)
setup_pid=$PERSIST/logs/setup.pid
if [ -f "$setup_pid" ] && kill -0 "$(cat "$setup_pid")" 2>/dev/null; then
    echo "setup:   running (pid $(cat "$setup_pid")); $(grep '^### ' "$PERSIST/logs/setup.log" | tail -1)"
    echo "         progress: tail -f $PERSIST/logs/setup.log"
elif [ -f "$PERSIST/logs/setup.log" ] && ! grep -q '^### setup finished' "$PERSIST/logs/setup.log"; then
    echo "setup:   stopped before finishing, at $(grep '^### [0-9]' "$PERSIST/logs/setup.log" | tail -1 | cut -c5-)"
    echo "         (failed or stopped; if it failed, see the first ERROR in $PERSIST/logs/setup.log); rerun: bash setup.sh"
fi
pidfile=$WORK/logs/running.pid
if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
    echo "running: $(cat "$WORK/logs/running.name" 2>/dev/null || echo stage) (pid $(cat "$pidfile")), $(pgrep -c julia || true) julia process(es), $(pgrep -fc build_mast_raw || true) fetch(es)"
else
    echo "running: nothing"
fi
echo "work folder: $WORK ($n_list slices listed)"
echo "  fetched:   $(count "$WORK/raw" -name 'mast_raw_*.json')"
echo "  prepared:  $(count "$WORK/db/fuse_prepared_inputs" -name 'ods_*.json')"
echo "  failed:    $(grep -l FAILED "$WORK"/status/*.txt 2>/dev/null | wc -l | tr -d ' ') (fetch and prepare; see $WORK/status/)"
for d in "$WORK"/results/*/; do
    [ -d "$d" ] && echo "  run   $(basename "$d"): $(count "$d" -name 'result_dd_*.json') slice x model results"
done
for d in "$WORK"/uq/*/*/; do
    [ -d "$d" ] && echo "  uq    $(basename "$(dirname "$d")")/$(basename "$d"): $(count "$d" -name '*.json') slices"
done
for d in "$WORK"/analysis/*/; do
    [ -f "$d/metrics.json" ] && echo "  analysis: $d (metrics.json from $(date -r "$d/metrics.json" '+%F %T'))"
done
# logs of run.sh, uq.sh and analyze.sh (the fetch stage writes one log per slice into the same folder)
latest=$(ls -t "$WORK"/logs/{run,uq,analyze}_20[0-9][0-9][0-9][0-9][0-9][0-9]_*.log 2>/dev/null | head -1 || true)
if [ -n "$latest" ]; then
    echo; echo "--- end of $latest"; tail -n "${LINES_SHOWN:-8}" "$latest"
fi
