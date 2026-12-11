# Filter comparison: 100 matched 24-hour trials

**Prepared:** November 22, 2026  
**Basis:** Saved Monte Carlo summaries and seven pairwise comparison files in `../comparisons/`. This report analyzes existing results; it does not rerun any filter.

## Setup and how to read the results

- Each filter completed 100 trials, with no failed trials. All batches start at base seed 20,000 and use matching trial seeds through 119,000, spaced by 1,000. Each simulation covers 86,400 seconds. A trial is classified as divergent when its **position RMSE is at least 10,000 km**; this is the comparison function's analysis rule, not a flag produced by the simulator.
- **Position RMSE** is lower when the orbit estimate is more accurate. The mean over all 100 runs measures exposure to catastrophic errors; the median describes a typical trial. The nondivergent mean excludes trials above the divergence threshold, and can compare different subsets of seeds when the filters diverge on different trials.
- **False inclusion rate** = accepted injected-outlier measurements / attempted injected-outlier measurements. **False exclusion rate** = rejected nominal measurements / attempted nominal measurements. Rates below are pooled across *all* successful trials, including divergent ones. Zero false exclusions for a filter without editing means that it never rejected a measurement; it does **not** indicate effective outlier handling.
- KF and PF use Cartesian position/velocity observations. EKF and LPF variants use range/angle observations. They share the controlled event schedule and seed roles, but their observation values and sensor covariances differ; compare KF against PF directly, and interpret a ranking across the two sensor families cautiously. See [paired experiment settings](PairedFilterExperiment.md).

## All 12 filters

Position RMSE values are in **km**. Percentages in the last two columns are pooled over the corresponding measurement class. All rows have 100 completed trials and zero failures.

| Filter | Diverged / 100 | All-run mean | All-run median | Nondiverged mean | False inclusion | False exclusion |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| KF | 0 | 429.0 | 361.3 | 429.0 | 100% | 0% |
| PF | 0 | 428.8 | 361.2 | 428.8 | 100% | 0% |
| EKF | 0 | 498.2 | 216.3 | 498.2 | 100% | 0% |
| LPF | 0 | 489.8 | 216.3 | 489.8 | 100% | 0% |
| EKF_Underweight | 0 | 455.7 | 215.0 | 455.7 | 100% | 0% |
| LPF_Underweight | 0 | 462.6 | 217.4 | 462.6 | 100% | 0% |
| EKF_PriorMeasEdit | 71 | 136,285.5 | 102,832.9 | 298.2 | 0.537% | 72.480% |
| LPF_PriorMeasEdit | 2 | 17,879.4 | 213.4 | 211.5 | 0.312% | 2.997% |
| LPF_PostMeasEdit | 2 | 17,879.4 | 213.4 | 211.5 | 0.280% | 2.959% |
| EKF_PriorEditAndUnderweight | 1 | 3,183.7 | 211.2 | 206.1 | 0.464% | 1.333% |
| LPF_PriorEditAndUnderweight | 6 | 13,505.6 | 214.0 | 205.4 | 0.464% | 6.220% |
| LPF_PostEditAndUnderweight | 6 | 13,505.6 | 214.0 | 205.4 | 0.464% | 6.220% |

**Why the means look so large:** For example, LPF_PriorMeasEdit has only two divergent runs and a typical RMSE of 213 km, but its all-run mean is 17,879 km. An all-run mean alone is therefore a poor summary of normal operation. Conversely, reporting only nondivergent runs hides the probability and cost of a severe failure.

## Direct comparisons on the matched seeds

The first filter in each row is the Kalman variant; the second is the parameter-flow variant. The last column compares **nondivergent mean position RMSE** in km. These are descriptive differences, not confidence intervals or significance tests.

| Pair | Diverged: first / second | All-run mean RMSE: first / second (km) | Nondiverged mean: first / second (km) | Main observation |
| --- | ---: | ---: | ---: | --- |
| KF / PF | 0 / 0 | 429.0 / 428.8 | 429.0 / 428.8 | Nearly identical accuracy; neither edits outliers. |
| EKF / LPF | 0 / 0 | 498.2 / 489.8 | 498.2 / 489.8 | LPF lower by 8.5 km in mean; neither edits outliers. |
| EKF_Underweight / LPF_Underweight | 0 / 0 | 455.7 / 462.6 | 455.7 / 462.6 | EKF lower by 6.9 km in mean; neither edits outliers. |
| EKF_PriorMeasEdit / LPF_PriorMeasEdit | 71 / 2 | 136,285.5 / 17,879.4 | 298.2 / 211.5 | Prior-only EKF rejects many nominal measurements and diverges frequently. |
| EKF_PriorMeasEdit / LPF_PostMeasEdit | 71 / 2 | 136,285.5 / 17,879.4 | 298.2 / 211.5 | LPF post editing behaves much like LPF prior editing. |
| EKF_PriorEditAndUnderweight / LPF_PriorEditAndUnderweight | 1 / 6 | 3,183.7 / 13,505.6 | 206.1 / 205.4 | Similar surviving-run accuracy; fewer EKF divergences and false exclusions. |
| EKF_PriorEditAndUnderweight / LPF_PostEditAndUnderweight | 1 / 6 | 3,183.7 / 13,505.6 | 206.1 / 205.4 | Saved LPF post/under results exactly match LPF prior/under results. |

