function summary = runLPF_PriorEditAndUnderweightMonteCarlo(numberOfRuns,varargin)
% Run independent Monte Carlo trials for LPF_PriorEditAndUnderweight.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('LPF_PriorEditAndUnderweight',numberOfRuns,varargin{:});
end