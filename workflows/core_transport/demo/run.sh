#!/bin/bash
# Fetch the MAST data, prepare the FUSE inputs and flux-match every slice with every model (stages fetch, prepare, run).
# Rerunning is safe: fetch and prepare skip what is there, and --resume makes run skip the slices already done.
#
#   bash run.sh                                  # the full list, in the background
#   STOP=1 bash run.sh                           # stop the running stage (finished slices are kept; rerun to continue)
#   WORK=/home/jovyan/work/_User-Persistent-Storage_CephBlock_/WORK_MAST_DEMO bash run.sh --shots 23394,23600     # a small run on two shots
#
# Further arguments go to run.jl. Settings: see common.sh.
source "$(dirname "${BASH_SOURCE[0]:-$0}")/common.sh"
# the fetch needs these python packages; after a restart of the container they are gone until setup.sh runs again
[ "$STOP" = 1 ] || $VVUQ_MAST_PYTHON -c "import numpy, xarray, zarr, s3fs" 2>/dev/null ||
    echo "WARNING: $VVUQ_MAST_PYTHON lacks numpy, xarray, zarr or s3fs: slices not yet fetched will fail; run: bash setup.sh" >&2
launch run --stage fetch,prepare,run --resume --n_workers "$N_WORKERS" --n_fetch "$N_FETCH" "$@"
