# LPF

Basic six-state linearized parameter flow filter, derived by copying `LPF_Underweight` and removing the underweighting term. Its pseudotime innovation covariance is `Phh + R/pseudoTimeDelta`, with no measurement editing gate. It now uses a 60-second measurement schedule, three-hour pause wiring, outlier injection, and noise settings. The first observation initializes from truth plus Gaussian error.

After `setupFilteringPaths`, call `runLPF()`, `analyzeLPF()`, or `runLPFMonteCarlo(20)`. CSVs, plots, and Monte Carlo results go to this folder's `results` subdirectories.
