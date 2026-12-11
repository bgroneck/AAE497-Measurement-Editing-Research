function summary = runPFMonteCarlo(numberOfRuns,varargin)
% Run independent Monte Carlo trials for PF.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('PF',numberOfRuns,varargin{:});
end