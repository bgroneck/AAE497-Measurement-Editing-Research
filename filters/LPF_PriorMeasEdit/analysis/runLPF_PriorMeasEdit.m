function [output, analysis] = runLPF_PriorMeasEdit(varargin)
% Run LPF_PriorMeasEdit; accepts allFiltersRun name/value options.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('LPF_PriorMeasEdit',varargin{:});
end