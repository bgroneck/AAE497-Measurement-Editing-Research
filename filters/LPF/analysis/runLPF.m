function [output, analysis] = runLPF(varargin)
% Run the basic linearized parameter flow filter.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('LPF',varargin{:});
end
