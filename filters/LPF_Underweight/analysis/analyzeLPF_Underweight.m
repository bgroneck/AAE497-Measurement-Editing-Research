function analysis = analyzeLPF_Underweight(varargin)
% Plot and summarize saved LPF underweighting CSVs.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('LPF_Underweight',varargin{:});
end
