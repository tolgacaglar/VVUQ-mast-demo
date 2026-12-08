#!/bin/bash
# Install everything the workflow needs: Julia (juliaup), the FUSE registry, the core_transport environment (FUSE and
# its packages, precompiled) and the python packages of the MAST fetch and the notebook. Julia and FUSE go to the
# persistent volume (env.sh); the python packages go to the python of the container. Rerunning is safe: every step
# skips what is there; after a restart of the container it only restores the python packages, if the image lacks them.
#
# The install of FUSE takes long, so it runs in the background with a log, like the other scripts:
#   bash setup.sh                 # log in $PERSIST/logs/setup.log; progress also in: bash status.sh
#   FOREGROUND=1 bash setup.sh    # wait and print the output
#   STOP=1 bash setup.sh          # stop a running setup; rerun bash setup.sh to continue
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)
self=$here/setup.sh
WORKFLOW_DIR=$(cd "$here/.." && pwd)
source "$here/env.sh"
mkdir -p "$PERSIST/logs"
LOG=$PERSIST/logs/setup.log
pidfile=$PERSIST/logs/setup.pid

# descendants PID: all child processes of PID, their children and so on (julia, pip, curl)
descendants() {
    local c
    for c in $(pgrep -P "$1" || true); do echo "$c"; descendants "$c"; done
}

if [ "${STOP:-0}" = 1 ]; then
    if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
        pid=$(cat "$pidfile")
        pids="$pid $(descendants "$pid")"        # collected first: once the main process is gone they are orphans
        echo "### stopping setup: pid $pid and $(($(echo $pids | wc -w) - 1)) child process(es)"
        kill $pids 2>/dev/null || true
        for i in $(seq 30); do                  # up to 30 s to exit, then forced
            kill -0 $pids 2>/dev/null || break
            sleep 1
        done
        kill -9 $pids 2>/dev/null || true
        echo "### setup stopped; rerun bash setup.sh to continue (it skips what is done)"
    else
        echo "setup is not running"
    fi
    rm -f "$pidfile"
    exit 0
fi

if [ "${FOREGROUND:-0}" != 1 ]; then
    if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
        echo "ERROR: setup is still running (pid $(cat "$pidfile")); log: $LOG" >&2
        exit 1
    fi
    FOREGROUND=1 nohup bash "$self" > "$LOG" 2>&1 &
    echo $! > "$pidfile"
    echo "### setup started in the background (pid $!); progress: tail -f $LOG"
    exit 0
fi

echo "### 1/4 Julia in $PERSIST/juliaup"
if [ ! -x "$PERSIST/juliaup/bin/julia" ]; then
    # official installer (juliaup); --path puts it on the persistent volume instead of ~/.juliaup. No change to
    # ~/.bashrc (env.sh sets the PATH) and no self-update, so that the versions stay as installed.
    curl -fsSL https://install.julialang.org | sh -s -- --yes --default-channel 1.11 --path "$PERSIST/juliaup" \
        --add-to-path=no --background-selfupdate=0 --startup-selfupdate=0
fi
julia --version

echo "### 2/4 registries in $JULIA_DEPOT_PATH (FUSE is in FuseRegistry, not in General)"
julia --startup-file=no -e '
    using Pkg
    have = [r.name for r in Pkg.Registry.reachable_registries()]
    "FuseRegistry" in have || Pkg.Registry.add(RegistrySpec(url="https://github.com/ProjectTorreyPines/FuseRegistry.jl.git"))
    "General" in have || Pkg.Registry.add("General")
    println("registries: ", join([r.name for r in Pkg.Registry.reachable_registries()], ", "))'

echo "### 3/4 workflow environment (the long step)"
cd "$WORKFLOW_DIR"
julia --project=. --startup-file=no -e 'using Pkg; Pkg.develop(path="../.."); Pkg.instantiate(); Pkg.precompile()'
julia --project=. --startup-file=no -e 'using FUSE, VVUQ; println("FUSE ", pkgversion(FUSE), ", VVUQ ", pkgversion(VVUQ))'

echo "### 4/4 python"
# the python of the container (env.sh), not the persistent volume: numpy, xarray, zarr and s3fs for the MAST fetch,
# pandas and matplotlib for the notebook. Installs only what is missing (most Jupyter images have some of them).
need=""
for m in numpy xarray zarr s3fs pandas matplotlib; do
    "$VVUQ_MAST_PYTHON" -c "import $m" 2>/dev/null || need="$need $m"
done
[ -z "$need" ] || "$VVUQ_MAST_PYTHON" -m pip install $need
echo "python: $("$VVUQ_MAST_PYTHON" --version), installed now:${need:- nothing}"

rm -f "$pidfile"
echo "### setup finished"
