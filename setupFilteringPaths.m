function root = setupFilteringPaths()
% Set up this checkout without adding results or generated caches.
root = fileparts(mfilename('fullpath'));
addpath(root, fullfile(root,'shared'), fullfile(root,'shared','analysis'));
addpath(fullfile(root,'orbitGeneration'));

entries = jsondecode(fileread(fullfile(root,'filter_registry.json')));

for k = 1:numel(entries)
    folder = fullfile(root,'filters',entries(k).id);
    addpath(folder, fullfile(folder,'analysis'));
end
end
