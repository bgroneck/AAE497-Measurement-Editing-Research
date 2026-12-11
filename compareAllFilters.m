function result = compareAllFilters(ids, outputFolder)
% Compare existing single-run CSVs; report whether inputs actually match.
arguments
    ids (1,:) string
    outputFolder (1,1) string = ""
end
root=setupFilteringPaths();
if strlength(outputFolder)==0
    outputFolder=fullfile(root,'comparisons');
end
runs=repmat(struct('Name',"",'Folder',"",'Prefix',"",'MeasurementSpace',""),1,numel(ids));
for k=1:numel(ids)
    entry=allFiltersEntry(ids(k));
    space="Cartesian";
    if ismember(string(entry.family),["EKF","LPF"]), space="RangeAngle"; end
    runs(k)=struct('Name',ids(k),'Folder',string(fullfile(entry.results,'csv')), ...
        'Prefix',string(entry.model),'MeasurementSpace',space);
end
result=compareOrbitalFilterResults(runs,outputFolder,true);
end
