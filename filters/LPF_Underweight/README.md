# LPF_Underweight

Implemented as a six-state linearized parameter flow filter with measurement underweighting and no innovation editing gate. Both underweighted LPFs scale `Puw = ((1-p)/p) Phh` by `1/pseudoTimeDelta` and include `Puw` in the covariance decrement. The model now uses a 60-second measurement schedule, three-hour pause wiring, and saved noise settings; compare inputs before treating results as paired trials.

`UnderWeightFactor` must satisfy `0 < p <= 1`, and `PseudoTimeSteps` must be a positive integer. Covariance calibration should still be assessed with consistency diagnostics.

After `setupFilteringPaths`, use `runLPF_Underweight()`, `analyzeLPF_Underweight()`, or `runLPF_UnderweightMonteCarlo(20)`. Single-run CSVs and plots go in `results/csv` and `results/plots`; Monte Carlo batches go in `results/monte_carlo`.
