# LPF_PostMeasEdit

Implemented. Source commit: 52f9356b7453b5eaea9d7139d53b45cfd8a649b6.
Source folder: matlabSystemObjects/LinearizedParameterFlowFilter/PostResidualMeasEdit.

The source commit and folder above record historical ancestry, not equivalence to the current implementation. Use the saved System object and model for current behavior. Measurement timing is 60 s and pause gates are standardized; see [paired experiment settings](../../documentation/PairedFilterExperiment.md).

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runLPF_PostMeasEdit(), runLPF_PostMeasEditMonteCarlo(20), analyzeLPF_PostMeasEdit().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo keeps batch summaries and metadata. Per-run CSV folders are temporary unless `SaveTrialCSVs=true`; ordinary single-run CSVs and plots are not overwritten.