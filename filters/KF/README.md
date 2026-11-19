# KF

Implemented. Source commit: 040ff5386f27be35476d81317ed1a38bcfaf8bee.
Source folder: matlabSystemObjects/KalmanFilter.

The System object is unchanged except for its class name. Model identifiers, initialization paths and output callback were adapted; algorithm settings were retained. Measurement timing is now 60 s and pause gates are standardized.

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runKF(), runKFMonteCarlo(20), analyzeKF().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo uses per-run folders and does not overwrite ordinary single-run CSVs or plots.
The model now pauses measurements and update flags for 600 < t < 11400 s.
