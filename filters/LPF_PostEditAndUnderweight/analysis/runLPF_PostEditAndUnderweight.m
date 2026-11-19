function [output, analysis] = runLPF_PostEditAndUnderweight(varargin)
% Run the LPF with post editing and underweighting.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('LPF_PostEditAndUnderweight',varargin{:});
end
