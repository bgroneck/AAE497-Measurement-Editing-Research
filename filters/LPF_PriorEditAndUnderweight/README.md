# LPF_PriorEditAndUnderweight

Implemented. Source commit: 2266f411bd5e8224aac10b6f804e739b697a227b.
Source folder: matlabSystemObjects/LinearizedParameterFlowFilter/measUnderweightedLPF.

The System object retains its source equations except that `Puw` is divided by the pseudotime step size and included in the covariance decrement. Model identifiers, initialization paths and output callback were adapted; algorithm settings were retained. Measurement timing is now 60 s and pause gates are standardized.

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runLPF_PriorEditAndUnderweight(), runLPF_PriorEditAndUnderweightMonteCarlo(20), analyzeLPF_PriorEditAndUnderweight().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo keeps batch summaries and metadata. Per-run CSV folders are temporary unless `SaveTrialCSVs=true`; ordinary single-run CSVs and plots are not overwritten.
