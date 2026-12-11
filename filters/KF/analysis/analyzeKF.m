function analysis = analyzeKF(varargin)
% Plot the saved CSVs for KF; optionally pass a results root.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('KF',varargin{:});
end