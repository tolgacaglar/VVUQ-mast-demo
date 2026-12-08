#!/bin/bash
# Propagate the input uncertainties (stage uq): one flux match per slice and model on dual numbers. Needs the prepared
# inputs of run.sh. --resume makes a rerun skip the slices already done. ENSEMBLE=N (N >= 3) adds N sampled runs per
# slice as a check of the linear band; it multiplies the run time.
#
#   bash uq.sh
#   STOP=1 bash uq.sh                     # stop the running stage (finished slices are kept; rerun to continue)
#
# Further arguments go to run.jl. Settings: see common.sh.
source "$(dirname "${BASH_SOURCE[0]:-$0}")/common.sh"
launch uq --stage uq --resume --n_workers "$N_WORKERS" --ensemble "$ENSEMBLE" "$@"
