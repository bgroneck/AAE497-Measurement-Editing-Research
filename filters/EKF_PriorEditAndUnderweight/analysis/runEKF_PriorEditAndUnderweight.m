function [output, analysis] = runEKF_PriorEditAndUnderweight(varargin)
% Run EKF_PriorEditAndUnderweight; accepts allFiltersRun name/value options.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('EKF_PriorEditAndUnderweight',varargin{:});
end