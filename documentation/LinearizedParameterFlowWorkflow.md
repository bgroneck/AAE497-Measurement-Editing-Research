# Linearized discrete parameter-flow workflow

Six Cartesian states `[X,Y,Z,VX,VY,VZ]` use metres and metres/second.
Measurements are `[range,azimuth,elevation]`, in metres and radians.
No Cartesian velocity measurements are synthesized. The filter mathematics
and noisy truth-based initialization are unchanged.

The filter functions now live in `matlabFunctions/LinearizedParameterFlowFilter`;
common helpers and comparisons live in `matlabFunctions/Shared`.
See [the repository README](../README.md) for the full function layout.

## Setup and single runs

Use `LPF` for the baseline or `measUnderweightedLPF` for the measurement
underweighting development variant. Both start from the same prior-innovation
gating implementation.

From the repository root:

```matlab
setupFilteringPaths
lpf = linearizedParameterFlowRun("LPF");
folder = lpf.Folder;
prefix = lpf.Prefix;
d = loadLinearizedParameterFlowSimulationCSVs(folder,prefix);
a = analyzeLinearizedParameterFlowFilterResults(folder,prefix,true,"off");
```

Interactive MATLAB R2024b Run-button simulations retain
`ReturnWorkspaceOutputs=on`. The model's `StopFcn` passes `out` to the
25-output saver, then invokes the new analyzer. Figures and the
`<prefix>_linearized_parameter_flow_summary.csv` are written to `results/plots`.
Running analysis again replaces generated plots/summary, not the source CSVs.
The summary reports vector RMSE, raw consistency means, attempts/acceptance/
rejection counts, and invalid NEES samples. State/component RMSE and NIS
dimensions are also reported by the comparison functions.

The initialization provides position **and** velocity from truth plus noise,
skipping the first real observation intentionally. Initial state information
is retained; its zero innovation/gain/residual placeholders are excluded from
measurement-update statistics. Before-initialization states are excluded from
accuracy and consistency summaries. A zero final gain denotes rejection in
the current implementation; this convention must be revisited if the filter
changes its output semantics.

## The 17 CSVs and loader structure

All filenames begin with the model-name prefix. Each ordinary table has a
`Time_s` column; channels retain their own sampling rates.

| Suffix | Channels / loader field |
|---|---|
| `truth`, `filtered` | Six state columns; `d.truth`, `d.filtered` |
| `measurements`, `ideal_measurements` | `Range_m,Azimuth_rad,Elevation_rad` |
| `outlier_flags` | Range/azimuth/elevation outlier indicators |
| `meas_update_bool`, `has_initial_measurement` | Measurement attempt / initialized flags |
| `innovation`, `post_fit_residual` | Three range/angle channels |
| `state_covariance` | `d.P`: 6 by 6 |
| `innovation_covariance` | `d.S`: 3 by 3, physical prefit covariance |
| `gain` | `d.K`: 6 by 3, **last partial pseudotime gain** |
| `pseudo_time` | Shared keys: `Time_s,PseudoIndex,PseudoTime` |
| `pseudo_state` | Six state channels at each shared key |
| `pseudo_state_covariance` | 6 by 6 at each shared key |
| `pseudo_innovation_covariance` | 3 by 3 at each shared key |
| `pseudo_gain` | 6 by 3 at each shared key |

Ordinary entries contain `.time`, `.values`, and `.table`. Matrix `.values`
use `[sample,row,column]` dimensions and MATLAB column-major ordering:
`K_1_1,...,K_6_1,K_1_2,...,K_6_3`. Covariance units are products of
channel units; gain units are state-channel units divided by measurement-
channel units. Plotting keeps all 18 gain channels separate.

`d.initialization`, `d.initialized`, `d.attempted`, `d.accepted`, and
`d.rejected` are on the filtered-state timeline. `d.pseudo` contains `.keys`,
`.updateTimes`, `.state`, `.P`, `.S`, `.K`, and `.diagnosticValid`.
Pseudotime index zero contains valid prior state/P but placeholder S/K.
The loader verifies sorted unique keys, matching keys across all histories,
and complete updates from pseudotime zero to one. Empty history tables are
supported. Initialization, rejected attempts and non-updates have no history;
the first genuine pseudotime update is retained.

## Analysis conventions

