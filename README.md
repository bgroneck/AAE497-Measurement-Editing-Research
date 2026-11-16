# bayesianFiltering
AAE490 Adaptive Bayesian Filtering - Bradley Groneck

## Reading the EKF results

The saved run is in `matlabSystemObjects/ExtendedKalmanFilter/results`. Start with
`plots/ekf_filter_summary.csv` for position and velocity vector RMSE. The
`state_estimates.png` and `normalized_consistency.png` plots show the state
history and the consistency of the state and measurement errors.

The simulation CSV filenames share the prefix
`cartesianOrbitalExtendedKalmanFilterSystem_`. Each row is a sample, with
`Time_s` in elapsed seconds.

| File suffix | Contents |
| --- | --- |
| `truth`, `filtered` | Cartesian truth and estimated state. Position is in meters and velocity is in meters per second. |
| `measurements`, `ideal_measurements` | Noisy and ideal range, azimuth, and elevation. Range is in meters and angles are in radians. Compare samples at matching times. |
| `meas_update_bool`, `has_initial_measurement`, `outlier_flags` | Measurement update signal, initialization status, and per-channel outlier flags. |
| `innovation`, `post_fit_residual` | Measurement residuals before and after correction, in the same units as the measurement. |
| `state_covariance`, `innovation_covariance`, `gain` | Matrices `P`, `S`, and `K`. A header such as `K_2_3` means row 2, column 3. Columns are stored in MATLAB column order. |

The separate `ekf_gate_audit.csv` records time in seconds, normalized
innovation squared (NIS), the acceptance flag, and whether an outlier was injected.
In the analysis plots, NIS covers measurement attempts after initialization.
Post-fit residuals are plotted for accepted corrections.

From the repository root in MATLAB, regenerate the plots and summary with

```matlab
addpath('DataProcessing')
resultsFolder = fullfile('matlabSystemObjects', 'ExtendedKalmanFilter', 'results');
prefix = 'cartesianOrbitalExtendedKalmanFilterSystem';
analysis = analyzeEKFFilterResults(resultsFolder, prefix);
```
