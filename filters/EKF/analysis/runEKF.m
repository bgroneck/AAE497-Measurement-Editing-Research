function [output, analysis] = runEKF(varargin)
% Run the basic orbital EKF and export its results.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('EKF',varargin{:});
end
