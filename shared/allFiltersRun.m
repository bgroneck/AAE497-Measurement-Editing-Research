function [output, analysis] = allFiltersRun(id, options)
% Run a saved model without changing its file, timing, or tuning.
arguments
    id (1,1) string
    options.StopTime (1,1) string = ""
    options.ResultsFolder (1,1) string = ""
    options.SaveOutputs (1,1) logical = true
    options.MakePlots (1,1) logical = true
    options.Seed (1,1) double = NaN
end
setupFilteringPaths();
entry = allFiltersEntry(id);

alreadyLoaded = bdIsLoaded(entry.model);
if alreadyLoaded
    assert(strcmp(get_param(entry.model,'Dirty'),'off'), ...
        'AllFilters:UnsavedModel','Save or close unsaved model %s before running.',entry.model);
    assert(strcmpi(get_param(entry.model,'FileName'),entry.modelFile), ...
        'AllFilters:WrongModel','A model with this name is loaded from another location.');
else
    load_system(entry.modelFile);
    modelCleanup = onCleanup(@() close_system(entry.model,0));
end

oldFolder = pwd;
folderCleanup = onCleanup(@() cd(oldFolder));
cd(entry.folder);

input = Simulink.SimulationInput(entry.model);
% Explicit post-simulation export prevents reading an older base-workspace out.
input = input.setModelParameter('StopFcn','','SaveOutput','on', ...
    'OutputSaveName','yout','SaveFormat','Dataset','ReturnWorkspaceOutputs','on');
if strlength(options.StopTime) > 0
    input = input.setModelParameter('StopTime',char(options.StopTime));
end

if isfinite(options.Seed)
    validateattributes(options.Seed,{'double'},{'scalar','integer','nonnegative','<=',2^32-3002});
    originalRng = rng;
    rngCleanup = onCleanup(@() rng(originalRng));

    gaussianBlocks = string(find_system(entry.model,'LookUnderMasks','all', ...
        'FollowLinks','on','BlockType','RandomNumber'));
    uniformBlocks = string(find_system(entry.model,'LookUnderMasks','all', ...
        'FollowLinks','on','BlockType','UniformRandomNumber'));
    randomBlocks = sort(unique([gaussianBlocks(:);uniformBlocks(:)]));

    for k = 1:numel(randomBlocks)
        block = char(randomBlocks(k));
        offset = pairedRandomSeedOffset(entry.family,get_param(block,'Name'), ...
            get_param(block,'BlockType'));
        input = input.setBlockParameter(char(randomBlocks(k)), ...
            'Seed',sprintf('%u',options.Seed+offset));
    end
    init = string(get_param(entry.model,'InitFcn')) + newline + ...
        sprintf("rng(%u,'twister');",options.Seed+900);
    input = input.setModelParameter('InitFcn',char(init));

    systemBlocks = find_system(entry.model,'BlockType','MATLABSystem');
    for k = 1:numel(systemBlocks)
        input = input.setBlockParameter(systemBlocks{k},'SimulateUsing','Interpreted execution');
    end
end

output = sim(input);
assert(strlength(string(output.ErrorMessage))==0, ...
    'AllFilters:SimulationFailed','%s',output.ErrorMessage);

analysis = [];
if options.SaveOutputs
    analysis = allFiltersSaveOutput(id,output,options.ResultsFolder,options.MakePlots);
end
end
