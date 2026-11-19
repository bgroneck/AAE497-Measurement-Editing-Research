function summary = runLPF_UnderweightMonteCarlo(numberOfRuns,varargin)
% Run independent LPF underweighting trials.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('LPF_Underweight',numberOfRuns,varargin{:});
end
