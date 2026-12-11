function [output, analysis] = runKF(varargin)
% Run KF; accepts allFiltersRun name/value options.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('KF',varargin{:});
end