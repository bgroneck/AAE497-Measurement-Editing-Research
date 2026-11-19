function summary = runEKFMonteCarlo(numberOfRuns,varargin)
% Run independent basic EKF Monte Carlo trials.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('EKF',numberOfRuns,varargin{:});
end
