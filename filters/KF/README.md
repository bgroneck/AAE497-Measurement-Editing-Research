# KF

Implemented. Source commit: 040ff5386f27be35476d81317ed1a38bcfaf8bee.
Source folder: matlabSystemObjects/KalmanFilter.

The source commit and folder above record historical ancestry, not equivalence to the current implementation. Use the saved System object and model for current behavior. Measurement timing is 60 s and pause gates are standardized; see [paired experiment settings](../../documentation/PairedFilterExperiment.md).

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runKF(), runKFMonteCarlo(20), analyzeKF().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo keeps batch summaries and metadata. Per-run CSV folders are temporary unless `SaveTrialCSVs=true`; ordinary single-run CSVs and plots are not overwritten.
The model now pauses measurements and update flags for 600 < t < 11400 s.
