# bayesianFiltering

AAE497 Filtering — Bradley Groneck

MATLAB/Simulink orbital state estimation with Kalman (KF), extended Kalman
(EKF), Cartesian discrete parameter flow (PF), and linearized discrete
parameter flow (LPF) filters.

## Setup

From the repository root in MATLAB:

```matlab
setupFilteringPaths
```

This adds all five function folders, the model and class folders, including both LPF variants, and orbit
generation code. Results, caches, and templates are excluded. MATLAB adds
only the specified folder when you call `addpath`. Run `setupFilteringPaths`
to make the functions in the subfolders available.

The installed version is **R2024b Update 9**. Interactive runs retain
`ReturnWorkspaceOutputs=on`; StopFcn passes `out` to the saver and analyzer.
All four models initialize their paths relative to the model file. Their
InitFcn reads `orbitGeneration/tleFiles/propagatedOrbits/allOrbits_firstBatchTest.csv`
and selects catalog number 5; that data must be available before simulation.

## Function and repository layout

| Location | Functions / purpose |
|---|---|
| `matlabFunctions/KalmanFilter` | `runKalmanMonteCarlo`, `analyzeKalmanFilterResults` |
| `matlabFunctions/ExtendedKalmanFilter` | `saveEKFSimulationCSVs`, `runEKFMonteCarlo`, `analyzeEKFFilterResults` |
| `matlabFunctions/ParameterFlowFilter` | `loadParameterFlowSimulationCSVs`, `saveParameterFlowSimulationCSVs`, `analyzeParameterFlowFilterResults` |
| `matlabFunctions/LinearizedParameterFlowFilter` | Shared LPF loader, saver, analyzer, plotting helper, runner, workflow test, and variant lookup (`linearizedParameterFlowRun`) |
| `matlabFunctions/Shared` | Multi-filter loading and export, comparisons, interpolation and statistics, the shared EKF/LPF Monte Carlo implementation, and orbit utilities |
| `matlabFunctions/Templates` | Function template, excluded from runtime paths |
| `matlabSystemObjects/<filter>` | System class, model, results CSVs and single-filter plots |
| `DataProcessing` | Generated comparison results/plots and existing caches; analysis functions have moved |
| `orbitGeneration` | Orbit-generation script and orbital data |
| `documentation` | Workflow guide and existing technical reports |

Shared functions: `loadFilterSimulationCSVs`, `saveFilterSimulationCSVs`,
`analyzeFilterResults`, `compareOrbitalFilterResults`,
`analyzeEKFLinearizedParameterFlowResults`, `analyzeAllOrbitalFilterResults`,
`filterTruthAtTimes`, `filterQuadraticStatistic`, `runOrbitalFilterMonteCarlo`,
`Cart2Bearing`, `J2GravModel`,
`PropagateOmmXml`, and `TleTxtToCsv`. The generic Cartesian loader/saver serves
both KF and PF. PF also reuses the Kalman analyzer; `setupFilteringPaths`
makes these dependencies available together.

## Models and saved data

| Filter folder | Model / CSV prefix | Measurements | P / S / K |
|---|---|---|---|
| `KalmanFilter` | `cartesianOrbitalKalmanFilterSystem` | Cartesian position/velocity | 6×6 / 6×6 / 6×6 |
| `ParameterFlowFilter` | `cartesianOrbitalParameterFlowFilterSystem` | Cartesian position/velocity | 6×6 / 6×6 / 6×6 |
| `ExtendedKalmanFilter` | `cartesianOrbitalExtendedKalmanFilterSystem` | Range/azimuth/elevation | 6×6 / 3×3 / 6×3 |
| `LinearizedParameterFlowFilter/LPF` | `cartesianOrbitalLPFSystem` | Range/azimuth/elevation | 6x6 / 3x3 / 6x3 |
| `LinearizedParameterFlowFilter/measUnderweightedLPF` | `cartesianOrbitalMeasUnderweightedLPFSystem` | Range/azimuth/elevation | 6x6 / 3x3 / 6x3 |

