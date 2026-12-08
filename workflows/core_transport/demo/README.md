# MAST core transport demo

Scripts and a notebook that run the [core transport workflow](../README.md) on the 100 MAST time slices of
`lists/mast_100.txt` and show the results. The steps below run from the scripts in this folder, ahead of time; the
notebook `mast_demo.ipynb` then reads the work folder and shows the time each stage took, the results and the run
manifest. It runs no stage itself.

MAST data is public (FAIR MAST archive). Nothing here needs credentials.

## Where everything is

Everything lives on the persistent volume, so that it survives a restart of the container. The location is set once, in
[`env.sh`](env.sh): `PERSIST=/home/jovyan/work/_User-Persistent-Storage_CephBlock_` (override it with
`PERSIST=... bash <script>`). The one exception is the python packages of the MAST fetch (numpy, xarray, zarr,
s3fs): they go to the python of the container, because they are many thousands of small files, slow to write and
to delete on the persistent volume. After a restart `bash setup.sh` reinstalls them in about a minute; they are
needed only to fetch slices that are not yet in `WORK_MAST/raw/`.

```
$PERSIST/
├── VVUQ-mast-demo/             this repository (clone it here)
├── juliaup/                    Julia
├── julia_depot/                registries, FUSE and its packages, precompiled code, downloaded model files
├── logs/setup.log              log of setup.sh
├── WORK_MAST/                  the full run: raw data, prepared inputs, results, analysis, manifests, logs/
```

## What it needs

- A Linux container with `bash`, `curl`, `git`, `python` (3, with `pip`) and JupyterLab (the platform provides it),
  and access to the internet (Julia, the Julia registries and packages, the FAIR MAST archive).
- Julia 1.11 or newer and FUSE 1.2 or newer; `setup.sh` installs them.
- 32 CPUs and 128 GB of memory: a full run with the default 24 workers used about 80 GB. The `run` and `uq` stages
  use `N_WORKERS` worker processes; with less memory, lower `N_WORKERS` (memory use: `free -g` or `ps -C julia -o rss`).
- No GPU.

## Steps to run before the notebook

Run the commands from this folder, inside the container:

```bash
cd /home/jovyan/work/_User-Persistent-Storage_CephBlock_/VVUQ-mast-demo/workflows/core_transport/demo
```

Each script starts its stage in the background and writes a log; `bash status.sh` shows the progress. A stage refuses
to start while another one is running in the same work folder, or while `setup.sh` is running, so wait for
`running: nothing` (and no `setup:` line) between steps.

### 1. Setup (once)

```bash
bash setup.sh
tail -f /home/jovyan/work/_User-Persistent-Storage_CephBlock_/logs/setup.log     # until "### setup finished"
```

`bash status.sh` also shows it: which of the 4 steps setup is on while it runs, and the step where it stopped if it
failed. `STOP=1 bash setup.sh` stops it.

Installs Julia (juliaup), adds the FUSE registry (FUSE is not in the General registry), installs and precompiles the
workflow environment, checks that `using FUSE, VVUQ` loads, and installs the python packages of the MAST fetch into
the python of the container. The FUSE install is the slowest step of the whole demo. Rerunning is safe: every step
skips what is there, so after a restart of the container it only reinstalls the python packages.

### 2. Fetch, prepare and flux-match: `run.sh`

```bash
bash run.sh
bash status.sh
```

Stages `fetch` (download of each slice from the archive, 24 at a time, set by `N_FETCH`; the slowest part is the
network), `prepare` (profile fits and FUSE inputs) and `run` (flux match of every slice with every model). The first
run also downloads the surrogate models of the neoclassical transport, once.

### 3. Uncertainty propagation: `uq.sh`

```bash
bash uq.sh
bash status.sh
```

One flux match per slice and model on dual numbers, which gives the derivative of every prediction with respect to each
uncertain input. `ENSEMBLE=N bash uq.sh` (N of at least 3) adds N sampled runs per slice as a check of the linear band;
it multiplies the run time. Needs step 2 to have finished.

