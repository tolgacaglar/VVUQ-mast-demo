#!/bin/bash
# Settings shared by run.sh, uq.sh, analyze.sh and status.sh. Every value can be set from outside, for example
#   WORK=/home/jovyan/work/_User-Persistent-Storage_CephBlock_/WORK_MAST_DEMO N_WORKERS=16 bash run.sh
set -euo pipefail

DEMO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)
WORKFLOW_DIR=$(cd "$DEMO_DIR/.." && pwd)                         # workflows/core_transport
source "$DEMO_DIR/env.sh"                                         # PERSIST, Julia and python locations

WORK=${WORK:-$PERSIST/WORK_MAST}                                  # --workdir
LIST=${LIST:-lists/mast_100.txt}
REFERENCE=${REFERENCE:-reference/mast_reference_metrics.csv}
N_WORKERS=${N_WORKERS:-24}                                        # worker processes of the run and uq stages
N_FETCH=${N_FETCH:-4}                                             # simultaneous fetches
ENSEMBLE=${ENSEMBLE:-0}                                           # uq stage: sampled runs per slice (0 = off, else >= 3)
FOREGROUND=${FOREGROUND:-0}                                       # 1 = wait for the stage and print its output

command -v julia >/dev/null || { echo "ERROR: julia not found; run setup.sh first" >&2; exit 1; }
mkdir -p "$WORK/logs"

# launch NAME ARGS...: run.jl with ARGS, in the background with a log in $WORK/logs (or in the foreground with
# FOREGROUND=1). Refuses to start when a launch of the same work folder is still running.
launch() {
    local name=$1; shift
    local pidfile=$WORK/logs/running.pid
    if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
        echo "ERROR: a stage is still running in $WORK (pid $(cat "$pidfile")); see: bash $DEMO_DIR/status.sh" >&2
        return 1
    fi
    local log=$WORK/logs/${name}_$(date +%Y%m%d_%H%M%S).log
    ln -sf "$log" "$WORK/logs/${name}_latest.log"
    cd "$WORKFLOW_DIR"
    local cmd=(julia --project=. run.jl "$LIST" --workdir "$WORK" "$@")
    echo "${cmd[*]}" > "$log"
    echo "### $name: ${cmd[*]}"
    echo "### log: $log"
    if [ "$FOREGROUND" = 1 ]; then
        echo $$ > "$pidfile"
        "${cmd[@]}" 2>&1 | tee -a "$log"
        rm -f "$pidfile"
    else
        nohup "${cmd[@]}" >> "$log" 2>&1 &
        echo $! > "$pidfile"
        echo "### started in the background (pid $!); progress: bash $DEMO_DIR/status.sh"
    fi
}
