function [comparison, perRun] = compareMonteCarloRuns(firstBatch, secondBatch, options)
%COMPAREMONTECARLORUNS Compare saved Monte Carlo batches without rerunning filters.
%   T = compareMonteCarloRuns(BATCH1,BATCH2) accepts batch folders or their
%   summary.csv paths. Each input may also be an array of batch paths for
%   the same filter; the saved trials are combined without copying CSVs.
%   Duplicate seeds within either input are rejected. [T,DETAILS] also
%   returns one row per saved trial with its source batch path.
%   compareMonteCarloRuns(...,OutputFile="comparison.csv") saves T.
%   DivergencePositionRMSE_m (default 1e7 m) is an explicit analysis
%   threshold, not a flag recorded by the Monte Carlo runner. Failed
%   trials are kept separate from completed but divergent trials.
%
%   An attempted measurement excludes initialization and the measurement
%   gap. A nonzero logged gain denotes acceptance; any injected outlier
%   channel makes the whole measurement an outlier. A false positive
%   inclusion accepts an outlier; a false negative inclusion rejects a
%   nominal measurement.
%   Rates divide by all attempted samples of the corresponding true class;
%   ratios divide by all accepted or all rejected samples, respectively.
%   Undefined ratios (zero denominator) are NaN, never zero.
arguments
    firstBatch string
    secondBatch string
    options.OutputFile (1,1) string = ""
    options.DivergencePositionRMSE_m (1,1) double {mustBePositive,mustBeFinite} = 1e7
end
first = loadBatches(firstBatch, "First", options.DivergencePositionRMSE_m);
second = loadBatches(secondBatch, "Second", options.DivergencePositionRMSE_m);
perRun = [first.details; second.details];
comparison=[batchCounts(first.details,second.details); ...
    summarizeScope("AllSuccessful",first.details,second.details, ...
    first.details.Success,second.details.Success); ...
    summarizeScope("Nondiverged",first.details,second.details, ...
    first.details.Success & ~first.details.Diverged, ...
    second.details.Success & ~second.details.Diverged)];
comparison.DivergenceThreshold_m=repmat(options.DivergencePositionRMSE_m, ...
    height(comparison),1);
firstCleanSeeds=sort(first.details.Seed(first.details.Success & ~first.details.Diverged));
secondCleanSeeds=sort(second.details.Seed(second.details.Success & ~second.details.Diverged));
if ~isequal(firstCleanSeeds,secondCleanSeeds)
    warning('MonteCarloComparison:UnpairedNondiverged', ...
        'The nondivergent seed sets differ; their summary differences are not paired.');
end
comparison.Properties.Description = sprintf( ...
    'First: %s (%s, %d/%d successful, %d divergent); Second: %s (%s, %d/%d successful, %d divergent). Divergence: position RMSE >= %g m. Differences = Second - First.', ...
    first.name,first.folder,nnz(first.details.Success),height(first.details), ...
    nnz(first.details.Diverged),second.name,second.folder, ...
    nnz(second.details.Success),height(second.details), ...
    nnz(second.details.Diverged),options.DivergencePositionRMSE_m);
fprintf('%s\n',comparison.Properties.Description);
disp(comparison);
if strlength(options.OutputFile)>0
    destination=fileparts(options.OutputFile);
    if strlength(destination)>0 && ~isfolder(destination), mkdir(destination); end
    writetable(comparison,options.OutputFile);
end
end

function combined = loadBatches(paths, label, divergenceThreshold)
assert(~isempty(paths) && isvector(paths), ...
    'MonteCarloComparison:BatchPaths', ...
    'Provide one batch path or a vector of batch paths for %s.',label);
paths=paths(:);
combined=loadBatch(paths(1),label,divergenceThreshold);
for k=2:numel(paths)
    next=loadBatch(paths(k),label,divergenceThreshold);
    assert(next.name==combined.name,'MonteCarloComparison:FilterMismatch', ...
        'All %s batches must belong to the same filter.',label);
    combined.details=[combined.details;next.details];
