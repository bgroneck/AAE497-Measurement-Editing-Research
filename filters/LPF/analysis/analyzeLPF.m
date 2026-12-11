function analysis = analyzeLPF(varargin)
% Analyze the basic LPF's saved outputs.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('LPF',varargin{:});
end
