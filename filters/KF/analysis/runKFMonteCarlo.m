function summary = runKFMonteCarlo(numberOfRuns,varargin)
% Run independent Monte Carlo trials for KF.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('KF',numberOfRuns,varargin{:});
end