# PF

Implemented. Source commit: c1c58c059b5c6a5a89d81281ac2a9b782ce9e422.
Source folder: matlabSystemObjects/ParameterFlowFilter.

The source commit and folder above record historical ancestry, not equivalence to the current implementation. Use the saved System object and model for current behavior. Measurement timing is 60 s and pause gates are standardized; see [paired experiment settings](../../documentation/PairedFilterExperiment.md).

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runPF(), runPFMonteCarlo(20), analyzePF().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo keeps batch summaries and metadata. Per-run CSV folders are temporary unless `SaveTrialCSVs=true`; ordinary single-run CSVs and plots are not overwritten.
The model now pauses measurements and update flags for 600 < t < 11400 s.