Each LPF variant has its own model and System object. Both currently use
prior-innovation gating. The `measUnderweightedLPF` variant is a copy of the
baseline for developing measurement underweighting. Analysis, CSV export,
and Monte Carlo code are shared.

All current models estimate six Cartesian states. CSVs live in each model's
`results` folder with `<model-name>_<suffix>.csv` filenames. Position/range
use metres, velocity metres/second, angles radians, and `Time_s` elapsed
seconds. Matrix columns use MATLAB column order (`K_2_3` is row 2, column 3).
Align actual timestamps: state and measurement sample rates can differ.

EKF/LPF standard suffixes are `truth`, `filtered`, `measurements`,
`ideal_measurements`, `outlier_flags`, `meas_update_bool`,
`has_initial_measurement`, `innovation`, `post_fit_residual`,
`state_covariance`, `innovation_covariance`, and `gain`. LPF adds five
pseudotime files: `pseudo_time`, `pseudo_state`, `pseudo_state_covariance`,
`pseudo_innovation_covariance`, and `pseudo_gain`, for **17 files** total.
Cartesian KF/PF use the existing `_noisy.csv` schema instead.

EKF/LPF noisy truth-based initialization intentionally supplies all six
states and skips the first observation. Retain initial state information but
exclude zero diagnostic placeholders from correction statistics. Raw NEES has
nominal mean 6; raw NIS has nominal mean 3 for EKF/LPF and 6 for KF/PF.
Outliers and gating affect these distributions. LPF's final gain is the last
partial pseudotime gain, not a gain for the entire correction.

## Loading, analysis and comparison

```matlab
setupFilteringPaths
lpf = linearizedParameterFlowRun("LPF");
folder = lpf.Folder; % Run this model first to generate its CSVs.
prefix = lpf.Prefix;
d = loadLinearizedParameterFlowSimulationCSVs(folder,prefix);
a = analyzeLinearizedParameterFlowFilterResults(folder,prefix,true,"off");

ekfFolder = fullfile(pwd,"matlabSystemObjects","ExtendedKalmanFilter","results");
ekf = analyzeEKFFilterResults(ekfFolder,"cartesianOrbitalExtendedKalmanFilterSystem",true,"off");
kf = analyzeKalmanFilterResults();
pf = analyzeParameterFlowFilterResults();

legacy = analyzeFilterResults(true,"off"); % Existing KF/PF comparison
pair = analyzeEKFLinearizedParameterFlowResults(true);
allFour = analyzeAllOrbitalFilterResults(true);
underweightedVsEKF = analyzeEKFLinearizedParameterFlowResults(false, "", "measUnderweightedLPF");
baselineVsUnderweighted = compareOrbitalFilterResults([ ...
    linearizedParameterFlowRun("LPF"), ...
    linearizedParameterFlowRun("measUnderweightedLPF")], "", false);
```

Single-run figures and summaries go to `results/plots`. LPF writes
`<prefix>_linearized_parameter_flow_summary.csv`; EKF retains
`ekf_filter_summary.csv`. LPF plots cover state accuracy/uncertainty, wrapped
measurement errors, innovations/postfit residuals, NEES/NIS, rectangular gains,
pseudotime corrections/covariances/gains, heat maps and outlier responses.
Pseudotime index-zero S/K are placeholders; prior state/P and the first real
update are retained.

Comparison output folders remain under `DataProcessing`:
`filterComparisonPlots`, `ekfLpfComparisonPlots`, and `allFilterComparisonPlots`.
Use `compareOrbitalFilterResults` for custom runs, supplying a struct array
with `Name`, `Folder`, `Prefix`, and `MeasurementSpace` fields. Matching checks
cover truth, coverage, measurements, outliers, update schedule and initial
state/covariance. Different measurement spaces remain explicitly unmatched;
accuracy may still be displayed for unmatched runs.

