function analysis = analyzeEKF(varargin)
% Generate plots and summary from the basic EKF CSVs.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('EKF',varargin{:});
end
