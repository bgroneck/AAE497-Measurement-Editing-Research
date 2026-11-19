function summary = runEKF_UnderweightMonteCarlo(numberOfRuns,varargin)
% Run independent underweighted EKF Monte Carlo trials.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('EKF_Underweight',numberOfRuns,varargin{:});
end