## Monte Carlo

```matlab
setupFilteringPaths
[lpfRuns, lpfOutputs, lpfCSV, lpfAggregate, lpfAggregateCSV] = ...
    runLinearizedParameterFlowMonteCarlo(3, StopTime="600", ...
        LPFVariant="measUnderweightedLPF", ShowSimulationManager=false);
[ekfRuns, ekfOutputs, ekfCSV, ekfAggregate, ekfAggregateCSV] = ...
    runEKFMonteCarlo(3, StopTime="600", ShowSimulationManager=false);
kfRuns = runKalmanMonteCarlo(3, StopTime="600", ShowSimulationManager=false);
```

`runEKFMonteCarlo` and `runLinearizedParameterFlowMonteCarlo` call
`runOrbitalFilterMonteCarlo` for `parsim` progress, result reduction, and CSV
export. Both return the per-run table, reduced simulation outputs, per-run CSV
path, aggregate table, and aggregate CSV path in that order. CSV filenames are
`monte_carlo_summary_<timestamp>.csv` and `monte_carlo_aggregate_<timestamp>.csv`.

| Option | Default | Behavior |
|---|---|---|
| `BaseSeed` | `10000` | First run seed. Each subsequent run starts 1000 seeds higher. |
| `StopTime` | `""` | Uses each model's saved stop time. |
| `UseFastRestart` | `false` | A request for fast restart issues a warning and runs with it disabled so each run can be reduced from its logged outputs. |
| `ShowSimulationManager` | `true` | Opens Simulation Manager during the runs. |
| `SaveSummary` | `true` | Writes both CSVs. When false, both returned paths are empty strings. |
| `ResultsFolder` | `""` | Writes to the requested filter's `results` folder unless a folder is supplied. |
| `MaxMeasurementFalseRejections` | `10` | Sets the maximum false rejections for inclusion in the filtered aggregate cohort. |
| `LPFVariant` | `"LPF"` | Selects the LPF model. Use `"measUnderweightedLPF"` for the other variant. This also selects the LPF partner when running paired EKF. |
| `PairedEKF` | `false` | Runs both filters with shared seeds when enabled. |
| `DivergencePosition_m` | `1e7` | Flags runs whose maximum position error exceeds the threshold in metres. Nonfinite state error also flags a run. |
| `PseudoTimeSteps` | `10` | Sets the number of LPF substeps, including when LPF is the partner of an EKF run. |

In paired mode, the requested filter's runs precede the partner's runs.
`MatchedInputs` reports whether their logged truth, measurements, outlier
flags, update schedule, and initialization agree. Each filter has two
aggregate rows: all successful runs and successful runs within the false
rejection limit. Both cohorts can include runs flagged as diverged.

Both summaries report mean NEES over initialized state samples covered by
truth and mean NIS over attempted corrections after initialization, including
measurements rejected by the gate. Aggregate values are means of per-run
statistics. Full pseudotime histories are discarded with the other simulation
histories. There is no dedicated Cartesian PF Monte Carlo runner.

## Documentation and validation

- [Linearized parameter-flow workflow](documentation/LinearizedParameterFlowWorkflow.md): CSV schema, units, statistics, pseudotime handling, and tests. See the Monte Carlo section above for runner defaults.
- [EKF result notes](matlabSystemObjects/ExtendedKalmanFilter/results/README.md).
- Existing technical reports in `documentation` provide background; use this README and the workflow guide for current code locations.

After setup, run `testLinearizedParameterFlowWorkflow(folder)` for temporary
fixture tests and optional saved-LPF-data validation. It does not overwrite
source experiment CSVs. The latest Monte Carlo smoke tests were blocked at
MATLAB startup by MathWorks services error **5202**. Runtime validation of
the shared runner and paired mode is pending.
