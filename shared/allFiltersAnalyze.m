function analysis = allFiltersAnalyze(id, resultsRoot)
entry = allFiltersEntry(id);

if nargin < 2 || strlength(string(resultsRoot)) == 0
    resultsRoot = entry.results;
end
csvFolder = fullfile(resultsRoot,'csv');

switch entry.family
    case 'KF'
        analysis = analyzeKalmanFilterResults(csvFolder,entry.model,true,'off');
    case 'PF'
        analysis = analyzeParameterFlowFilterResults(csvFolder,entry.model,true,'off');
    case 'EKF'
        analysis = analyzeEKFFilterResults(csvFolder,entry.model,true,'off');
    case 'LPF'
        analysis = analyzeLinearizedParameterFlowFilterResults(csvFolder,entry.model,true,'off');
end
end
