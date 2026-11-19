function summary = runEKF_PriorMeasEditMonteCarlo(numberOfRuns,varargin)
% Run independent Monte Carlo trials for EKF_PriorMeasEdit.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('EKF_PriorMeasEdit',numberOfRuns,varargin{:});
end