Truth position uses cubic Hermite interpolation with truth velocity as its
derivative; velocity is the derivative of the same interpolant. No truth
extrapolation is allowed. Measurement errors use exact shared noisy/ideal
timestamps. Outlier flags are matched at exact timestamps, never extrapolated.
Azimuth/elevation differences wrap using `atan2(sin(error),cos(error))`.

NEES is `e'*(P\e)` (nominal mean 6). NIS is `innovation'*(S\innovation)`
(nominal mean 3), using the **physical prefit** S, not a pseudotime S.
NIS includes accepted and rejected post-initialization attempts; accepted-only
NIS is selection-biased by gating. Singular, nonfinite or non-positive-definite
covariances yield NaN rather than a misleading quadratic value. Nominal mean
lines are references, not confidence bounds or a fitted gate threshold.

Plots cover estimates/truth, errors and 3-sigma bounds, normalized errors,
error magnitudes, measurement errors, innovations/normalized innovations,
postfit residuals, consistency and final gains. Pseudotime plots show cumulative
corrections from the prior, state and innovation sigma evolution, gains,
representative updates, heat maps, and mean absolute correction by outlier
status. Pseudotime outlier comparisons necessarily contain **accepted**
outliers only; rejected measurements have no pseudotime trajectory. Heat maps
use colored sample markers to preserve irregular physical update times and
varying step counts. No incompatible gain units are pooled.

## Comparisons

```matlab
c = analyzeEKFLinearizedParameterFlowResults(true);
c4 = analyzeAllOrbitalFilterResults(true);
% Existing KF/PF workflow remains unchanged:
legacy = analyzeFilterResults(true,"off");
```

For custom experiments, pass a struct array to
`compareOrbitalFilterResults(runs,outputFolder,true)`, with fields `Name`,
`Folder`, `Prefix`, `MeasurementSpace` (`"Cartesian"` or `"RangeAngle"`).
Comparisons use exact shared initialized-state timestamps. Each run's errors
use its own truth, allowing unmatched runs to be displayed without claiming
experimental equivalence. NEES uses shared state times; NIS uses attempts in
the shared time coverage. Summary tables include component/vector RMSE and
raw consistency; pair tables include output differences and matching checks.

`Matched` requires identical measurement space, truth values/times, filtered
time coverage, measurements/ideal measurements, outlier history, update
schedule, and initial state/covariance/time. Checks are deliberately exact.
Different measurement spaces are never described as matched experiments.
Normalized mean NIS (`mean NIS / measurement dimension`) permits a labelled
cross-space diagnostic, not an assertion that the measurement problems match.
Old logs without the current six-state diagnostic CSVs are unsupported by the
new general comparison; the legacy comparison remains available.

## Monte Carlo and paired experiments

```matlab
[runs, ~, ~, aggregate] = runLinearizedParameterFlowMonteCarlo(3, ...
    LPFVariant="measUnderweightedLPF", StopTime="600", PseudoTimeSteps=10);
[paired, ~, ~, pairedAggregate] = runEKFMonteCarlo(20, ...
    LPFVariant="LPF", StopTime="3600", PairedEKF=true);
```

Both entry points use the shared `parsim` runner. The LPF variant defaults
to `"LPF"`. Paired runs use shared seeds, and `MatchedInputs`
indicates whether the logged inputs and initialization agree. By default,
CSV summaries go to the results folder of the requested filter or variant.
See the [README](../README.md#monte-carlo) for the full options and outputs.

## Validation

```matlab
testLinearizedParameterFlowWorkflow(folder)
```

This creates/deletes temporary fixture files and checks rectangular matrices,
first-update retention, empty histories, angular wrapping, invalid covariance,
pseudotime-key mismatch rejection, analysis figures and identical-run comparison.
It does not alter saved experiment CSVs. Optional `folder` also validates real
LPF logs. Run the short Monte Carlo command above for simulation validation.

At implementation time, R2024b Code Analyzer checks and independent Python
checks of the existing CSVs were performed. The real logs contain 86,401 state
samples, 1,440 post-initialization attempts, 1,320 accepted updates, 120 rejected
updates, and 14,520 pseudotime rows; the first genuine update is at 60 seconds.
MATLAB batch startup failed with MathWorks services error **5201**. Therefore
the MATLAB smoke test, figure rendering/visual inspection, short simulation,
and paired Monte Carlo execution remain unverified. No runtime success is
claimed by the presence of the test function.
