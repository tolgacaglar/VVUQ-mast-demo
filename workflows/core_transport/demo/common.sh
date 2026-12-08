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
STOP=${STOP:-0}                                                   # 1 = stop the stage running in $WORK instead

mkdir -p "$WORK/logs"

# descendants PID: all child processes of PID, their children and so on (the Julia workers and the fetch downloads)
descendants() {
    local c
    for c in $(pgrep -P "$1" || true); do echo "$c"; descendants "$c"; done
}

# stop_stage: stop the stage running in $WORK (run, uq or analyze, whichever script started it) with all its processes,
# and remove the unfinished downloads. Finished results are kept; rerunning the same script continues from them.
stop_stage() {
    local pidfile=$WORK/logs/running.pid pid pids i running
    if ! { [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; }; then
        echo "nothing is running in $WORK"
        rm -f "$pidfile" "$WORK/logs/running.name"
        return 0
    fi
    running=$(cat "$WORK/logs/running.name" 2>/dev/null || echo stage)
    {
        pid=$(cat "$pidfile")
        pids="$pid $(descendants "$pid")"        # collected first: once the main process is gone they are orphans
        echo "### stopping $running: pid $pid and $(($(echo $pids | wc -w) - 1)) child process(es)"
        kill $pids 2>/dev/null || true
        for i in $(seq 30); do                  # up to 30 s to exit, then forced
            kill -0 $pids 2>/dev/null || break
            sleep 1
        done
        kill -9 $pids 2>/dev/null || true
    }
    rm -f "$pidfile" "$WORK/logs/running.name"
    rm -rf "$WORK"/raw/jl_*                       # unfinished downloads of the fetch stage
    echo "### $running stopped; finished results are kept. Rerun bash $running.sh to continue."
}

# launch NAME ARGS...: run.jl with ARGS, in the background with a log in $WORK/logs (or in the foreground with
# FOREGROUND=1). Refuses to start when a launch of the same work folder is still running. With STOP=1 it stops the
# running stage instead, whichever it is.
launch() {
    local name=$1; shift
    local pidfile=$WORK/logs/running.pid
    if [ "$STOP" = 1 ]; then
        stop_stage
        return
    fi
    if [ -f "$PERSIST/logs/setup.pid" ] && kill -0 "$(cat "$PERSIST/logs/setup.pid")" 2>/dev/null; then
        echo "ERROR: setup.sh is still running; wait for \"### setup finished\" in $PERSIST/logs/setup.log" >&2
        return 1
    fi
    command -v julia >/dev/null || { echo "ERROR: julia not found; run setup.sh first" >&2; return 1; }
    if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
        echo "ERROR: a stage is still running in $WORK (pid $(cat "$pidfile")); see: bash $DEMO_DIR/status.sh" >&2
        return 1
    fi
    echo "$name" > "$WORK/logs/running.name"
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
        rm -f "$pidfile" "$WORK/logs/running.name"
    else
        nohup "${cmd[@]}" >> "$log" 2>&1 &
        echo $! > "$pidfile"
        echo "### started in the background (pid $!); progress: bash $DEMO_DIR/status.sh"
    fi
}
