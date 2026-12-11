function [output, analysis] = runLPF_PostMeasEdit(varargin)
% Run LPF_PostMeasEdit; accepts allFiltersRun name/value options.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('LPF_PostMeasEdit',varargin{:});
end