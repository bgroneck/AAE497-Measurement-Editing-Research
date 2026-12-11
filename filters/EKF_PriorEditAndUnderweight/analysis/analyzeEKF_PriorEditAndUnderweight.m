function analysis = analyzeEKF_PriorEditAndUnderweight(varargin)
% Plot the saved CSVs for EKF_PriorEditAndUnderweight; optionally pass a results root.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('EKF_PriorEditAndUnderweight',varargin{:});
end