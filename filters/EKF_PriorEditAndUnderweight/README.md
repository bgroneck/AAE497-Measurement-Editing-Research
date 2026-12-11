# EKF_PriorEditAndUnderweight

Implemented. Source commit: 2266f411bd5e8224aac10b6f804e739b697a227b.
Source folder: matlabSystemObjects/ExtendedKalmanFilter.

The source commit and folder above record historical ancestry, not equivalence to the current implementation. Use the saved System object and model for current behavior. Measurement timing is 60 s and pause gates are standardized; see [paired experiment settings](../../documentation/PairedFilterExperiment.md).

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runEKF_PriorEditAndUnderweight(), runEKF_PriorEditAndUnderweightMonteCarlo(20), analyzeEKF_PriorEditAndUnderweight().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo keeps batch summaries and metadata. Per-run CSV folders are temporary unless `SaveTrialCSVs=true`; ordinary single-run CSVs and plots are not overwritten.