function summary = runLPF_PostMeasEditMonteCarlo(numberOfRuns,varargin)
% Run independent Monte Carlo trials for LPF_PostMeasEdit.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('LPF_PostMeasEdit',numberOfRuns,varargin{:});
end