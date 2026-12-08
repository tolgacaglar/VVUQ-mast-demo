#!/bin/bash
# Where everything lives: on the persistent volume, so that it survives a restart of the container. Read by every
# script of this folder and by the notebook; nothing has to be set by hand.
PERSIST=${PERSIST:-/home/jovyan/work/_User-Persistent-Storage_CephBlock_}

export JULIAUP_DEPOT_PATH=$PERSIST/juliaup               # juliaup and the Julia versions it installs
export JULIA_DEPOT_PATH=$PERSIST/julia_depot             # registries, packages, precompiled code, model files
export PATH="$PERSIST/juliaup/bin:$PATH"
# python of the MAST fetch: the python of the container, with numpy, xarray, zarr and s3fs (setup.sh installs them).
# Not on the persistent volume: those packages are many thousands of small files, slow to write and to delete there,
# and setup.sh reinstalls them in about a minute after a restart.
export VVUQ_MAST_PYTHON=python
export OPENBLAS_NUM_THREADS=1
