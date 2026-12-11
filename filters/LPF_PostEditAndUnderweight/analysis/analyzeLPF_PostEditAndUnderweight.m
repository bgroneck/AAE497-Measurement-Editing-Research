function analysis = analyzeLPF_PostEditAndUnderweight(varargin)
% Analyze the post edited and underweighted LPF outputs.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('LPF_PostEditAndUnderweight',varargin{:});
end
