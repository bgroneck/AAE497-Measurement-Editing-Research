# Saved-model comparison settings (2026-11-19)

The twelve active saved models use the same orbit file and `CatalogNumber == 5` in identical `InitFcn` callbacks. All use a one-second MATLAB System `TimeStep`, a 60-second active measurement pulse, 60-second random sources, an open measurement pause `600 < t < 11400` seconds, and saved `StopTime=86400`. The pause switches suppress both the observation and the update flag. At the exact boundaries, the interval is false: the scheduled measurement at 600 s is allowed, and the next one is at 11400 s. The first pulse starts at zero according to the saved pulse block; the effective compiled execution times still require a Simulink runtime check.

The seed roles are fixed in the saved blocks and applied as `trial Seed + offset` by `allFiltersRun` (including Monte Carlo). The nominal Gaussian roles are range/azimuth/elevation 1101–1103, Cartesian position 2101–2103 and velocity 2201–2203. Outlier Gaussian roles are range/azimuth/elevation 1201–1203, Cartesian position 2301–2303 and velocity 2401–2403. All Uniform Random Number blocks share 3001, including the Cartesian position and velocity switches and the three range/angle switches. Thus all channels switch to outliers on the same event, and different sensor types use the same event schedule while retaining their own nominal and outlier Gaussian streams. The measurement vectors and units remain sensor specific. The model's filter initialization stream uses `trial Seed + 900`. Saved blocks use the offsets directly for a run without an explicit seed. Shared base seeds alone did not provide pairing under the previous sorted-block override.

The KF's active `Random Number9` first velocity nominal source was saved at variance `1000^2`; it now uses `150^2` and the first velocity nominal seed. The other two nominal velocity channels already used `150^2`. Commented-out experimental blocks remain commented, but their sampling and seed roles are standardized as well.

## Effective settings by model

All values below are saved block properties. The associated MATLAB System class defaults agree with them. `R SD` and `Q SD` are standard deviations; setup builds the diagonal covariances by squaring them. The same initial state initialization mechanism is used within each filter family.

| Model | Sensor | R SD | Q SD | Pseudo steps | Underweight | Editing threshold and warmup |
| --- | --- | --- | --- | --- | --- | --- |
| KF | Cartesian | C | K | — | — | — |
| PF | Cartesian | C | K | 10 | — | — |
| EKF | Range/angle | A | A-Q | — | — | — |
| EKF_PriorMeasEdit | Range/angle | A | A-Q | — | — | 16.266; 10 updates |
| EKF_Underweight | Range/angle | A | A-Q | - | 5/6 | - |
| EKF_PriorEditAndUnderweight | Range/angle | A | A-Q | - | 5/6 | 16.266; 10 updates |
| LPF | Range/angle | A | A-Q | 10 | — | — |
| LPF_PriorMeasEdit | Range/angle | A | A-Q | 10 | — | 16.266; 10 updates |
| LPF_PostMeasEdit | Range/angle | A | A-Q | 10 | — | 16.266; 10 updates |
| LPF_Underweight | Range/angle | A | A-Q | 10 | 5/6 | - |
| LPF_PriorEditAndUnderweight | Range/angle | A | A-Q | 10 | 5/6 | 16.266; 10 updates |
| LPF_PostEditAndUnderweight | Range/angle | A | A-Q | 10 | 5/6 | 16.266; 10 updates |

`C = [1000, 1000, 1000, 150, 150, 150]` (m and m/s); `K = [0.5, 0.5, 0.5, 1, 1, 1]`; `A = [1000, 0.00014286, 0.00014286]` (m and radians); `A-Q = [0.5, 0.5, 0.5, 3, 3, 3]`. The common range/angle Q is a **provisional controlled-comparison baseline**, selected from the existing LPF class defaults and EKF prior-edit model; no Q here is established as optimal. Tune after NIS/NEES and estimation-error analysis. The models explicitly override their classes' `MeasNoiseSD`, `ProcNoiseSD`, `TimeStep`, and, when present, `PseudoTimeSteps`, `UnderWeightFactor`, `Chi2Bound`, and `OutlierRejectionDelay` with the matching values. During setup, `MeasurementNoiseCovar`, `ProcessNoiseCovar`, and initial innovation covariance derive from these SD properties; the first valid measurement initializes the state using a separate fixed initial-state SD vector.

The underweighted models now use `UnderWeightFactor = 5/6` in both their class defaults and saved System block parameters. The five-run Monte Carlo batches created earlier on 2026-11-19 used `0.9`; their saved results remain a separate baseline and do not reflect the new factor.

Editing warmup is counted by enabled measurement **opportunities**, not by elapsed seconds: the first observation sets `MeasurementCount=1`, subsequent enabled observations increment it even if editing later rejects one, and the test is `MeasurementCount > 10`. The count is not reset by the pause. With a pulse at 0 and measurements through 600 s, the count is already 11 when the pause begins, so editing is active when observations resume at 11400 s. Post editing applies its decision after the LPF pseudo-time update; prior editing checks the innovation beforehand. This algorithmic distinction remains.

## Validation and limits

A static archive audit passed all twelve saved models for stop time, propagation step, 60-second random sampling, shared event seed, Q/R, open interval bounds, and identical orbit initialization callbacks. The saved model changes affect only block parameters, except for the KF velocity-noise correction; the trial runner now assigns seeds by physical role. MATLAB R2024b startup was attempted with an isolated writable `MATLAB_PREFDIR`, but it stopped before loading a model with MathWorks services error 5202. Compiled sample times and actual updates at 0, 600, 660, 11340, 11400, 11460, and 86400 s therefore remain **unverified**. Run a single trial per sensor family through 11460 s and inspect logged measurement/update flags and input equality at those instants when MATLAB is available; compile every model and check its sample-time report. A full-day, multi-trial run was not launched.

Previously generated outputs were made with different noise rates, covariances, seeds or stop times and are **not directly paired** with this experiment. Preserve separate result folders and regenerate matched trials before comparing algorithms. Sensor representation (Cartesian versus range/angle), pseudo-time, editing stage, and underweighting are intentional remaining differences.
