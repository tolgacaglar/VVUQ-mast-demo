#!/bin/bash
# Install everything the workflow needs: Julia (juliaup), the FUSE registry, the core_transport environment (FUSE and
# its packages, precompiled) and the python packages of the MAST fetch and the notebook. Everything goes to the
# persistent volume (env.sh). Rerunning is safe: every step skips what is there; after a restart of the container it
# only restores the notebook packages, if the image lacks them.
#
# The install of FUSE takes long, so it runs in the background with a log, like the other scripts:
#   bash setup.sh                 # log in $PERSIST/logs/setup.log
#   FOREGROUND=1 bash setup.sh    # wait and print the output
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)
self=$here/setup.sh
WORKFLOW_DIR=$(cd "$here/.." && pwd)
source "$here/env.sh"
mkdir -p "$PERSIST/logs"
LOG=$PERSIST/logs/setup.log
pidfile=$PERSIST/logs/setup.pid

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
# MAST fetch: its own environment on the persistent volume
if [ ! -x "$VVUQ_MAST_PYTHON" ]; then
    python -m venv "$PERSIST/python_env"
fi
"$VVUQ_MAST_PYTHON" -c "import numpy, xarray, zarr, s3fs" 2>/dev/null || "$VVUQ_MAST_PYTHON" -m pip install numpy xarray zarr s3fs
# notebook: the packages of the Jupyter kernel (already in most Jupyter images)
python -c "import pandas, matplotlib" 2>/dev/null || python -m pip install pandas matplotlib
echo "python of the fetch: $("$VVUQ_MAST_PYTHON" --version), of the notebook: $(python --version)"

rm -f "$pidfile"
echo "### setup finished"
