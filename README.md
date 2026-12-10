# Bayesian Filtering — OrbitData

Twelve MATLAB/Simulink filter variants for six-state orbital estimation, with shared simulation, Monte Carlo, plotting, and statistical-analysis workflows. This checkout is the standalone `bayesianFiltering-OrbitData` repository; the local branch is `AllFilters`. See [Git checkout and publishing](#git-checkout-and-publishing).

The `LPF` folder names refer to the linearized discrete parameter-flow (DPF) filters discussed in the report. `PF` is the Cartesian-measurement parameter-flow filter, not a particle filter.

See [Repository maintenance](documentation/RepositoryMaintenance.md) for coding conventions, data-retention guidance, the latest cleanup, and remaining reproducibility improvements.

## Available filters

| Folder | Implementation | Source commit | Measurement pulse period |
| --- | --- | --- | --- |
| KF | Basic six-state linear Kalman filter | 040ff53 | 60 s |
| EKF | Basic EKF, without editing or underweighting | Derived from EKF_Underweight model | 60 s |
| EKF_PriorMeasEdit | EKF with prior-innovation editing | 52f9356 | 60 s |
| EKF_Underweight | EKF with underweighting, without editing | Derived from EKF_PriorEditAndUnderweight | 60 s |
| EKF_PriorEditAndUnderweight | EKF with prior editing and underweighting | 2266f41 | 60 s |
| PF | Basic six-state parameter-flow filter | c1c58c0 | 60 s |
| LPF | Basic LPF without editing or underweighting | Derived from LPF_Underweight | 60 s |
| LPF_PriorMeasEdit | LPF with prior-innovation editing | 2266f41 | 60 s |
| LPF_PostMeasEdit | LPF with post-residual editing | 52f9356 | 60 s |
| LPF_Underweight | LPF with underweighting, without editing | Derived from LPF_PriorEditAndUnderweight | 60 s |
| LPF_PriorEditAndUnderweight | LPF with prior editing and underweighting | 2266f41 | 60 s |
| LPF_PostEditAndUnderweight | LPF with post editing and underweighting | Derived from LPF_PostMeasEdit and LPF_Underweight | 60 s |

Historical provenance is recorded in `filter_registry.json` and each filter README. Current saved models use standardized comparison settings described in [PairedFilterExperiment.md](documentation/PairedFilterExperiment.md). Historical results may use earlier settings; matching seed numbers alone does not establish that old runs have identical inputs.

## Layout

Each filters/<ID>/ folder contains its uniquely named MATLAB System object and Simulink model, analysis entry points, a README, and results/csv, results/plots, results/monte_carlo. Shared algorithms for reading/exporting/plotting data live in shared/analysis; dynamics and workflow functions live in shared. Orbit inputs remain in orbitGeneration. Comparisons write to comparisons/ only when requested.

The checkout contains saved batch summaries, comparisons, and plots, as well as locally available diagnostic outputs. Empty directories use `.gitkeep`. Older PDF/DOCX references in `documentation/` describe earlier designs and layouts; use this README and the [LPF workflow](documentation/LinearizedParameterFlowWorkflow.md) for commands. Unfinished `TleTxtToCsv` and skeletons are archived in `documentation/templates` and are not added to the MATLAB path.

### Data required by a fresh checkout

The saved models read `orbitGeneration/tleFiles/propagatedOrbits/allOrbits_firstBatchTest.csv` and select `CatalogNumber == 5` (Vanguard 1). Propagated orbit CSVs are excluded from Git and archived separately as release assets; restore the required CSV to that location before running a model. [orbit-archive-manifest.csv](documentation/orbit-archive-manifest.csv) records the archived filenames, sizes, and SHA-256 hashes. The orbit-generation scripts can generate data, but regeneration is not a guarantee of reproducing the archived input exactly.

New raw simulation CSVs in ordinary output and per-trial folders are ignored by Git; some older ordinary CSVs remain tracked. A fresh clone therefore does not necessarily contain every local run. Tracked CSVs use Git LFS: ensure their actual contents have been fetched, rather than leaving LFS pointer files. Summary-only Monte Carlo batches support aggregate analysis, but cannot reconstruct individual trajectories or pseudotime histories.

## Run from MATLAB R2024b

Open this repository as your MATLAB current folder, with MATLAB R2024b and Simulink available and the required orbit CSV restored, then:

```matlab
setupFilteringPaths

% Full run using the model's saved duration and tuning:
[out, analysis] = runLPF_PriorMeasEdit();

% Short run with a separate output folder:
[out, analysis] = runLPF_PriorMeasEdit( ...
    StopTime="1201", ResultsFolder=fullfile(pwd,"validation-output","LPF"));

% Replot this filter's ordinary saved CSVs:
analyzeLPF_PriorMeasEdit();

% Ten 24-hour Monte Carlo trials; compact per-trial summaries by default:
summary = runLPF_PriorMeasEditMonteCarlo(10, StopTime="86400", BaseSeed=10000);

% Comparison of already-generated runs; input equivalence is reported:
comparison = compareAllFilters(["LPF_PriorMeasEdit","LPF_PriorEditAndUnderweight"]);
```

Every filter has `run<ID>`, `analyze<ID>`, and `run<ID>MonteCarlo` entry points in its `analysis` folder. Replace `<ID>` with the exact folder name in the table above (for example, `runLPF_PostMeasEditMonteCarlo`). Shared entry points also accept an explicit ID: `allFiltersRun`, `allFiltersAnalyze`, and `allFiltersMonteCarlo`.

Single-run options are StopTime, ResultsFolder, SaveOutputs, MakePlots, and Seed. Defaults preserve the model's saved stop time and random-source settings; passing Seed deliberately overrides random seeds for a reproducible test. Loaded unsaved models are rejected without being saved or closed. Models loaded by the runner are closed without saving. The model's StopFcn is disabled during wrapper runs; the returned SimulationOutput is exported explicitly, avoiding stale base-workspace output. Direct Simulink Run retains an adapted StopFcn using the model's configured out variable.

## Output and Monte Carlo behavior

Ordinary runs export the family-specific state, measurement, covariance, innovation, gain, residual, and available pseudotime CSVs; their analysis generates plots and summaries under `results/plots`. By default, a Monte Carlo trial temporarily exports its CSVs to compute RMSE and editing outcomes, then removes its trial folder after writing a row in the batch `summary.csv`. The batch retains `summary.csv`, `aggregate.csv`, `metadata.json`, and an optional `rmse.png`. Its summary includes position and velocity RMSE, maximum position error, the four correct/incorrect inclusion and exclusion counts, seed, success, and failure message. `RunFolder` identifies the trial's original temporary path, which is removed by default. Set `SaveTrialCSVs=true` to retain complete trial data for diagnostics or later replotting. The runner counts failed trials explicitly and reports mean per-run RMSE (not pooled RMSE); this common summary is not a drop-in replacement for historical branch-specific Monte Carlo summaries.

### Find and reopen results

| Action | MATLAB command or location |
| --- | --- |
| Open an ordinary plot | `plots = dir(fullfile(pwd,"filters","LPF_PriorMeasEdit","results","plots","*.png")); open(fullfile(plots(1).folder,plots(1).name))` after the filter has generated at least one plot |
| List ordinary CSVs | `dir(fullfile(pwd,"filters","LPF_PriorMeasEdit","results","csv","*.csv"))` |
| Regenerate ordinary plots from existing CSVs | `analyzeLPF_PriorMeasEdit()`; this reads that filter's ordinary `results/csv` |
| Find Monte Carlo batches | `dir(fullfile(pwd,"filters","LPF_PriorMeasEdit","results","monte_carlo"))` |
| Inspect a Monte Carlo run | Open `results/monte_carlo/<batch>/summary.csv`; for a batch created with `SaveTrialCSVs=true`, also inspect `run_0001/csv` |
| Plot an existing Monte Carlo run | Only when run with `SaveTrialCSVs=true`: `allFiltersAnalyze("LPF_PriorMeasEdit",fullfile(pwd,"filters","LPF_PriorMeasEdit","results","monte_carlo","<batch>","run_0001"))` |

Each model's PNG names depend on its family. For a concrete example, use `dir` to find a PNG before calling `open`. `compareAllFilters(["EKF","LPF"])` compares **ordinary** `results/csv` folders; it does not automatically compare Monte Carlo batches. To compare particular trial folders, pass their `Folder`, `Prefix`, `Name`, and `MeasurementSpace` fields to `compareOrbitalFilterResults` (see the [LPF workflow](documentation/LinearizedParameterFlowWorkflow.md)).

### Compare saved Monte Carlo batches

`compareMonteCarloRuns` reads two existing batch folders (or their `summary.csv` paths). It uses saved decision counts for compact batches and falls back to trial CSVs for older batches. Its `BatchCounts` section reports requested, successful, failed, divergent, and nondivergent trials once for each filter. `AllSuccessful` and `Nondiverged` report how many trials contribute to their mean and median RMSE, maximum position error, editing decision counts and rates, and pooled decision rates. No simulation is rerun. A completed trial is classified as divergent if its position RMSE is at least `1e7` m (10,000 km) by default. This threshold separates the extreme trials in the existing 100-run LPF batches; it is an analysis choice, not a flag saved by the runner. Change it with `DivergencePositionRMSE_m`, for example `compareMonteCarloRuns(prior,post,DivergencePositionRMSE_m=5e6)`.

```matlab
setupFilteringPaths
prior = fullfile(pwd,"filters","LPF_PriorMeasEdit","results", ...
    "monte_carlo","tp2a0f22a9_c596_4871_ac76_3b15d22143a6");
post = fullfile(pwd,"filters","LPF_PostMeasEdit","results", ...
    "monte_carlo","tpb8602f3e_fc2a_46a2_892e_133d20757b1f");
[comparison, perRun] = compareMonteCarloRuns(prior, post);
% Optional: compareMonteCarloRuns(prior, post, OutputFile="comparison.csv");
```

To combine successive batches without copying their large per-trial CSVs, supply a vector of batch folders for each filter: `compareMonteCarloRuns([oldPrior; newPrior],[oldPost; newPost])`. The function checks that the batches on each side are from one filter and contain no repeated seeds. `CombinedRun` numbers the combined trials; `Batch` and `Run` in the returned `perRun` table identify each trial's original folder and local run number.

Each logged measurement attempt after initialization is counted once. Any injected outlier channel makes that measurement an outlier. A nonzero logged gain means the measurement was included. **False positive inclusion** is accepting an outlier; **false negative inclusion** is rejecting a nominal measurement. The false positive *rate* divides by attempted outliers, and the false negative *rate* divides by attempted nominal measurements. Their *ratios* divide by all accepted and all rejected measurements, respectively. Denominators of zero yield `NaN`. Means and medians are across the trials included in each statistics section; the `TotalOrPooled` columns contain trial counts, summed decision counts, or rates computed from summed counts. `perRun` includes `Diverged` for each trial. Failed trials remain visible there and are excluded from both statistics sections. Batch paths appear in the displayed table description and the per-run output. The function warns if the two nondivergent seed sets differ; compare matched seeds and model settings before interpreting differences as filter effects.

Monte Carlo options: BaseSeed (default 10000), StopTime, ResultsFolder (the parent for unique batches), MakePlots, SaveTrialCSVs (default false). Seeds advance by 1000 per run. `pairedRandomSeedOffset` assigns Gaussian streams by physical channel; all uniform outlier triggers share `Seed+3001`, and initialization uses `Seed+900` in interpreted execution. Cartesian and range/angle sensor streams remain distinct. See [PairedFilterExperiment.md](documentation/PairedFilterExperiment.md) for the offsets and saved settings. Equal seed numbers alone do not establish matched historical inputs.

To add trials using a new seed range, `runAdditionalMonteCarlo` checks existing summaries and metadata for used or reserved seeds:

```matlab
newBatches = runAdditionalMonteCarlo( ...
    ["LPF_PriorMeasEdit","LPF_PostMeasEdit"],100,BatchSize=50);
```

Run this after other Monte Carlo jobs finish. Each call requests additional trials rather than resuming an incomplete request. Its default `ClearSDI=true` clears Simulation Data Inspector data between batches; completed batch files remain saved.

## Preserved limitations

The source commits in the registry describe ancestry, not byte-for-byte equivalence to current classes. Subsequent work changed model schedules, random-stream assignments, tuning, and selected filter implementations. EKF, EKF_Underweight, LPF, LPF_Underweight, and LPF_PostEditAndUnderweight are derived variants. Use the current class files and saved model parameters when interpreting a new run; historical assembly documents describe an earlier snapshot.

All twelve models now trigger measurements every 60 s and suppress updates during 600 < t < 11400 s (three hours). Their pause switches use Boolean control (u2 ~= 0). KF and PF gained pause gates on both the measurement and update flag. Historical KF/PF models retain their source measurement generators, including injected outliers despite having no editing.

## Validation

`tools/validateStructure.ps1` is a **historical assembly snapshot check**, not a current clean-checkout acceptance test. It expects historical Git objects, source/model equivalence, empty result folders, and a committed LFS orbit-input pointer. Those assumptions no longer describe this standalone repository with archived orbit inputs and populated results. Use MATLAB's `validateAllFilters` for current file/entry-point checks and optional short simulations.

`tools/alignMeasurementSchedule.ps1` and `tools/configurePairedModels.ps1` modify saved model archives. They are maintenance scripts, not required startup or validation commands.

From MATLAB:

```matlab
validateAllFilters(false)  % files/entry points; writes validation-output/<timestamp>/validation.csv
validateAllFilters(true)   % short runs + CSV/plot checks, isolated in validation-output
```

The short tests cover initialization and at least two measurement opportunities per implemented filter. They do not validate long-horizon stability or Monte Carlo performance.

See [assembly and validation](documentation/AllFilters_assembly_validation.md) for what the assembly checks did and did not establish.

## Git checkout and publishing

This checkout has its own `.git` directory. Its configured `origin` is [bgroneck/bayesianFiltering-OrbitData](https://github.com/bgroneck/bayesianFiltering-OrbitData.git); it no longer shares Git storage with the original `bayesianFiltering` worktree.

Review `git status --short`, `git branch --show-current`, and `git remote -v` in this directory before publishing. These commands report local Git state, not whether GitHub has newer commits. Local untracked utilities and results are not included in a clone until explicitly committed or archived; ignored raw data require separate preservation.

## Reproduce report statistics

Run `report = analyzeReportStatistics;` from this checkout to reproduce the
five-filter 300-trial summaries and the 3,500-pair DPF tests from saved results.
The function uses fixed seed selections, exact paired divergence tests,
100,000 trial-level permutations and 20,000 paired bootstrap resamples. It
saves CSV tables, input hashes, settings and a MAT file without rerunning
Simulink. See [ReportStatistics.md](documentation/ReportStatistics.md) for
outputs, assumptions, historical-count fallback and validation commands.

## Paired comparison settings

The current saved timing, noise, random-input seed roles, filter controls, and validation limits for all twelve models are documented in [PairedFilterExperiment.md](documentation/PairedFilterExperiment.md). Use the same `Seed` or `BaseSeed` for matching trials. Results generated before these saved-model changes are not directly paired with new runs.

## Presentation plotting utilities

After `setupFilteringPaths`, the following utilities are available in the current local checkout:

| Command | Behavior |
| --- | --- |
| `plotDPFBackupSlides()` | Creates three backup figures from existing ordinary LPF outputs and associated data; requires saved diagnostic CSVs. |
| `plotFailedInnovationEKF(20000,8)` | Plots the first eight hours of a dedicated EKF prior-gated trial. Runs a full 24-hour simulation if the dedicated CSVs are absent; later calls reuse them. |
| `plotVanguardTrajectoryECI(24)` | Plots the archived Vanguard 1 inertial trajectory without rerunning a filter. |

Their default output directory is `comparisons/presentation`. The failed-EKF utility keeps its simulation data in a dedicated subfolder and does not overwrite ordinary filter results. These utilities are currently untracked local additions; include them explicitly when preparing a reproducible published checkout.

## Residual covariance with an averaged pseudotime Jacobian

`compareResidualJacobianAveraging(batchFolder)` reconstructs saved
`LPF_PostMeasEdit` candidate updates and compares the implemented final-state
Jacobian against the arithmetic mean of the ten Jacobians used during the
pseudotime recursion. It also evaluates the initial-state Jacobian. Supply a
batch with complete `run_*/csv` data; summary-only batches are insufficient.
Rejected candidates are reconstructed from their saved predicted state and
covariance. Original trajectories, the provisional posterior, the residual,
the threshold, and the prior-innovation fallback are held fixed. Changed
decisions are diagnostic counterfactuals, not a new closed-loop simulation.

The NumPy/Pandas equivalent is `tools/compare_residual_jacobian_averaging.py`:

```powershell
python tools/compare_residual_jacobian_averaging.py <batch-folder> --output comparisons/residual_jacobian_average
```

Both implementations require exact agreement with logged baseline decisions
and check reconstructed accepted pseudotime histories. Outputs include
per-trial counts, individual changed decisions, outcome totals, and saved
mean Jacobians. See [the completed analysis](comparisons/residual_jacobian_average/report.md)
for coverage and interpretation. The Python implementation was executed for
that analysis; the MATLAB implementation could not be executed because local
MATLAB licensing services were unavailable.

