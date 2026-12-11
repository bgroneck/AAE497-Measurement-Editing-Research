"""Offline equivalent of compareResidualJacobianAveraging.m (NumPy/Pandas).

Reconstruct candidate updates on the SAVED trajectories, including rejects.
Mean H averages indices 0..N-1, the N Jacobians used by the pseudotime update.
The production filter is not edited. Baseline agreement is mandatory.
"""
import argparse
import hashlib
import json
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import pandas as pd


def h(x):
    a, b, c = x[:, :3].T
    return np.stack((np.sqrt(a*a+b*b+c*c), np.arctan2(b, a),
                     np.arctan2(c, np.sqrt(a*a+b*b))), axis=1)


def jacobian(x):
    a, b, c = x[:, :3].T
    rho = np.sqrt(a*a+b*b+c*c)
    s = np.sqrt(a*a+b*b)
    H = np.zeros((len(x), 3, 6))
    H[:, 0, :3] = x[:, :3]/rho[:, None]
    H[:, 1, 0] = -b/(a*a+b*b)
    H[:, 1, 1] = a/(a*a+b*b)
    H[:, 2, 0] = -c*a/(s*rho**2)
    H[:, 2, 1] = -c*b/(s*rho**2)
    H[:, 2, 2] = s/rho**2
    return H


def tr(x):
    return np.swapaxes(x, -1, -2)


def wrap(x):
    x[:, 1:3] = np.arctan2(np.sin(x[:, 1:3]), np.cos(x[:, 1:3]))
    return x


def matrices(rows, size):
    # MATLAB CSVs list each matrix column first.
    return rows.reshape(-1, size, size).transpose(0, 2, 1)


def gate(H, P, residual, prior, enabled, R, bound):
    C = R - H @ P @ tr(H)
    C = (C + tr(C))/2
    scores = np.full(len(P), np.nan)
    pd_flag = np.zeros(len(P), dtype=bool)
    for i in range(len(P)):
        try:
            L = np.linalg.cholesky(C[i])
            pd_flag[i] = True
            y = np.linalg.solve(L, residual[i])
            scores[i] = y @ y
        except np.linalg.LinAlgError:
            pass
    fallback = ~pd_flag | ~np.isfinite(scores)
    used = np.where(fallback, prior, scores)
    accepted = ~enabled | ~(used > bound)
    return accepted, scores, pd_flag, fallback


