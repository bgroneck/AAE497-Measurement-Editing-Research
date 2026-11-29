function newBatches = runAdditionalMonteCarlo(filterNames, numberOfRuns, options)
%RUNADDITIONALMONTECARLO Add paired, unused trials to existing filter results.
%   NEW = runAdditionalMonteCarlo(["EKF","LPF"],100) runs 100 new trials
%   per filter, using identical base seeds for the requested filters.
%   Existing summary.csv seeds AND reserved seeds in metadata.json are
%   checked before assigning a new range. Results remain in each filter's
%   results/monte_carlo folder and work with compareMonteCarloRuns.
%   Each completed batch is saved independently before SDI cleanup.
%
%   Optional: BatchSize=50, StopTime="86400", ClearSDI=true.
%   Run this after any other MATLAB Monte Carlo job has finished. If SDI
%   cleanup fails, the completed batch remains saved; restart MATLAB before
%   calling this function again. A new call always requests *additional*
%   trials, rather than resuming an unfinished previous request.
arguments
    filterNames
    numberOfRuns (1,1) double {mustBeInteger,mustBePositive}
    options.BatchSize (1,1) double {mustBeInteger,mustBePositive} = 50
    options.StopTime (1,1) string = "86400"
    options.ClearSDI (1,1) logical = true
end

setupFilteringPaths();
names = string(filterNames);
assert(isvector(names) && ~isempty(names) && ...
    ~any(ismissing(names) | strlength(names)==0), ...
    'AdditionalMonteCarlo:FilterNames', ...
    'Provide one filter name or a vector of filter names.');
names = names(:);
assert(numel(unique(names)) == numel(names), ...
    'AdditionalMonteCarlo:DuplicateFilter', ...
    'List each filter once; numberOfRuns is already per filter.');

highestSeed = 9000;
for k = 1:numel(names)
    entry = allFiltersEntry(names(k));
    parent = fullfile(entry.results,'monte_carlo');
    metadataFiles = dir(fullfile(parent,'*','metadata.json'));
    for j = 1:numel(metadataFiles)
        file = fullfile(metadataFiles(j).folder,metadataFiles(j).name);
        metadata = jsondecode(fileread(file));
        if isfield(metadata,'BaseSeed') && isfield(metadata,'RequestedRuns')
            highestSeed = max(highestSeed, ...
                double(metadata.BaseSeed) + 1000*(double(metadata.RequestedRuns)-1));
        end
    end
    summaryFiles = dir(fullfile(parent,'*','summary.csv'));
    for j = 1:numel(summaryFiles)
        file = fullfile(summaryFiles(j).folder,summaryFiles(j).name);
        saved = readtable(file,Delimiter=",",VariableNamingRule="preserve");
        assert(ismember('Seed',saved.Properties.VariableNames), ...
            'AdditionalMonteCarlo:MissingSeed', ...
            'Cannot determine the seeds in %s.',file);
        if ~isempty(saved)
            highestSeed = max(highestSeed,max(saved{:,"Seed"}));
        end
    end
end

firstSeed = 1000*ceil((highestSeed+1)/1000);
assert(firstSeed + 1000*(numberOfRuns-1) <= 2^32-3002, ...
    'AdditionalMonteCarlo:SeedRange','No room for the requested seed range.');
fprintf('New seeds for each filter: %d to %d, increment 1000.\n', ...
    firstSeed,firstSeed+1000*(numberOfRuns-1));

newBatches = table('Size',[0 6], ...
    'VariableTypes',{'string','double','string','double','double','double'}, ...
    'VariableNames',{'Filter','BaseSeed','Batch','Requested','Successful','Failed'});
for startIndex = 0:options.BatchSize:(numberOfRuns-1)
    count = min(options.BatchSize,numberOfRuns-startIndex);
    baseSeed = firstSeed+1000*startIndex;
    for k = 1:numel(names)
        id = names(k);
        summary = allFiltersMonteCarlo(id,count,BaseSeed=baseSeed, ...
            StopTime=options.StopTime,SaveTrialCSVs=false,MakePlots=false);
        batch = string(fileparts(summary.RunFolder(1)));
        newBatches(end+1,:) = {id,baseSeed,batch,count, ...
            nnz(summary.Success),nnz(~summary.Success)};
        assert(isequal(summary.Seed,baseSeed+1000*(0:count-1)') && ...
            all(summary.Success), ...
            'AdditionalMonteCarlo:FailedTrials', ...
            'Inspect %s: one or more trials failed or seeds differ.',batch);
        if options.ClearSDI
            try
                Simulink.sdi.clear
            catch exception
                error('AdditionalMonteCarlo:SDIClear', ...
                    ['Batch saved in %s, but SDI cleanup failed: %s. ' ...
                     'Restart MATLAB before running more trials.'], ...
                    batch,exception.message);
            end
        end
    end
end
end
