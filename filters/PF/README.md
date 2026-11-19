# PF

Implemented. Source commit: c1c58c059b5c6a5a89d81281ac2a9b782ce9e422.
Source folder: matlabSystemObjects/ParameterFlowFilter.

The System object is unchanged except for its class name. Model identifiers, initialization paths and output callback were adapted; algorithm settings were retained. Measurement timing is now 60 s and pause gates are standardized.

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runPF(), runPFMonteCarlo(20), analyzePF().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo uses per-run folders and does not overwrite ordinary single-run CSVs or plots.
The model now pauses measurements and update flags for 600 < t < 11400 s.
