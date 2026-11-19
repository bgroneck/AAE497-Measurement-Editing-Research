# EKF

Implemented as a six-state orbital extended Kalman filter with range, azimuth, and elevation observations. It uses the ordinary Kalman gain, without measurement editing or underweighting. The first observation initializes the state from truth plus Gaussian error; later observation pulses update the state with a wrapped angular innovation and a Joseph covariance update. It propagates between observations.

The model was copied from the EKF underweighting model. Its MATLAB System block now references `CartesianPosVelEKFSys`, and its output callback writes under `EKF`. The copied model now uses a 60-second measurement pulse, three-hour measurement pause wiring, noise generation, and saved filter noise settings. Check these inputs before comparing variants as matched experiments.

After `setupFilteringPaths`, use `runEKF()`, `analyzeEKF()`, or `runEKFMonteCarlo(20)`. Results are written to this filter's `results/csv`, `results/plots`, and `results/monte_carlo` folders.
