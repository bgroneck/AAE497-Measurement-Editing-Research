# Orbital EKF results

The model StopFcn calls saveEKFSimulationCSVs and analyzeEKFFilterResults.
Both functions are in `matlabFunctions/ExtendedKalmanFilter`. Run
`setupFilteringPaths` from the repository root before using them manually.
CSV files are written here with the model name as prefix. Figures and
 ekf_filter_summary.csv are written to plots/ after a successful run.

State CSVs use meters and meters/second. Measurement, innovation, and
post-fit residual CSVs use range in meters and azimuth/elevation in radians.
P is 6x6, S is 3x3, and K is 6x3; matrix columns are serialized column-first.

Current fixed 20-output exporter mapping: filtered 1/2, truth 10/17,
measurements 14/15/16, ideal measurements 18/19/20, outlier flags 11/12/13,
update flag 3, initialized flag 4, P 5, innovation 6, S 7, K 8,
post-fit residual 9.

NIS has a nominal expected value of 3 for nominal Gaussian measurements;
NEES has a nominal expected value of 6. Injected outliers violate that
nominal NIS assumption. Initialization is excluded from update statistics.
