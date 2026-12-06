# MAST core transport demo

Scripts and a notebook that run the [core transport workflow](../README.md) on the 100 MAST time slices of
`lists/mast_100.txt` and show the results. The slow steps run from the scripts in this folder, ahead of time; the
notebook `mast_demo.ipynb` shows the commands, the time each stage took and the results, and can also run a two-slice
version live.

MAST data is public (FAIR MAST archive). Nothing here needs credentials.

## Where everything is

Everything lives on the persistent volume, so that it survives a restart of the container. The location is set once, in
[`env.sh`](env.sh): `PERSIST=/home/jovyan/work/_User-Persistent-Storage_CephBlock_` (override it with
`PERSIST=... bash <script>`).

```
$PERSIST/
├── VVUQ-mast-demo/             this repository (clone it here)
├── juliaup/                    Julia
├── julia_depot/                registries, FUSE and its packages, precompiled code, downloaded model files
├── python_env/                 python of the MAST fetch
├── logs/setup.log              log of setup.sh
├── WORK_MAST/                  the full run: raw data, prepared inputs, results, analysis, manifests, logs/
└── WORK_MAST_LIVE_<time>/      one per live demo in the notebook
```

## What it needs

- A Linux container with `bash`, `curl`, `git`, `python` (3, with `venv` and `pip`) and a Jupyter installation, and
  access to the internet (Julia, the Julia registries and packages, the FAIR MAST archive).
- Julia 1.11 or newer and FUSE 1.2 or newer; `setup.sh` installs them.
- CPUs: the `run` and `uq` stages use `N_WORKERS` worker processes (default 24). The reference timings of the workflow
  were measured on one 128-core node with 60 workers. The memory of one worker is not documented: watch it on the
  first run (`free -g` or `ps -C julia -o rss`) and lower `N_WORKERS` if the container runs out of memory.
- No GPU.

## Steps to run before the notebook

Run the commands from this folder, inside the container:

```bash
cd /home/jovyan/work/_User-Persistent-Storage_CephBlock_/VVUQ-mast-demo/workflows/core_transport/demo
```

Each script starts its stage in the background and writes a log; `bash status.sh` shows the progress. A stage refuses
to start while another one is running in the same work folder, so wait for `running: nothing` between steps.

### 1. Setup (once)

```bash
bash setup.sh
tail -f /home/jovyan/work/_User-Persistent-Storage_CephBlock_/logs/setup.log     # until "### setup finished"
```

Installs Julia (juliaup), adds the FUSE registry (FUSE is not in the General registry), installs and precompiles the
workflow environment, checks that `using FUSE, VVUQ` loads, and creates the python environment of the MAST fetch. The
FUSE install is the slowest step of the whole demo. Rerunning is safe: every step skips what is there.

### 2. Fetch, prepare and flux-match: `run.sh`

```bash
bash run.sh
bash status.sh
```

Stages `fetch` (download of each slice from the archive; the slowest part is the network), `prepare` (profile fits and
FUSE inputs) and `run` (flux match of every slice with every model). The first run also downloads the surrogate models
of the neoclassical transport, once.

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

```bash
jupyter lab --no-browser --ip 0.0.0.0 --port 8888
```

Open `mast_demo.ipynb` and run it from top to bottom (the container needs the port published, for example
`-p 8888:8888`). Start Jupyter from this folder, or open the notebook from it: the notebook finds the scripts through
the current folder.

The cells that run a stage only print their command, unless `RUN_LIVE=1` is set; section 2 runs the two-slice live
demo. Run it once beforehand to know how long it takes, and check that the archive is reachable from the network you
present on.

For a copy that opens without Jupyter: `jupyter nbconvert --to html --execute mast_demo.ipynb`.

## Options

Set them in front of a script, for example `N_WORKERS=12 bash run.sh`. Any further arguments go to `run.jl`
(from `workflows/core_transport`, `julia --project=. run.jl --help` lists them).

| Variable | Default | Meaning |
|---|---|---|
| `PERSIST` | `/home/jovyan/work/_User-Persistent-Storage_CephBlock_` | the persistent volume |
| `WORK` | `$PERSIST/WORK_MAST` | work folder of the run |
| `LIST`, `REFERENCE` | `lists/mast_100.txt`, `reference/mast_reference_metrics.csv` | slice list and reference errors (relative to `workflows/core_transport`) |
| `N_WORKERS` | 24 | worker processes of `run` and `uq` |
| `N_FETCH` | 4 | simultaneous downloads |
| `ENSEMBLE` | 0 | sampled runs per slice in `uq` (0 = off, else at least 3) |
| `FOREGROUND` | 0 | 1 = wait for the stage and print its output |

A small test on two slices, in a separate work folder:
`WORK=/home/jovyan/work/_User-Persistent-Storage_CephBlock_/WORK_MAST_DEMO bash run.sh --shots 23394,23600`.

## If something stops

- Rerun the same script with the same `WORK`. `fetch` and `prepare` skip finished slices, and `run` and `uq` use
  `--resume`, so only the missing cases are redone.
- The log of every launch is `WORK_MAST/logs/<stage>_<time>.log`; `<stage>_latest.log` is the newest one.
- A fetch or prepare that failed leaves a line with `FAILED` in `WORK_MAST/status/`.
- If the container ran out of memory or was killed during `run` or `uq`, lower `N_WORKERS` and rerun.
- `running: nothing` while a stage should be running means it has stopped: read the end of its log.
- `julia: command not found` in a new shell: the scripts load `env.sh` themselves; in your own shell run
  `source env.sh`.

## Files

| File | Content |
|---|---|
| `env.sh` | locations on the persistent volume, Julia and python paths |
| `common.sh` | settings and the background launcher shared by the scripts |
| `setup.sh` | installation |
| `run.sh`, `uq.sh`, `analyze.sh` | the stages |
| `status.sh` | progress of the work folder |
| `mast_demo.ipynb` | the notebook |
