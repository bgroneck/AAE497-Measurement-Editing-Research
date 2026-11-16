function repositoryRoot = setupFilteringPaths()
% Add project code paths without adding results, caches, or templates.
% Run once from the repository root, or add that root before calling.
repositoryRoot = fileparts(mfilename('fullpath'));
addpath(repositoryRoot);
groups = {'KalmanFilter','ExtendedKalmanFilter','ParameterFlowFilter', ...
    'LinearizedParameterFlowFilter','Shared'};
for index = 1:numel(groups)
    addpath(fullfile(repositoryRoot,'matlabFunctions',groups{index}));
end
for index = 1:3
    addpath(fullfile(repositoryRoot,'matlabSystemObjects',groups{index}));
end
addpath(fullfile(repositoryRoot,'orbitGeneration'));
for variant = ["PriorInnovation","PostResidual"]
    run = linearizedParameterFlowRun(variant);
    addpath(fileparts(run.Folder));
end
end
