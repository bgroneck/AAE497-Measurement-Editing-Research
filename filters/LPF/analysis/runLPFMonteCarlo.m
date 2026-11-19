function summary = runLPFMonteCarlo(numberOfRuns,varargin)
% Run independent basic LPF trials.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('LPF',numberOfRuns,varargin{:});
end
