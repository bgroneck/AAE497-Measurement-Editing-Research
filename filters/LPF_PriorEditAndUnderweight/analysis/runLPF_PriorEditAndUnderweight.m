function [output, analysis] = runLPF_PriorEditAndUnderweight(varargin)
% Run LPF_PriorEditAndUnderweight; accepts allFiltersRun name/value options.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('LPF_PriorEditAndUnderweight',varargin{:});
end