function analysis = analyzeLPF_PriorEditAndUnderweight(varargin)
% Plot the saved CSVs for LPF_PriorEditAndUnderweight; optionally pass a results root.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('LPF_PriorEditAndUnderweight',varargin{:});
end