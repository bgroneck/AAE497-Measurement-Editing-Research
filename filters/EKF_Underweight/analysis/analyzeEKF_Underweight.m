function analysis = analyzeEKF_Underweight(varargin)
% Generate the EKF plots and summary from saved CSVs.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('EKF_Underweight',varargin{:});
end