end
assert(numel(unique(combined.details.Seed))==height(combined.details), ...
    'MonteCarloComparison:DuplicateSeeds', ...
    'Duplicate seeds in %s batches; a trial cannot be counted twice.',label);
combined.details=addvars(combined.details,(1:height(combined.details))', ...
    'After','Run','NewVariableNames','CombinedRun');
combined.folder=strjoin(paths," | ");
end

function counts = batchCounts(first,second)
metrics=["RequestedTrials";"SuccessfulTrials";"FailedTrials"; ...
    "DivergedTrials";"NondivergedTrials"];
firstTotal=[height(first);nnz(first.Success);nnz(~first.Success); ...
    nnz(first.Diverged);nnz(first.Success & ~first.Diverged)];
secondTotal=[height(second);nnz(second.Success);nnz(~second.Success); ...
    nnz(second.Diverged);nnz(second.Success & ~second.Diverged)];
n=numel(metrics);
missingStats=nan(n,1);
counts=table(repmat("BatchCounts",n,1),metrics,repmat("trials",n,1), ...
    missingStats,missingStats,firstTotal,missingStats,missingStats, ...
    secondTotal,missingStats,missingStats, ...
    'VariableNames',{'Scope','Metric','Units','FirstMean','FirstMedian', ...
    'FirstTotalOrPooled','SecondMean','SecondMedian', ...
    'SecondTotalOrPooled','MeanDifference','MedianDifference'});
end

function comparison = summarizeScope(scope,first,second,firstRows,secondRows)
metrics = ["TrialsIncluded"; "PositionRMSE_m"; ...
    "VelocityRMSE_mps"; "MaxPositionError_m"; "CorrectInclusions"; ...
    "FalsePositiveInclusions"; "CorrectExclusions"; ...
    "FalseNegativeInclusions"; "FalsePositiveInclusionRate_pct"; ...
    "FalseNegativeInclusionRate_pct"; "FalsePositiveInclusionRatio_pct"; ...
    "FalseNegativeInclusionRatio_pct"];
units = ["trials"; "m"; "m/s"; "m"; ...
    repmat("measurements",4,1); repmat("%",4,1)];
n=numel(metrics);
firstMean=nan(n,1); firstMedian=nan(n,1); firstPooled=nan(n,1);
secondMean=nan(n,1); secondMedian=nan(n,1); secondPooled=nan(n,1);
firstPooled(1)=nnz(firstRows);
secondPooled(1)=nnz(secondRows);
for i=2:n
    name=metrics(i);
    a=first{firstRows,name};
    b=second{secondRows,name};
    firstMean(i)=mean(a,'omitnan');
    firstMedian(i)=median(a,'omitnan');
    secondMean(i)=mean(b,'omitnan');
    secondMedian(i)=median(b,'omitnan');
    if i>=5 && i<=8
        firstPooled(i)=sum(a,'omitnan');
        secondPooled(i)=sum(b,'omitnan');
    end
end
firstPooled(9:12)=pooledRates(first(firstRows,:));
secondPooled(9:12)=pooledRates(second(secondRows,:));
comparison=table(repmat(scope,n,1),metrics,units,firstMean,firstMedian, ...
    firstPooled,secondMean,secondMedian,secondPooled, ...
    secondMean-firstMean,secondMedian-firstMedian, ...
    'VariableNames',{'Scope','Metric','Units','FirstMean','FirstMedian', ...
    'FirstTotalOrPooled','SecondMean','SecondMedian', ...
    'SecondTotalOrPooled','MeanDifference','MedianDifference'});
end

function batch = loadBatch(path, label, divergenceThreshold)
if isfile(path)
    [parent,filename,extension]=fileparts(path);
    assert(strcmpi(string(filename)+string(extension),"summary.csv"), ...
        'MonteCarloComparison:InputFile', ...
        'Input must be a batch folder or its summary.csv: %s',path);
    path=string(parent);
end
assert(isfolder(path),'MonteCarloComparison:MissingBatch', ...
    'Batch folder does not exist: %s',path);
summaryFile=fullfile(path,'summary.csv');
assert(isfile(summaryFile),'MonteCarloComparison:MissingSummary', ...
    'Expected summary.csv in %s',path);