The two LPF editing approaches without underweighting diverge on the **same two seeds**, 45,000 and 85,000. Their position RMSE differs on only 14 of 100 paired trials. LPF post editing makes slightly fewer pooled false inclusions (35 versus 39) and false exclusions (3,362 versus 3,405); these differences are small relative to the 100-run sample.

The two underweighted LPF editing batches have **identical per-seed position RMSE, velocity RMSE, and all four saved decision counts on all 100 seeds**. Thus these saved summaries provide no evidence that changing prior to post editing changed performance in the underweighted LPF. Confirm which model and implementation each batch actually ran before interpreting this as algorithmic equivalence.

## Editing decisions and divergence

| Editing filter | Correct outlier exclusions | Incorrect outlier inclusions | Incorrect nominal exclusions | Diverged / 100 |
| --- | ---: | ---: | ---: | ---: |
| EKF_PriorMeasEdit | 12,421 | 67 | 82,346 | 71 |
| LPF_PriorMeasEdit | 12,449 | 39 | 3,405 | 2 |
| LPF_PostMeasEdit | 12,453 | 35 | 3,362 | 2 |
| EKF_PriorEditAndUnderweight | 12,430 | 58 | 1,514 | 1 |
| LPF_PriorEditAndUnderweight | 12,430 | 58 | 7,067 | 6 |
| LPF_PostEditAndUnderweight | 12,430 | 58 | 7,067 | 6 |

All editing filters exclude more than 99% of injected outliers. Their most consequential difference is **incorrect exclusion of nominal measurements**, especially after an estimate starts to depart from truth. Across all trials the EKF prior-only variant excludes 72.48% of nominal opportunities; the EKF prior/under variant excludes 1.33%. Those are observed associations, not proof of the precise divergence mechanism. Its 71 divergent seeds also make the EKF prior-only variant's seemingly competitive nondivergent subset especially unrepresentative of overall reliability.

## Preliminary conclusions

1. **Best observed balance in the range/angle family:** EKF_PriorEditAndUnderweight has one divergence in 100 runs, 206 km mean RMSE among nondivergent runs, 0.464% false outlier inclusion, and 1.333% false nominal exclusion. It substantially improves on the prior-only EKF in this batch.
2. **Close alternative with less underweighting:** LPF_PriorMeasEdit and LPF_PostMeasEdit have two divergences each, about 211 km nondivergent mean RMSE, and about 0.3% false outlier inclusion. They produce more nominal exclusions than the edited/underweighted EKF, but fewer divergences than either edited/underweighted LPF.
3. **Underweighted LPF editing needs review:** Both versions show six divergences and 6.220% false nominal exclusion. Their exact agreement at trial level also warrants checking model selection or saved-batch provenance.
4. **Unedited filters are reliable by this divergence threshold but do not handle injected outliers:** All six KF/PF, EKF/LPF, and underweighted EKF/LPF unedited variants have zero divergences, while accepting 100% of injected outlier measurements. KF and PF are nearly tied within their Cartesian sensor family; the same is true of EKF and LPF within each range/angle unedited pair. A choice between zero observed divergences and effective editing depends on how much an undetected outlier matters to the intended use.
5. **EKF_PriorMeasEdit is the clear failure in this batch:** 71 divergences and 82,346 incorrect nominal exclusions. Do not rank it by its 29 surviving trials alone.

These are **preliminary rankings**, not evidence of statistical superiority. One versus two observed divergences and mean differences of a few kilometers could easily shift in another 100 seeds. The unusually large failure-rate gaps, especially 71 versus 1–2, are much stronger practical signals. A paired trial analysis with uncertainty intervals would be needed to quantify smaller differences. The saved compact summaries do not provide time-resolved NIS, NEES, recovery-after-gap curves, or covariance histories; this report cannot evaluate those diagnostics.

## Data and reproducibility notes

- The seven matched-filter CSVs and their per-trial counterparts are in [`../comparisons/`](../comparisons/). The separate [`LPF_Prior_vs_Post_100run.csv`](../comparisons/LPF_Prior_vs_Post_100run.csv) corroborates the prior/post comparison.
- The earlier LPF prior and post batches have different `SourceCommit` values in their metadata; the ten newer batches have blank `SourceCommit` fields. Matching seeds and standardized recorded setup support comparisons, but the saved metadata do not establish that all twelve runs used an identical source revision.
- Per-run results are complete for all 100 trials in each batch. Divergence counts use the comparison function's 10,000-km threshold; assess sensitivity to that threshold before treating the counts as physical failure rates.