### 4. Analysis: `analyze.sh`

```bash
FOREGROUND=1 bash analyze.sh
```

Takes about a minute. Prints the summary table (slices listed, prepared, run and flux-matched; mean errors; the errors
of the reference runs on the same slices) and writes the tables and figures to `WORK_MAST/analysis/<setup>/`. Rerunning
it rewrites that folder. It can run without step 3; the uncertainty figures are then missing.

### 5. Open the notebook

In the JupyterLab of the workspace, open `mast_demo.ipynb` from this folder and run all cells. It reads
`$PERSIST/WORK_MAST`; it needs only python with pandas and matplotlib (`setup.sh` installs them when the image lacks
them), not Julia. After a restart of the container nothing has to be run again: the results are on the persistent
volume.

## Options

Set them in front of a script, for example `N_WORKERS=12 bash run.sh`. Any further arguments go to `run.jl`
(from `workflows/core_transport`, `julia --project=. run.jl --help` lists them).

| Variable | Default | Meaning |
|---|---|---|
| `PERSIST` | `/home/jovyan/work/_User-Persistent-Storage_CephBlock_` | the persistent volume |
| `WORK` | `$PERSIST/WORK_MAST` | work folder of the run |
| `LIST`, `REFERENCE` | `lists/mast_100.txt`, `reference/mast_reference_metrics.csv` | slice list and reference errors (relative to `workflows/core_transport`) |
| `N_WORKERS` | 24 | worker processes of `run` and `uq` |
| `N_FETCH` | 24 | simultaneous downloads |
| `ENSEMBLE` | 0 | sampled runs per slice in `uq` (0 = off, else at least 3) |
| `FOREGROUND` | 0 | 1 = wait for the stage and print its output |
| `STOP` | 0 | 1 = stop the stage running in `WORK` (any of them), with all its processes, instead of starting one; `STOP=1 bash setup.sh` stops a running setup |

A small test on two slices, in a separate work folder:
`WORK=/home/jovyan/work/_User-Persistent-Storage_CephBlock_/WORK_MAST_DEMO bash run.sh --shots 23394,23600`.

## If something stops

To stop a stage yourself: `STOP=1 bash run.sh` (`uq.sh` or `analyze.sh` work the same: any of them stops the stage
that is running in `WORK`, and says which one it was). It stops the stage, its Julia workers and the downloads, and
removes the unfinished downloads; finished results are kept, and rerunning the same script continues from them.

- Rerun the same script with the same `WORK`. `fetch` and `prepare` skip finished slices, and `run` and `uq` use
  `--resume`, so only the missing cases are redone.
- The log of every launch is `WORK_MAST/logs/<stage>_<time>.log`; `<stage>_latest.log` is the newest one.
- A fetch or prepare that failed leaves a line with `FAILED` in `WORK_MAST/status/`.
- If the container ran out of memory or was killed during `run` or `uq`, lower `N_WORKERS` and rerun.
- `running: nothing` while a stage should be running means it has stopped: read the end of its log.
- `Package VVUQ ... is required but does not seem to be installed` in the log of a stage: setup has not run, or did not
  finish, in this clone of the repository. Run `bash setup.sh` and wait for `### setup finished`.
- `setup.sh is still running`: a stage was started during setup. Wait for `### setup finished`, then start it again.
- `run.sh` warns that python lacks numpy, xarray, zarr or s3fs: the container was restarted since the last setup.
  Run `bash setup.sh` (about a minute) before fetching new slices.
- `julia: command not found` in a new shell: the scripts load `env.sh` themselves; in your own shell run
  `source env.sh`.

## Files

| File | Content |
|---|---|
| `env.sh` | locations on the persistent volume, Julia paths, python of the fetch |
| `common.sh` | settings and the background launcher shared by the scripts |
| `setup.sh` | installation |
| `run.sh`, `uq.sh`, `analyze.sh` | the stages |
| `status.sh` | progress of setup and of the work folder |
| `mast_demo.ipynb` | the notebook |
