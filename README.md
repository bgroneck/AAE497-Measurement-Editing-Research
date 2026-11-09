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

This adds all five function folders, the four model/class folders, and orbit
generation code. Results, caches and templates are excluded. Use this instead
of the old `addpath('matlabFunctions')` or `addpath('DataProcessing')` commands:
MATLAB does not recursively add subfolders. Function names/interfaces remain
unchanged.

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
| `matlabFunctions/LinearizedParameterFlowFilter` | LPF loader, saver, analyzer, plotting helper, Monte Carlo runner and workflow test |
| `matlabFunctions/Shared` | Multi-filter loading/export, comparisons, interpolation/statistics and orbit utilities |
| `matlabFunctions/Templates` | Function template, excluded from runtime paths |
| `matlabSystemObjects/<filter>` | System class, model, results CSVs and single-filter plots |
| `DataProcessing` | Generated comparison results/plots and existing caches; analysis functions have moved |
| `orbitGeneration` | Orbit-generation script and orbital data |
| `documentation` | Workflow guide and existing technical reports |

Shared functions: `loadFilterSimulationCSVs`, `saveFilterSimulationCSVs`,
`analyzeFilterResults`, `compareOrbitalFilterResults`,
`analyzeEKFLinearizedParameterFlowResults`, `analyzeAllOrbitalFilterResults`,
`filterTruthAtTimes`, `filterQuadraticStatistic`, `Cart2Bearing`, `J2GravModel`,
`PropagateOmmXml`, and `TleTxtToCsv`. The generic Cartesian loader/saver serves
both KF and PF. PF also reuses the Kalman analyzer; `setupFilteringPaths`
makes these dependencies available together.

## Models and saved data

| Filter folder | Model / CSV prefix | Measurements | P / S / K |
|---|---|---|---|
| `KalmanFilter` | `cartesianOrbitalKalmanFilterSystem` | Cartesian position/velocity | 6×6 / 6×6 / 6×6 |
| `ParameterFlowFilter` | `cartesianOrbitalParameterFlowFilterSystem` | Cartesian position/velocity | 6×6 / 6×6 / 6×6 |
| `ExtendedKalmanFilter` | `cartesianOrbitalExtendedKalmanFilterSystem` | Range/azimuth/elevation | 6×6 / 3×3 / 6×3 |
| `LinearizedParameterFlowFilter` | `cartesianOrbitalLPFFilterSystem` | Range/azimuth/elevation | 6×6 / 3×3 / 6×3 |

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
folder = fullfile(pwd,"matlabSystemObjects","LinearizedParameterFlowFilter","results");
prefix = "cartesianOrbitalLPFFilterSystem";
d = loadLinearizedParameterFlowSimulationCSVs(folder,prefix);
a = analyzeLinearizedParameterFlowFilterResults(folder,prefix,true,"off");

ekfFolder = fullfile(pwd,"matlabSystemObjects","ExtendedKalmanFilter","results");
ekf = analyzeEKFFilterResults(ekfFolder,"cartesianOrbitalExtendedKalmanFilterSystem",true,"off");
kf = analyzeKalmanFilterResults();
pf = analyzeParameterFlowFilterResults();

legacy = analyzeFilterResults(true,"off"); % Existing KF/PF comparison
pair = analyzeEKFLinearizedParameterFlowResults(true);
allFour = analyzeAllOrbitalFilterResults(true);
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
[runs,aggregate] = runLinearizedParameterFlowMonteCarlo(3, ...
    StopTime="600",PseudoTimeSteps=10,BaseSeed=10000,PairedEKF=true, ...
    ResultsFolder=fullfile(tempdir,"lpfSmoke"));
ekfRuns = runEKFMonteCarlo(3,StopTime="600",ShowSimulationManager=false);
kfRuns = runKalmanMonteCarlo(3,StopTime="600",ShowSimulationManager=false);
```

The LPF runner is sequential, reduces each completed output, disables StopFcn
for programmatic runs and writes timestamped per-run/aggregate CSVs. Default
output is LPF `results/monteCarlo`. `PairedEKF=true` uses shared seeds and
verifies actual logged inputs and initial states; inspect `MatchedInputs`.
It temporarily uses interpreted System-block execution to seed initialization
`randn`, restoring temporary settings/path/RNG afterward. Filter mathematics
are unchanged. Existing KF/EKF runners retain `parsim` and reduced PostSimFcn
outputs. There is no dedicated Cartesian PF Monte Carlo runner. Gaussian
mixtures, automatic tuning and full per-run pseudotime export are unsupported
by the new runner.

## Documentation and validation

- [Linearized parameter-flow workflow](documentation/LinearizedParameterFlowWorkflow.md): complete schema, units, statistics, pseudotime handling, pairing and test commands.
- [EKF result notes](matlabSystemObjects/ExtendedKalmanFilter/results/README.md).
- Existing technical reports in `documentation` provide background; use this README and the workflow guide for current code locations.

After setup, run `testLinearizedParameterFlowWorkflow(folder)` for temporary
fixture tests and optional saved-LPF-data validation. It does not overwrite
source experiment CSVs. Code Analyzer and independent saved-CSV checks passed
during implementation. MATLAB batch startup failed with MathWorks service
error **5201**, so MATLAB execution, rendered plots and simulation/Monte Carlo
smoke tests remain unverified. Path reorganization was checked statically,
including all four models' callbacks; the runtime limitation still applies.
