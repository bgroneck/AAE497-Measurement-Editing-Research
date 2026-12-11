function analysis = allFiltersSaveOutput(id, output, resultsRoot, makePlots)
% Serialize a fresh SimulationOutput and optionally run the family analysis.
entry = allFiltersEntry(id);

if nargin < 3 || strlength(string(resultsRoot)) == 0
    resultsRoot = entry.results;
end
if nargin < 4
    makePlots = true;
end

csvFolder = fullfile(resultsRoot,'csv');

switch entry.family
    case 'KF'
        saveFilterSimulationCSVs(output,csvFolder,entry.model);
    case 'PF'
        saveParameterFlowSimulationCSVs(output,csvFolder,entry.model);
    case 'EKF'
        saveEKFSimulationCSVs(output,csvFolder,entry.model);
    case 'LPF'
        saveLinearizedParameterFlowSimulationCSVs(output,csvFolder,entry.model);
end

analysis = [];
if makePlots
    analysis = allFiltersAnalyze(id,resultsRoot);
end
end
