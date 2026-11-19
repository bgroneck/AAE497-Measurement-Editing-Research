# Linearized parameter-flow filters in AllFilters

This page describes the **current AllFilters worktree**. For the full list of variants and setup instructions, see the [repository README](../README.md). Earlier LPF branch names such as `measUnderweightedLPF` and `linearizedParameterFlowRun` are not commands in this worktree.

## Models and measurements

The six Cartesian states are `[X,Y,Z,VX,VY,VZ]` in metres and metres per second. LPF measurements are `[range,azimuth,elevation]` in metres and radians. Every model has a 60-second measurement pulse and suppresses updates for the open interval `600 < t < 11400` seconds. The initial state uses truth plus random error; the first observation initializes the filter, rather than counting as an ordinary correction. Filter equations and tuning differ among variants; a common pulse schedule alone does not establish a controlled comparison.

| Filter ID | Editing | Underweighting |
| --- | --- | --- |
| `LPF` | None | None |
| `LPF_PriorMeasEdit` | Prior innovation | None |
| `LPF_PostMeasEdit` | Post residual | None |
| `LPF_Underweight` | None | Yes |
| `LPF_PriorEditAndUnderweight` | Prior innovation | Yes |
| `LPF_PostEditAndUnderweight` | Post residual | Yes |

## Run, replot, and inspect

In MATLAB R2024b with this worktree as the current directory:

```matlab
setupFilteringPaths
[out, analysis] = runLPF_PriorMeasEdit(StopTime="86400");
plots = dir(fullfile(pwd,"filters","LPF_PriorMeasEdit","results","plots","*.png"));
open(fullfile(plots(1).folder,plots(1).name))
csvs = dir(fullfile(pwd,"filters","LPF_PriorMeasEdit","results","csv","*.csv"));
analysis = analyzeLPF_PriorMeasEdit(); % regenerate plots from ordinary saved CSVs
```

Change the filter ID in the function name and paths to use another variant. `run<ID>` writes ordinary `results/csv` and `results/plots` under that filter. `analyze<ID>` reads ordinary CSVs; it does not rerun the model. `allFiltersAnalyze("LPF_PriorMeasEdit", resultsRoot)` can analyze a different run folder, provided it contains a `csv` subfolder. `SaveOutputs=false` skips CSV export and plots. `MakePlots=false` still exports CSVs.

For ten independent 24-hour trials:

```matlab
summary = runLPF_PriorMeasEditMonteCarlo(10, StopTime="86400", BaseSeed=10000);
```

The runner creates a unique directory within `filters/LPF_PriorMeasEdit/results/monte_carlo`. It contains `summary.csv`, `aggregate.csv`, `metadata.json`, optional `rmse.png`, and `run_0001/csv` through `run_0010/csv` for successful trials. `summary.csv` records `Success`, error messages, and run directories; the loop continues after an individual failure. The returned `summary` table has the same per-run columns. These are independent trials, not automatically paired inputs across different models. Seed numbers advance by 1,000, and assignment to random blocks depends on the model structure.

To create plots from one Monte Carlo trial, substitute the actual batch directory name:

```matlab
batch = "<batch-directory-name>";
trialRoot = fullfile(pwd,"filters","LPF_PriorMeasEdit","results", ...
    "monte_carlo",batch,"run_0001");
analysis = allFiltersAnalyze("LPF_PriorMeasEdit",trialRoot);
```

The family serializer writes state, truth, measurements, update flags, covariance, innovation, gain, residual, and pseudotime CSVs with the model name as filename prefix. `loadLinearizedParameterFlowSimulationCSVs(csvFolder,modelName)` reads the LPF tables and pseudotime history. The LPF analyzer produces state, measurement, consistency, and pseudotime diagnostics and a summary CSV under the run's `plots` directory. The pseudotime covariance and gain files use a `Time_s,PseudoIndex,PseudoTime` key; the full schema and units are encoded in the loader and serializer in `shared/analysis`.

## Comparisons

```matlab
comparison = compareAllFilters(["LPF","LPF_PriorMeasEdit"]);
```

This convenience function reads each filter's **ordinary** `results/csv` directory and writes figures/tables to the root `comparisons` folder. It does not read Monte Carlo batches. Its pair table indicates whether logged truth, measurements, outliers, initial conditions, coverage, and update schedules match. A common `BaseSeed` does not by itself make a pair matched.

For two specific Monte Carlo runs, use the general comparison and supply each run's `csv` folder and model prefix:

```matlab
runs = struct( ...
    'Name', {"LPF","LPF_PriorMeasEdit"}, ...
    'Folder', {"<LPF-run-csv-folder>","<prior-run-csv-folder>"}, ...
    'Prefix', {"cartesianOrbitalLPFSystem", ...
               "cartesianOrbitalLPF_PriorMeasEditSystem"}, ...
    'MeasurementSpace', {"RangeAngle","RangeAngle"});
comparison = compareOrbitalFilterResults(runs,fullfile(pwd,"comparisons"),true);
```

Replace both folder placeholders with actual paths. Comparisons use exact shared initialized-state timestamps. Position/velocity RMSE, raw NEES/NIS, pairwise output differences, and input-match checks are exported. NIS depends on measurement dimension; an equal or different value alone does not establish that experiments used the same measurements.

## Validation

`validateAllFilters(false)` checks the registry, files, and entry points, and writes a timestamped report under `validation-output`. `validateAllFilters(true)` additionally runs short simulations and checks CSVs and plots. Short simulations are smoke tests, not a guarantee of 24-hour filter stability or paired Monte Carlo performance. The [assembly record](AllFilters_assembly_validation.md) records static checks and the limitations of testing in this environment.
