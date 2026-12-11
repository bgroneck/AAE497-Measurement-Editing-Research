# EKF_Underweight

Implemented as a standalone six-state range/angle EKF with measurement underweighting and no innovation gate. Its gain expression matches the existing EKF prior editing and underweighting implementation, with `UnderWeightFactor = 5/6` by default. It predicts at each time step and corrects only on an observation pulse. Initialization uses the truth state plus seeded Gaussian noise, as in the related EKF models.

The Simulink model was copied from the prior editing and underweighting model, then linked to this class and this filter's output callback. Its measurement pulse period is now 60 seconds and it retains the source model's three-hour pause wiring and noise settings. Input-matched comparisons require checking those settings.

After `setupFilteringPaths`, use `runEKF_Underweight()`, `analyzeEKF_Underweight()`, or `runEKF_UnderweightMonteCarlo(20)`. Single-run CSVs and plots go in `results/csv` and `results/plots`; Monte Carlo batches go in `results/monte_carlo`.
