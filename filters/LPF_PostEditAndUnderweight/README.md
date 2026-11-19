# LPF_PostEditAndUnderweight

Six-state linearized parameter flow filter assembled from `LPF_PostMeasEdit` with the `Puw` terms copied from `LPF_Underweight`. The pseudotime gain uses `Phh + R/pseudoTimeDelta + Puw`, where `Puw = ((1-p)/p) Phh / pseudoTimeDelta`; the covariance decrement includes the same effective noise term. After the pseudotime update, the post residual test from `LPF_PostMeasEdit` either retains the update or restores the propagated state and covariance. It also retains that class's prior-distance fallback when the post residual covariance cannot be factored.

The model now uses a 60-second measurement pulse period, pause wiring, and noise settings. After `setupFilteringPaths`, call `runLPF_PostEditAndUnderweight()`, `analyzeLPF_PostEditAndUnderweight()`, or `runLPF_PostEditAndUnderweightMonteCarlo(20)`. Outputs go to this folder's `results/csv`, `results/plots`, and `results/monte_carlo` directories.
