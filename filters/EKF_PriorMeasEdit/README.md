# EKF_PriorMeasEdit

Implemented. Source commit: 52f9356b7453b5eaea9d7139d53b45cfd8a649b6.
Source folder: matlabSystemObjects/ExtendedKalmanFilter.

The System object is unchanged except for its class name. Model identifiers, initialization paths and output callback were adapted; algorithm settings were retained. Measurement timing is now 60 s and pause gates are standardized.

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runEKF_PriorMeasEdit(), runEKF_PriorMeasEditMonteCarlo(20), analyzeEKF_PriorMeasEdit().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo uses per-run folders and does not overwrite ordinary single-run CSVs or plots.