summary=readtable(summaryFile,'TextType','string');
required=["Run","Seed","Success","PositionRMSE_m", ...
    "VelocityRMSE_mps","MaxPositionError_m"];
assert(all(ismember(required,string(summary.Properties.VariableNames))), ...
    'MonteCarloComparison:SummaryColumns','Missing required summary columns in %s',summaryFile);
assert(height(summary)>0 && numel(unique(summary.Run))==height(summary), ...
    'MonteCarloComparison:RunNumbers','Run numbers must be unique and nonempty.');
name=string(label);
metadataFile=fullfile(path,'metadata.json');
if isfile(metadataFile)
    metadata=jsondecode(fileread(metadataFile));
    if isfield(metadata,'Filter'), name=string(metadata.Filter); end
end
n=height(summary);
correctIn=nan(n,1); falseIn=nan(n,1);
correctEx=nan(n,1); falseEx=nan(n,1);
countColumns=["CorrectInclusions","FalsePositiveInclusions", ...
    "CorrectExclusions","FalseNegativeInclusions"];
hasSavedCounts=all(ismember(countColumns,string(summary.Properties.VariableNames)));
for k=find(logical(summary.Success))'
    if hasSavedCounts
        counts=summary{k,countColumns};
        assert(all(isfinite(counts)) && all(counts>=0) && ...
            all(counts==floor(counts)), ...
            'MonteCarloComparison:SavedCounts', ...
            'Invalid decision counts in %s, run %d.',summaryFile,summary.Run(k));
    else
        csvFolder=fullfile(path,sprintf('run_%04d',summary.Run(k)),'csv');
        assert(isfolder(csvFolder),'MonteCarloComparison:MissingTrial', ...
            'Missing trial CSVs and no saved decision counts: %s',csvFolder);
        counts=monteCarloDecisionCounts(csvFolder);
    end
    [correctIn(k),falseIn(k),correctEx(k),falseEx(k)]=deal(counts(1), ...
        counts(2),counts(3),counts(4));
end
falseInRate=100*safeDivide(falseIn,falseIn+correctEx);
falseExRate=100*safeDivide(falseEx,falseEx+correctIn);
falseInRatio=100*safeDivide(falseIn,falseIn+correctIn);
falseExRatio=100*safeDivide(falseEx,falseEx+correctEx);
perRun=table(repmat(name,n,1),repmat(path,n,1),summary.Run,summary.Seed, ...
    logical(summary.Success),logical(summary.Success) & ...
    (summary.PositionRMSE_m >= divergenceThreshold), ...
    summary.PositionRMSE_m,summary.VelocityRMSE_mps, ...
    summary.MaxPositionError_m,correctIn,falseIn,correctEx,falseEx, ...
    falseInRate,falseExRate,falseInRatio,falseExRatio, ...
    'VariableNames',{'Filter','Batch','Run','Seed','Success','Diverged', ...
    'PositionRMSE_m','VelocityRMSE_mps','MaxPositionError_m', ...
    'CorrectInclusions','FalsePositiveInclusions','CorrectExclusions', ...
    'FalseNegativeInclusions','FalsePositiveInclusionRate_pct', ...
    'FalseNegativeInclusionRate_pct','FalsePositiveInclusionRatio_pct', ...
    'FalseNegativeInclusionRatio_pct'});
batch=struct('name',name,'folder',path,'details',perRun);
end

function rates=pooledRates(details)
goodIn=sum(details.CorrectInclusions,'omitnan');
badIn=sum(details.FalsePositiveInclusions,'omitnan');
goodEx=sum(details.CorrectExclusions,'omitnan');
badEx=sum(details.FalseNegativeInclusions,'omitnan');
rates=100*[safeDivide(badIn,badIn+goodEx); ...
    safeDivide(badEx,badEx+goodIn); ...
    safeDivide(badIn,badIn+goodIn); ...
    safeDivide(badEx,badEx+goodEx)];
end

function ratio=safeDivide(numerator,denominator)
ratio=nan(size(numerator));
valid=denominator>0;
ratio(valid)=numerator(valid)./denominator(valid);
end
