function analysis = analyzePF(varargin)
% Plot the saved CSVs for PF; optionally pass a results root.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
addpath(root); setupFilteringPaths();
analysis = allFiltersAnalyze('PF',varargin{:});
end