# AllFilters

Twelve implemented, self-contained filter variants assembled from local branch history and derived from the imported filters. This directory is a second Git worktree of `bayesianFiltering` on the `AllFilters` branch; it shares the original repository and its `origin` remote. See [Git checkout and publishing](#git-checkout-and-publishing).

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

Full provenance is recorded in filter_registry.json and each filter README. Historical source settings differ; this collection is not a controlled comparison experiment.

## Layout

Each filters/<ID>/ folder contains its uniquely named MATLAB System object and Simulink model, analysis entry points, a README, and results/csv, results/plots, results/monte_carlo. Shared algorithms for reading/exporting/plotting data live in shared/analysis; dynamics and workflow functions live in shared. Orbit inputs remain in orbitGeneration. Comparisons write to comparisons/ only when requested.

Historical CSVs, plots, simulation caches and results were not copied into the new filter output folders when the worktree was assembled. Empty directories are tracked with `.gitkeep`; running a model creates new outputs. Older PDF/DOCX references in `documentation/` describe earlier designs and layouts; use this README and the [current LPF workflow](documentation/LinearizedParameterFlowWorkflow.md) for commands. Unfinished `TleTxtToCsv` and skeletons are archived in `documentation/templates` and are not added to the MATLAB path.

## Run from MATLAB R2024b

Open this worktree as your MATLAB current folder, then:

```matlab
setupFilteringPaths

% Full run using the model's saved duration and tuning:
[out, analysis] = runLPF_PriorMeasEdit();

% Temporary short run, keeping ordinary results empty:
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

Monte Carlo options: BaseSeed (default 10000), StopTime, ResultsFolder (the parent for unique batches), MakePlots, SaveTrialCSVs (default false). Seeds advance by 1000 per run. KF/PF noise blocks receive distinct sorted seeds. EKF/LPF Gaussian blocks receive distinct sorted seeds and their uniform outlier triggers share the next seed, matching the previous orbital runner's policy. Initialization uses Seed+900 in interpreted execution. Equal seed numbers alone do not establish matched inputs across different model structures.

## Preserved limitations

The seven historical imports preserve their source class bodies except for the class identifier and two changes in LPF_PriorEditAndUnderweight: scaling `Puw` by `1/pseudoTimeDelta` and including it in the covariance decrement. Their model names/class references, initialization paths and output callbacks were adapted. The model measurement periods and pause gates are now standardized to 60 s with a three-hour gap; filter equations and tuning are unchanged. EKF, EKF_Underweight, LPF, LPF_Underweight, and LPF_PostEditAndUnderweight are separately derived implementations.

All twelve models now trigger measurements every 60 s and suppress updates during 600 < t < 11400 s (three hours). Their pause switches use Boolean control (u2 ~= 0). KF and PF gained pause gates on both the measurement and update flag. Historical KF/PF models retain their source measurement generators, including injected outliers despite having no editing.

## Validation

From PowerShell 7, run `tools/validateStructure.ps1`. This is an **assembly snapshot check**: it compares imported filter classes to historical sources (with documented changes), checks unchanged model archive entries and current measurement schedules, and checks paths, entry points, output folders, and orbit input hashes. It expects empty result folders and will fail after normal runs write results. Use MATLAB's `validateAllFilters` for repeatable post-assembly checks.

From MATLAB:

```matlab
validateAllFilters(false)  % files/entry points; writes validation-output/<timestamp>/validation.csv
validateAllFilters(true)   % short runs + CSV/plot checks, isolated in validation-output
```

The short tests cover initialization and at least two measurement opportunities per implemented filter. They do not validate long-horizon stability or Monte Carlo performance.

See [assembly and validation](documentation/AllFilters_assembly_validation.md) for what the assembly checks did and did not establish.

## Git checkout and publishing

`bayesianFiltering-AllFilters` is **not a separate repository**. Git reports its Git directory as `bayesianFiltering/.git/worktrees/bayesianFiltering-AllFilters`, with common Git storage at `bayesianFiltering/.git`. The configured remote is `origin` at `https://github.com/bgroneck/bayesianFiltering.git`. Both local worktrees currently report the `AllFilters` branch at `2266f41`, which also matches `origin/AllFilters` in the local remote-tracking reference. The assembled files and documentation are local working-tree changes; a matching branch name does not mean they have been committed or pushed.

Review status in **this** directory with `git status --short`; then commit and push from one worktree when ready. Do not independently edit or commit the same branch from the other checkout at the same time. `git worktree list` shows both checkouts; `git remote -v` shows the shared remote. These commands report local Git state and do not check GitHub for newer commits.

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

