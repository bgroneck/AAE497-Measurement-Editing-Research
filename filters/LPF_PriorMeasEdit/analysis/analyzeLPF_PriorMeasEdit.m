function analysis = analyzeLPF_PriorMeasEdit(varargin)
% Plot the saved CSVs for LPF_PriorMeasEdit; optionally pass a results root.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('LPF_PriorMeasEdit',varargin{:});
end