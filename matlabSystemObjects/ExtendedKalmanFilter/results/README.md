# Orbital EKF results

The model StopFcn calls saveEKFSimulationCSVs and analyzeEKFFilterResults.
CSV files are written here with the model name as prefix. Figures and
 ekf_filter_summary.csv are written to plots/ after a successful run.

State CSVs use meters and meters/second. Measurement, innovation, and
post-fit residual CSVs use range in meters and azimuth/elevation in radians.
P is 6x6, S is 3x3, and K is 6x3; matrix columns are serialized column-first.

Exporter mapping (root output ports): filtered 1/2, truth 17/28,
measurements 25/32/27, ideal measurements 29/30/31, outlier flags 22/23/24,
update flag 8, initialized flag 9, P 10, innovation 11, S 12, K 13,
post-fit residual 14. The remaining legacy outputs are ignored.

NIS has a nominal expected value of 3 for nominal Gaussian measurements;
NEES has a nominal expected value of 6. Injected outliers violate that
nominal NIS assumption. Initialization is excluded from update statistics.
