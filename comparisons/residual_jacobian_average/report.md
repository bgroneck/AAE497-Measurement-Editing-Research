# Averaged pseudotime Jacobian: residual gating comparison

Completed 2026-12-02. **156 of 125,200 gating-enabled decisions (0.124601%) change**, across 100 of 100 trials.

## Scope and method

- Filter: `LPF_PostMeasEdit` (DPF with residual editing, no underweighting).
- Archived batch: `C:\Users\bradl\Desktop\Courses\AAE497\Archive\bayesianFiltering-AllFilters\filters\LPF_PostMeasEdit\results\monte_carlo\tpb8602f3e_fc2a_46a2_892e_133d20757b1f`.
- Seeds: 20000 through 119000, increment 1000.
- 126,100 post-initialization measurement updates, including 900 forced-accept warm-up updates. Each trial spans 86,400 seconds.
- These are the 100 trials with full local CSV histories. The remaining summary-only Monte Carlo trials cannot be reconstructed from their summaries and are not included.
- The implemented baseline uses **H at the final provisional posterior**, not the initial H. Both the current and archived filter source use this final-state Jacobian.
- For ten equally spaced pseudotime steps, compute `Hbar = (H(x_0) + ... + H(x_9))/10`. These are the ten Jacobians actually used in the updates. `H(x_10)` is the endpoint Jacobian and is excluded from the average.
- Replace only the Jacobian in `C = R - H P_candidate H^T`: the alternative is `C_mean = R - Hbar P_candidate Hbar^T`. Keep the same nonlinear candidate residual `r = z - h(x_candidate)`, with angle wrapping, and the same candidate posterior covariance.
- Symmetrize C, use lower Cholesky whitening for the squared Mahalanobis distance, and retain the original prior-innovation fallback for a failed Cholesky or nonfinite residual distance. Threshold: 16.266; rejection is strictly greater than the threshold.
- Measurement SDs: [1000.0, 0.00014286, 0.00014286]. The first 10 observations include initialization and are accepted without gating. These parameters were verified in both saved model files.
- Reconstruct rejected candidate updates from the logged state and covariance, which the filter restores to the predicted values after rejection. For accepted updates, evaluate the Jacobians directly at the saved pseudotime states and use the saved final candidate state and covariance. Also replay accepted updates as an independent numerical consistency check.
- Original trajectories remain fixed at every update. Changed decisions do not feed into subsequent states. **This is not a closed-loop rerun and does not establish a change in divergence or RMSE.**

## Changed decisions versus the actual saved filter

| Change | Outliers | Nominal measurements | Total |
| --- | ---: | ---: | ---: |
| Accepted to rejected | 12 | 142 | 154 |
| Rejected to accepted | 0 | 2 | 2 |

| Outcome | Original final H | Averaged H | Change |
| --- | ---: | ---: | ---: |
| Accepted nominal | 110,250 | 110,110 | -140 |
| Accepted outlier | 35 | 23 | -12 |
| Rejected outlier | 12,453 | 12,465 | +12 |
| Rejected nominal | 3,362 | 3,502 | +140 |
| Innovation fallback (gating enabled) | 3,144 | 0 | -3,144 |

Of the changed decisions, 141 switch from original innovation fallback to the averaged-H residual test; 0 switch in the other direction; 15 use residual tests in both cases.

At the first post-gap observation, t = 11,400 s, 100 decisions change (6 outliers and 94 nominal measurements). Positive definiteness alone does not establish that the averaged covariance is a better-calibrated nonlinear residual covariance.

Most frequent changed timestamps:

| Time (s) | Changed decisions |
| ---: | ---: |
| 11400 | 100 |
| 13080 | 3 |
| 11520 | 2 |
| 12600 | 2 |
| 11880 | 2 |
| 11940 | 2 |
| 12060 | 2 |
| 12120 | 2 |
| 12840 | 2 |
| 12660 | 2 |

## Initial-Jacobian comparison

Using averaged H instead of initial H changes 165 decisions. This is a separate hypothetical baseline; the original saved runs use final H. Full transitions are in `changed_vs_initial_decisions.csv`.

## Validation

- Baseline gating mismatches against the saved gain-based decisions: **0 / 126,100**.
- Maximum norm difference across reconstructed versus saved accepted pseudotime states: 1.9433273 (six-component state norm, mixed position/velocity units).
- Maximum relative state norm difference: 1.3989305e-07. Severely divergent trials can amplify CSV roundoff during replay; accepted-update decisions and averaged Jacobians use the saved states directly, not the replayed states.
- Maximum relative Frobenius difference in accepted pseudotime covariance: 2.3621325e-07.
- Maximum measurement-noise-scaled prior innovation error: 9.5368102e-09.
- Maximum relative Frobenius difference in prior innovation covariance: 9.2857362e-14.
- Minimum finite gate-enabled residual-distance separation from the threshold, across the three variants: 0.023199173.
- Execution runtime: 127.4 seconds using NumPy/Pandas. MATLAB could not start because its licensing services were unavailable; the companion MATLAB implementation is provided but was not executed.

## Files and reproduction

- `per_trial.csv`: counts and replay-validation errors by seed.
- `changed_decisions.csv`: every change relative to the recorded decisions, including all three distances, PD flags, and fallback flags.
- `changed_vs_initial_decisions.csv`: changes against the initial-H hypothetical rule.
- `outcomes.csv`: all three variants' pooled outcome totals.
- `run_XXXX_decisions.csv`: all update-level diagnostics, including unchanged decisions.
- `run_XXXX.npz`: mean Jacobians as `meanH` with shape `(updates, 3, 6)`, aligned times as `time`, and trial `seed`. The six columns follow `[x,y,z,vx,vy,vz]`.
- `summary.json`: scope and parameter values; `provenance.json`: hashes of the analysis sources and source metadata/model files.

Run from the repository root with a Python environment containing NumPy and Pandas:

```powershell
python tools/compare_residual_jacobian_averaging.py "C:/Users/bradl/Desktop/Courses/AAE497/Archive/bayesianFiltering-AllFilters/filters/LPF_PostMeasEdit/results/monte_carlo/tpb8602f3e_fc2a_46a2_892e_133d20757b1f" --output comparisons/residual_jacobian_average
```

Or in MATLAB after `setupFilteringPaths`:

```matlab
result = compareResidualJacobianAveraging("C:/Users/bradl/Desktop/Courses/AAE497/Archive/bayesianFiltering-AllFilters/filters/LPF_PostMeasEdit/results/monte_carlo/tpb8602f3e_fc2a_46a2_892e_133d20757b1f");
```
