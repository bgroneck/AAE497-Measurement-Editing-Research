function analysis = analyzeLPF_PostMeasEdit(varargin)
% Plot the saved CSVs for LPF_PostMeasEdit; optionally pass a results root.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('LPF_PostMeasEdit',varargin{:});
end