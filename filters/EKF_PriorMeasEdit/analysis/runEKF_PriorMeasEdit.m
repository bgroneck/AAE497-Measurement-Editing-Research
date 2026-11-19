function [output, analysis] = runEKF_PriorMeasEdit(varargin)
% Run EKF_PriorMeasEdit; accepts allFiltersRun name/value options.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('EKF_PriorMeasEdit',varargin{:});
end