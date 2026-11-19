function summary = runLPF_PostEditAndUnderweightMonteCarlo(numberOfRuns,varargin)
% Run independent post editing and underweighting LPF trials.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
summary = allFiltersMonteCarlo('LPF_PostEditAndUnderweight',numberOfRuns,varargin{:});
end
