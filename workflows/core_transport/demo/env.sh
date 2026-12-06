#!/bin/bash
# Where everything lives: on the persistent volume, so that it survives a restart of the container. Read by every
# script of this folder and by the notebook; nothing has to be set by hand.
PERSIST=${PERSIST:-/home/jovyan/work/_User-Persistent-Storage_CephBlock_}

export JULIAUP_DEPOT_PATH=$PERSIST/juliaup               # juliaup and the Julia versions it installs
export JULIA_DEPOT_PATH=$PERSIST/julia_depot             # registries, packages, precompiled code, model files
export PATH="$PERSIST/juliaup/bin:$PATH"
export VVUQ_MAST_PYTHON=$PERSIST/python_env/bin/python   # python of the MAST fetch
export OPENBLAS_NUM_THREADS=1
