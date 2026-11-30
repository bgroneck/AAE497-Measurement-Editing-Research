# Reproduce the gating report statistics

Run from this repository in MATLAB R2024b:

```matlab
report = analyzeReportStatistics;
```

This reads existing summaries and historical decision counts. It does not run
Simulink. The default seed sets are fixed to the report: 20,000 through 319,000
in increments of 1,000 for the five-filter comparison, and 20,000 through
3,519,000 in increments of 1,000 for the paired DPF comparison. These are 300
and 3,500 trials per configuration, respectively. New batches outside those
sets are not silently included. Missing or duplicate requested seeds cause an
error. Matching seeds and measurement-class totals are checked; they do not
prove identical historical source code or measurement realizations.

Defaults are 100,000 permutations, 20,000 bootstrap resamples, 95% confidence,
divergence at position RMSE >= 10,000,000 m, and analysis seed 4,972,026.
Local `mt19937ar` streams preserve MATLAB's global RNG. The bootstrap stream
uses analysis seed + 1. No Statistics and Machine Learning Toolbox is needed.

Results are returned as a struct and saved in a new timestamped directory
under `comparisons/report_statistics/`. Existing nonempty output directories
are rejected. Input files are never modified.

| Output table | Contents |
| --- | --- |
| MainSummary | Five-filter trial counts, failures, divergence, all-trial and surviving-trial position RMSE, velocity RMSE, decision counts and pooled rates |
| MainDescriptiveComparisons | Surviving-subset RMSE reductions versus gated EKF; these are descriptive, not paired significance tests |
| MainPairedDivergence | Exact McNemar comparisons of gated EKF with each gated DPF, discordant counts and relative reductions |
| MainCommonStable | Accuracy and decision summaries on the common nondivergent seeds of each EKF/DPF pair |
| LPFSummary | Both DPF methods over all requested trials, jointly successful trials, and the common nondivergent subset |
| LPFContingency | Neither/both/innovation-only/residual-only divergence counts and exact McNemar p-value |
| LPFTests | Five paired comparisons with effects, confidence intervals, unadjusted p-values and permutation Monte Carlo standard errors |
| PerTrial | Every selected trial, source batch, count provenance and divergence classification |
| SeedManifest | Explicit membership of the two report seed sets |
| Inputs | SHA-256 hashes of summaries, metadata, historical count sources and the analysis function |

The folder also contains `metadata.json` and `report_statistics.mat`.

## Statistical definitions

Position RMSE values are loaded from saved summaries in metres and displayed
in kilometres. The analysis does not reconstruct trajectories or time-series
consistency statistics. It cannot determine when divergence began or how
often post gating fell back to prior gating.

For DPF comparisons, the first method is innovation gating and the second is
residual gating. Differences are second minus first, so negative differences
favor residual gating. Relative reductions are `(first-second)/first * 100`.
Rate differences are percentage points, not relative percentages.

The five inferential outcomes are divergence, accepted-outlier rate,
rejected-nominal rate, all-trial mean position RMSE, and mean position RMSE on
common nondivergent trials. Divergence uses the two-sided exact McNemar test,
implemented as a binomial tail using base MATLAB `betainc`; it returns 1 when
there are pairs but no discordances. Decision counts and RMSE use two-sided
paired trial-label permutations. A whole trial pair is swapped, equivalently
changing the sign of its difference. Zero differences contribute nothing.
The p-value is `(extreme permutations + 1)/(permutations + 1)`; ties count as
extreme. A small floating-point tolerance includes numerical ties.

Decision-rate denominators must agree within each seed pair. Under this
condition the difference of summed counts is equivalent to the difference of
pooled rates up to a fixed factor, so count permutations test the reported
rate differences. Measurements within a simulation are not independent test
replicates. The tests assume exchangeability within pairs under their null.

Bootstrap samples draw entire matched trials with replacement. Pooled rates
are recalculated from resampled numerators and denominators. The common
nondivergent RMSE interval separately resamples that fixed, symmetric subset;
it describes accuracy conditional on both methods remaining nondivergent.
Percentile limits use linear interpolation at index `1+(B-1)*p` in sorted
resamples. A zero class denominator gives NaN, never zero. If any bootstrap
resample has an undefined class rate, that interval is left undefined rather
than silently discarding those resamples.

Failed trials remain visible and separate from successful-but-divergent
trials. Main paired inference uses seeds successful in all five configurations;
DPF paired inference uses seeds successful in both DPF methods. Exclusion
counts are recorded. No multiplicity adjustment is applied: these are
exploratory comparisons, and nonsignificance does not establish equivalence.

Randomized p-values and confidence limits can differ slightly from earlier
report calculations that used other generators/seeds. Record the settings
and use one reproducible run consistently when updating report tables.

## Historical summaries

Counts are read from each selected batch summary when present. Older batches
can use retained raw trial CSVs via `monteCarloDecisionCounts`. If neither is
available, the two historical DPF batches can use
`comparisons/LPF_PriorMeasEdit_vs_LPF_PostMeasEdit_300run_per_trial.csv`.
This fallback must match filter, seed, local run number, success, and all three
saved error metrics. Missing, ambiguous or mismatched count rows cause an
error. Batch metadata must identify the expected filter; an explicit duration
override must be 86,400 seconds. Metadata files are hashed for provenance;
this does not certify the historical model revision or settings.

## Options and checks

```matlab
% Quick numerical smoke run; fewer resamples are not for publication.
quick = analyzeReportStatistics(NumPermutations=1000,NumBootstraps=500, ...
    SaveOutputs=false);

% Full report run with an explicit output directory and seed.
report = analyzeReportStatistics(AnalysisSeed=4972026, ...
    OutputFolder=fullfile(pwd,'comparisons','report_statistics','report_final'));

% Explicitly select a different experiment instead of changing defaults.
report = analyzeReportStatistics(MainSeeds=(20000:1000:119000)', ...
    LPFSeeds=(20000:1000:319000)');

% Numerical fixtures and safeguards, without running any filters.
results = runtests(fullfile(pwd,'tools','testReportStatistics.m'));
assert(all([results.Passed]));
```

The fixture tests cover known exact paired outcomes, pooled-rate arithmetic,
global RNG preservation, repeatability, output safeguards, historical-count
matching, duplicate seeds, unmatched class totals, zero denominators, no
discordances, and failed-trial pairing. They create and clean up only their
own temporary fixtures.