def analyze_run(folder, run, seed, N, bound, delay, sd):
    files = list(folder.glob('*_meas_update_bool.csv'))
    assert len(files) == 1, folder
    prefix = files[0].name.removesuffix('_meas_update_bool.csv')

    def read(label):
        return pd.read_csv(folder / f'{prefix}_{label}.csv').to_numpy(dtype=float)

    update, ready = read('meas_update_bool'), read('has_initial_measurement')
    assert np.array_equal(update[:, 0], ready[:, 0])
    initial = np.flatnonzero(ready[:, 1] > .5)[0]
    attempt = (ready[:, 1] > .5) & (update[:, 1] > .5)
    attempt[initial] = False
    times = update[attempt, 0]
    enabled = np.arange(2, len(times)+2) > delay

    def sampled(label):
        data = read(label)
        idx = np.searchsorted(data[:, 0], times)
        assert np.array_equal(data[idx, 0], times), label
        return data[idx, 1:]

    x0, P0 = sampled('filtered'), matrices(sampled('state_covariance'), 6)
    accepted = np.any(sampled('gain') != 0, axis=1)
    measurement = sampled('measurements')
    outlier = np.any(sampled('outlier_flags') > .5, axis=1)
    saved_v, saved_S = sampled('innovation'), matrices(sampled('innovation_covariance'), 3)
    ps, pc = read('pseudo_state'), read('pseudo_state_covariance')
    assert np.array_equal(ps[:, :3], pc[:, :3])
    starts = np.flatnonzero(ps[:, 1] == 0)
    assert np.array_equal(ps[starts, 0], times[accepted]), 'Gain/history mismatch'
    assert np.array_equal(ps[:, 1], np.tile(np.arange(N+1), len(starts)))
    assert np.array_equal(ps[:, 0], np.repeat(times[accepted], N+1))
    assert np.allclose(ps[:, 2], np.tile(np.arange(N+1)/N, len(starts)), rtol=0, atol=1e-14)
    x0[accepted] = ps[starts, 3:]
    P0[accepted] = matrices(pc[starts, 3:], 6)
    R = np.diag(sd**2)
    H0 = jacobian(x0)
    v = wrap(measurement - h(x0))
    S = H0 @ P0 @ tr(H0) + R
    prior = np.einsum('ni,ni->n', v, np.linalg.solve(S, v[..., None])[..., 0])
    innovation_error = float(np.max(np.linalg.norm((v-saved_v)/sd, axis=1)))
    s_error = float(np.max(np.linalg.norm(S-saved_S, axis=(1, 2))/np.maximum(1, np.linalg.norm(saved_S, axis=(1, 2)))))
    x, P = x0.copy(), P0.copy()
    Hsum = np.zeros_like(H0)
    max_state_error, max_state_relative_error, max_cov_error = 0., 0., 0.
    for q in range(N):
        H = jacobian(x)
        Hsum += H
        Phh = H @ P @ tr(H)
        Pxh = P @ tr(H)
        K = tr(np.linalg.solve(tr(Phh + N*R), tr(Pxh)))
        x += (K @ wrap(measurement-h(x))[..., None])[..., 0]
        P = P - K @ Phh @ tr(K) - K @ (N*R) @ tr(K)
        P = (P+tr(P))/2
        saved_x = ps[starts+q+1, 3:]
        saved_p = matrices(pc[starts+q+1, 3:], 6)
        max_state_error = max(max_state_error, float(np.max(np.linalg.norm(x[accepted]-saved_x, axis=1))))
        max_state_relative_error = max(max_state_relative_error, float(np.max(
            np.linalg.norm(x[accepted]-saved_x, axis=1)/np.maximum(1, np.linalg.norm(saved_x, axis=1)))))
        max_cov_error = max(max_cov_error, float(np.max(np.linalg.norm(P[accepted]-saved_p, axis=(1, 2))/np.maximum(1, np.linalg.norm(saved_p, axis=(1, 2))))))
    meanH = Hsum/N
    # Use original histories whenever retained; replay is only essential for
    # rejects, whose histories the production filter replaces with NaNs.
    # This also avoids amplifying CSV roundoff in ill-conditioned accepted
    # updates from severely divergent trials.
    meanH[accepted] = sum(jacobian(ps[starts+q, 3:]) for q in range(N))/N
    x[accepted] = ps[starts+N, 3:]
    P[accepted] = matrices(pc[starts+N, 3:], 6)
    residual = wrap(measurement-h(x))
    data = dict(Run=run, Seed=seed, Time_s=times, GateEnabled=enabled,
                Outlier=outlier, LoggedAccepted=accepted, PriorDistanceSq=prior)
    for name, H in [('Final', jacobian(x)), ('Mean', meanH), ('Initial', H0)]:
        a, d, pd_flag, fallback = gate(H, P, residual, prior, enabled, R, bound)
        data.update({name+'Accepted': a, name+'DistanceSq': d,
                     name+'PositiveDefinite': pd_flag, name+'Fallback': fallback})
    t = pd.DataFrame(data)
    mismatches = int(np.count_nonzero(t.FinalAccepted != accepted))
    assert mismatches == 0, f'Run {run}: {mismatches} baseline mismatches'
    assert max_state_relative_error < 1e-6 and max_cov_error < 1e-6 and innovation_error < 1e-4 and s_error < 1e-6, (run, max_state_error, max_state_relative_error, max_cov_error, innovation_error, s_error)
    changed = accepted != t.MeanAccepted.to_numpy()
    count = lambda mask: int(np.count_nonzero(mask))
    stats = dict(Run=run, Seed=seed, Updates=len(t), GatedUpdates=count(enabled),
                 ChangedVsLogged=count(changed), AcceptedToRejected=count(changed & accepted),
                 RejectedToAccepted=count(changed & ~accepted),
                 OutlierAcceptedToRejected=count(changed & accepted & outlier),
                 NominalAcceptedToRejected=count(changed & accepted & ~outlier),
                 OutlierRejectedToAccepted=count(changed & ~accepted & outlier),
                 NominalRejectedToAccepted=count(changed & ~accepted & ~outlier),
                 ChangedVsInitial=count(t.InitialAccepted != t.MeanAccepted),
                 BaselineMismatches=mismatches, MaxReplayStateError=max_state_error,
                 MaxReplayStateRelativeError=max_state_relative_error,
                 MaxReplayCovarRelativeError=max_cov_error, MaxInnovationScaledError=innovation_error,
                 MaxSRelativeError=s_error)
    return t, meanH, stats


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('batch', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--max-runs', type=int, default=None)
    parser.add_argument('--workers', type=int, default=1)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    summary = pd.read_csv(args.batch/'summary.csv')
    summary = summary[summary.Success == 1].iloc[:args.max_runs]
    tables, stats = [], []
    start = time.monotonic()
    def worker(row):
        run, seed = int(row.Run), int(row.Seed)
        return analyze_run(args.batch/f'run_{run:04d}'/'csv', run, seed,
                           10, 16.266, 10, np.array([1000., .00014286, .00014286]))

    rows = list(summary.itertuples())
    executor = ThreadPoolExecutor(max_workers=args.workers)
    completed = executor.map(worker, rows)
    for row, (t, meanH, info) in zip(rows, completed):
        run, seed = int(row.Run), int(row.Seed)
        tables.append(t)
        stats.append(info)
        pd.DataFrame(stats).to_csv(args.output/'per_trial.csv', index=False)
        np.savez_compressed(args.output/f'run_{run:04d}.npz', meanH=meanH,
                            time=t.Time_s.to_numpy(), seed=seed)
        t.to_csv(args.output/f'run_{run:04d}_decisions.csv', index=False)
        print(f'Run {run}: {info["ChangedVsLogged"]} changes; baseline mismatches {info["BaselineMismatches"]}; elapsed {time.monotonic()-start:.1f} s', flush=True)
    executor.shutdown()
    all_updates = pd.concat(tables, ignore_index=True)
    changes = all_updates[all_updates.LoggedAccepted != all_updates.MeanAccepted]
    changes.to_csv(args.output/'changed_decisions.csv', index=False)
    all_updates[all_updates.InitialAccepted != all_updates.MeanAccepted].to_csv(args.output/'changed_vs_initial_decisions.csv', index=False)
    outcomes = []
    for name in ('Final', 'Mean', 'Initial'):
        a, o = all_updates[name+'Accepted'], all_updates.Outlier
        outcomes.append(dict(Jacobian=name, AcceptedNominal=int((a & ~o).sum()),
                             AcceptedOutlier=int((a & o).sum()), RejectedOutlier=int((~a & o).sum()),
                             RejectedNominal=int((~a & ~o).sum()),
                             FallbackGatedUpdates=int((all_updates.GateEnabled & all_updates[name+'Fallback']).sum())))
    pd.DataFrame(outcomes).to_csv(args.output/'outcomes.csv', index=False)
    report = dict(Trials=len(stats), Updates=len(all_updates), GatedUpdates=int(all_updates.GateEnabled.sum()),
                  ChangedVsLogged=len(changes), ChangedVsInitial=int((all_updates.InitialAccepted != all_updates.MeanAccepted).sum()),
                  TrialsWithChanges=int((pd.DataFrame(stats).ChangedVsLogged > 0).sum()),
                  BaselineMismatches=int(pd.DataFrame(stats).BaselineMismatches.sum()),
                  ElapsedSeconds=time.monotonic()-start, BatchFolder=str(args.batch.resolve()),
                  PseudoTimeSteps=10, AveragedPseudoIndices=list(range(10)), Chi2Bound=16.266,
                  OutlierRejectionDelay=10, MeasNoiseSD=[1000., .00014286, .00014286],
                  Method='Fixed saved trajectories, reconstructed candidate updates, original prior fallback; no closed-loop rerun')
    (args.output/'summary.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2), flush=True)
    print(pd.DataFrame(outcomes).to_string(index=False), flush=True)
    write_report(args.output)


def write_report(output):
    """Write a readable report from completed checkpoints without replaying."""
    output = Path(output)
    summary = json.loads((output/'summary.json').read_text(encoding='utf-8'))
    runs = pd.read_csv(output/'per_trial.csv')
    updates = pd.concat([pd.read_csv(output/f'run_{int(run):04d}_decisions.csv')
                         for run in runs.Run], ignore_index=True)
    changes = updates[updates.LoggedAccepted != updates.MeanAccepted]
    outcomes = pd.read_csv(output/'outcomes.csv').set_index('Jacobian')
    count = lambda mask: int(np.count_nonzero(mask))
    row = lambda label, old, new: f'| {label} | {old:,} | {new:,} | {new-old:+,} |'
    outcome_rows = '\n'.join(row(label, int(outcomes.loc['Final', col]), int(outcomes.loc['Mean', col]))
                             for label, col in [('Accepted nominal', 'AcceptedNominal'),
                                                ('Accepted outlier', 'AcceptedOutlier'),
                                                ('Rejected outlier', 'RejectedOutlier'),
                                                ('Rejected nominal', 'RejectedNominal'),
                                                ('Innovation fallback (gating enabled)', 'FallbackGatedUpdates')])
    direction_rows = '\n'.join(
        f'| {label} | {count(mask & changes.Outlier):,} | {count(mask & ~changes.Outlier):,} | {count(mask):,} |'
        for label, mask in [('Accepted to rejected', changes.LoggedAccepted),
                            ('Rejected to accepted', ~changes.LoggedAccepted)])
    fallback_to_residual = count(changes.FinalFallback & ~changes.MeanFallback)
    residual_to_fallback = count(~changes.FinalFallback & changes.MeanFallback)
    both_residual = count(~changes.FinalFallback & ~changes.MeanFallback)
    gap = changes[changes.Time_s == 11400]
    times = changes.groupby('Time_s').size().sort_values(ascending=False).head(10)
    timestamp_rows = '\n'.join(f'| {t:g} | {n} |' for t, n in times.items())
    finite_scores = updates.loc[updates.GateEnabled, ['FinalDistanceSq','MeanDistanceSq','InitialDistanceSq']].to_numpy()
    min_threshold_margin = float(np.nanmin(np.abs(finite_scores-summary['Chi2Bound'])))
    text = f'''# Averaged pseudotime Jacobian: residual gating comparison

Completed 2026-12-02. **{summary['ChangedVsLogged']:,} of {summary['GatedUpdates']:,} gating-enabled decisions ({100*summary['ChangedVsLogged']/summary['GatedUpdates']:.6f}%) change**, across {summary['TrialsWithChanges']} of {summary['Trials']} trials.

## Scope and method

- Filter: `LPF_PostMeasEdit` (DPF with residual editing, no underweighting).
- Archived batch: `{summary['BatchFolder']}`.
- Seeds: {int(runs.Seed.min())} through {int(runs.Seed.max())}, increment 1000.
- {summary['Updates']:,} post-initialization measurement updates, including {summary['Updates']-summary['GatedUpdates']:,} forced-accept warm-up updates. Each trial spans 86,400 seconds.
- These are the 100 trials with full local CSV histories. The remaining summary-only Monte Carlo trials cannot be reconstructed from their summaries and are not included.
- The implemented baseline uses **H at the final provisional posterior**, not the initial H. Both the current and archived filter source use this final-state Jacobian.
- For ten equally spaced pseudotime steps, compute `Hbar = (H(x_0) + ... + H(x_9))/10`. These are the ten Jacobians actually used in the updates. `H(x_10)` is the endpoint Jacobian and is excluded from the average.
- Replace only the Jacobian in `C = R - H P_candidate H^T`: the alternative is `C_mean = R - Hbar P_candidate Hbar^T`. Keep the same nonlinear candidate residual `r = z - h(x_candidate)`, with angle wrapping, and the same candidate posterior covariance.
- Symmetrize C, use lower Cholesky whitening for the squared Mahalanobis distance, and retain the original prior-innovation fallback for a failed Cholesky or nonfinite residual distance. Threshold: {summary['Chi2Bound']}; rejection is strictly greater than the threshold.
- Measurement SDs: {summary['MeasNoiseSD']}. The first {summary['OutlierRejectionDelay']} observations include initialization and are accepted without gating. These parameters were verified in both saved model files.
- Reconstruct rejected candidate updates from the logged state and covariance, which the filter restores to the predicted values after rejection. For accepted updates, evaluate the Jacobians directly at the saved pseudotime states and use the saved final candidate state and covariance. Also replay accepted updates as an independent numerical consistency check.
- Original trajectories remain fixed at every update. Changed decisions do not feed into subsequent states. **This is not a closed-loop rerun and does not establish a change in divergence or RMSE.**

## Changed decisions versus the actual saved filter

| Change | Outliers | Nominal measurements | Total |
| --- | ---: | ---: | ---: |
{direction_rows}

| Outcome | Original final H | Averaged H | Change |
| --- | ---: | ---: | ---: |
{outcome_rows}

Of the changed decisions, {fallback_to_residual} switch from original innovation fallback to the averaged-H residual test; {residual_to_fallback} switch in the other direction; {both_residual} use residual tests in both cases.

At the first post-gap observation, t = 11,400 s, {len(gap)} decisions change ({count(gap.Outlier)} outliers and {count(~gap.Outlier)} nominal measurements). Positive definiteness alone does not establish that the averaged covariance is a better-calibrated nonlinear residual covariance.

Most frequent changed timestamps:

| Time (s) | Changed decisions |
| ---: | ---: |
{timestamp_rows}

## Initial-Jacobian comparison

Using averaged H instead of initial H changes {summary['ChangedVsInitial']:,} decisions. This is a separate hypothetical baseline; the original saved runs use final H. Full transitions are in `changed_vs_initial_decisions.csv`.

## Validation

- Baseline gating mismatches against the saved gain-based decisions: **{summary['BaselineMismatches']} / {summary['Updates']:,}**.
- Maximum norm difference across reconstructed versus saved accepted pseudotime states: {runs.MaxReplayStateError.max():.8g} (six-component state norm, mixed position/velocity units).
- Maximum relative state norm difference: {runs.MaxReplayStateRelativeError.max():.8g}. Severely divergent trials can amplify CSV roundoff during replay; accepted-update decisions and averaged Jacobians use the saved states directly, not the replayed states.
- Maximum relative Frobenius difference in accepted pseudotime covariance: {runs.MaxReplayCovarRelativeError.max():.8g}.
- Maximum measurement-noise-scaled prior innovation error: {runs.MaxInnovationScaledError.max():.8g}.
- Maximum relative Frobenius difference in prior innovation covariance: {runs.MaxSRelativeError.max():.8g}.
- Minimum finite gate-enabled residual-distance separation from the threshold, across the three variants: {min_threshold_margin:.8g}.
- Execution runtime: {summary['ElapsedSeconds']:.1f} seconds using NumPy/Pandas. MATLAB could not start because its licensing services were unavailable; the companion MATLAB implementation is provided but was not executed.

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
python tools/compare_residual_jacobian_averaging.py "{Path(summary['BatchFolder']).as_posix()}" --output comparisons/residual_jacobian_average
```

Or in MATLAB after `setupFilteringPaths`:

```matlab
result = compareResidualJacobianAveraging("{Path(summary['BatchFolder']).as_posix()}");
```
'''
    (output/'report.md').write_text(text, encoding='utf-8')
    repo = Path(__file__).resolve().parents[1]
    batch = Path(summary['BatchFolder'])
    filter_root = batch.parents[2]
    sources = [Path(__file__).resolve(), repo/'shared/analysis/compareResidualJacobianAveraging.m',
               batch/'summary.csv', batch/'metadata.json',
               filter_root/'CartesianPosVelLPF_PostMeasEditSys.m',
               filter_root/'cartesianOrbitalLPF_PostMeasEditSystem.slx',
               repo/'filters/LPF_PostMeasEdit/CartesianPosVelLPF_PostMeasEditSys.m',
               repo/'filters/LPF_PostMeasEdit/cartesianOrbitalLPF_PostMeasEditSystem.slx']
    provenance = {str(path): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources}
    (output/'provenance.json').write_text(json.dumps(provenance, indent=2), encoding='utf-8')


if __name__ == '__main__':
    main()
