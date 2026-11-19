function summary = runEKF_PriorEditAndUnderweightMonteCarlo(numberOfRuns,varargin)
% Run independent Monte Carlo trials for EKF_PriorEditAndUnderweight.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('EKF_PriorEditAndUnderweight',numberOfRuns,varargin{:});
end