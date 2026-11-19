function [output, analysis] = runLPF_Underweight(varargin)
% Run the LPF with measurement underweighting.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
[output, analysis] = allFiltersRun('LPF_Underweight',varargin{:});
end
