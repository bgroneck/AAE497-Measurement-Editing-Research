# LPF_PriorMeasEdit

Implemented. Source commit: 2266f411bd5e8224aac10b6f804e739b697a227b.
Source folder: matlabSystemObjects/LinearizedParameterFlowFilter/LPF.

The System object is unchanged except for its class name. Model identifiers, initialization paths and output callback were adapted; algorithm settings were retained. Measurement timing is now 60 s and pause gates are standardized.

Measurement pulse period: 60 seconds. Pause blocks present: True.

Run after setupFilteringPaths: runLPF_PriorMeasEdit(), runLPF_PriorMeasEditMonteCarlo(20), analyzeLPF_PriorMeasEdit().

Outputs: `results/csv`, `results/plots`, and `results/monte_carlo`. Monte Carlo uses per-run folders and does not overwrite ordinary single-run CSVs or plots.