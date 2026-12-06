#!/bin/bash
# Install everything the workflow needs, once per machine or container: Julia (juliaup), the FUSE registry, the
# core_transport environment (FUSE and its packages, precompiled) and the python packages of the MAST fetch and the
# notebook. Rerunning is safe: every step skips what is there.
#
# The install of FUSE takes long, so it runs in the background with a log, like the other scripts:
#   bash setup.sh                 # log in ~/vvuq_setup.log
#   FOREGROUND=1 bash setup.sh    # wait and print the output
#
# Julia and its packages go to ~/.juliaup and ~/.julia: keep them on a persistent volume.
set -euo pipefail
self=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/setup.sh
WORKFLOW_DIR=$(cd "$(dirname "$self")/.." && pwd)
LOG=${SETUP_LOG:-$HOME/vvuq_setup.log}
pidfile=$HOME/.vvuq_setup.pid

if [ "${FOREGROUND:-0}" != 1 ]; then
    if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
        echo "ERROR: setup is still running (pid $(cat "$pidfile")); log: $LOG" >&2
        exit 1
    fi
    FOREGROUND=1 nohup bash "$self" > "$LOG" 2>&1 &
    echo $! > "$pidfile"
    echo "### setup started in the background (pid $!); progress: tail $LOG"
    exit 0
fi

echo "### 1/4 Julia"
command -v julia >/dev/null || export PATH="$HOME/.juliaup/bin:$PATH"
if ! command -v julia >/dev/null; then
    curl -fsSL https://install.julialang.org | sh -s -- -y --default-channel 1.11   # official installer
    export PATH="$HOME/.juliaup/bin:$PATH"
fi
julia --version

echo "### 2/4 registries (FUSE is in FuseRegistry, not in General)"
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

echo "### 4/4 python packages (MAST fetch: numpy xarray zarr s3fs; notebook: pandas matplotlib jupyter)"
missing=()
for p in numpy xarray zarr s3fs pandas matplotlib jupyter; do
    python -c "import $p" 2>/dev/null || missing+=("$p")
done
if [ ${#missing[@]} -gt 0 ]; then
    python -m pip install "${missing[@]}"
fi
echo "python: $(python --version)"

rm -f "$pidfile"
echo "### setup finished"
