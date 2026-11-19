function [output, analysis] = runPF(varargin)
% Run PF; accepts allFiltersRun name/value options.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('PF',varargin{:});
end