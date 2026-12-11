function entry = allFiltersEntry(id, requireImplementation)
% Resolve one of the twelve registered filter variants.
if nargin < 2
    requireImplementation = true;
end

root = fileparts(fileparts(mfilename('fullpath')));
entries = jsondecode(fileread(fullfile(root,'filter_registry.json')));
index = find(strcmp({entries.id}, char(id)),1);
assert(~isempty(index),'AllFilters:UnknownFilter','Unknown filter: %s',id);
entry = entries(index);

entry.folder = fullfile(root,'filters',entry.id);
entry.results = fullfile(entry.folder,'results');
entry.modelFile = fullfile(entry.folder,[entry.model '.slx']);

if requireImplementation
    assert(entry.implemented,'AllFilters:NotImplemented', ...
        '%s is a documented placeholder, not an implemented filter.',entry.id);
end
end
