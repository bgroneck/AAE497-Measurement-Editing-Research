function [output, analysis] = runEKF_Underweight(varargin)
% Run the EKF with measurement underweighting.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('EKF_Underweight',varargin{:});
end
