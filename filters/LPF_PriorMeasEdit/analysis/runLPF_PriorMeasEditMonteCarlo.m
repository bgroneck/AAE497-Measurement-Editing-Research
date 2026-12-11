function summary = runLPF_PriorMeasEditMonteCarlo(numberOfRuns,varargin)
% Run independent Monte Carlo trials for LPF_PriorMeasEdit.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('LPF_PriorMeasEdit',numberOfRuns,varargin{:});
end