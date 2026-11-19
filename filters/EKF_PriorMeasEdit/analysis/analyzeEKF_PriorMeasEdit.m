function analysis = analyzeEKF_PriorMeasEdit(varargin)
% Plot the saved CSVs for EKF_PriorMeasEdit; optionally pass a results root.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('EKF_PriorMeasEdit',varargin{:});
end