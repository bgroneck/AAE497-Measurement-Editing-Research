function [summary,aggregate] = runLinearizedParameterFlowMonteCarlo(numberOfRuns,options)
% Sequential, memory-bounded LPF runs, optionally paired with EKF.
% SimulationInput overrides never save or directly edit loaded models.
arguments
    numberOfRuns (1,1) double {mustBeInteger,mustBePositive}
    options.BaseSeed (1,1) double {mustBeInteger,mustBeNonnegative} = 10000
    options.StopTime (1,1) string = "3600"
    options.PseudoTimeSteps (1,1) double {mustBeInteger,mustBePositive} = 10
    options.PairedEKF (1,1) logical = false
    options.SaveSummary (1,1) logical = true
    options.ResultsFolder (1,1) string = ""
    options.DivergencePosition_m (1,1) double {mustBePositive} = 1e7
end
root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
models=["cartesianOrbitalLPFFilterSystem","cartesianOrbitalExtendedKalmanFilterSystem"];
folders=["LinearizedParameterFlowFilter","ExtendedKalmanFilter"];
names=["LPF","EKF"];
count=1+options.PairedEKF;
oldPath=path; pathCleanup=onCleanup(@()path(oldPath));
addpath(root); setupFilteringPaths();
oldRng=rng; rngCleanup=onCleanup(@()rng(oldRng));
owned=false(1,count);
modelCleanup=cell(1,count);
for f=1:count
    addpath(fullfile(root,'matlabSystemObjects',folders(f)));
    owned(f)=~bdIsLoaded(models(f)); load_system(models(f));
    if owned(f), modelCleanup{f}=onCleanup(@()close_system(models(f),0)); end
end
rows=repmat(emptyRow(),numberOfRuns*count,1);
for run=1:numberOfRuns
    seed=options.BaseSeed+1000*(run-1);
    assert(seed+999<2^32,'Seeds exceed uint32 range.');
    signatures=cell(1,count);
    for f=1:count
        index=(run-1)*count+f; row=emptyRow();
        row.Run=run; row.Seed=seed; row.Filter=names(f);
        row.InitializationSeed=seed+900; row.StopTime=options.StopTime;
        if f==1, row.PseudoTimeSteps=options.PseudoTimeSteps; end
        try
            model=models(f); block=model+"/CartesianPosVelKalmanFilterSys";
            input=Simulink.SimulationInput(model);
            input=input.setModelParameter('StopFcn','','SaveOutput','on', ...
                'OutputSaveName','yout','SaveFormat','Dataset', ...
                'ReturnWorkspaceOutputs','on','SimulationMode','normal', ...
                'StopTime',char(options.StopTime));
            % MATLAB System code generation has a separate RNG. Interpreted
            % execution makes the unchanged randn initialization seedable.
            input=input.setBlockParameter(block,'SimulateUsing','Interpreted execution');
            originalInit=string(get_param(model,'InitFcn'));
            input=input.setModelParameter('InitFcn',char(originalInit+newline+ ...
                sprintf("rng(%u,'twister');",seed+900)));
            if f==1
                input=input.setBlockParameter(block,'PseudoTimeSteps',num2str(options.PseudoTimeSteps));
            end
            random=sort(string(find_system(model,'LookUnderMasks','all', ...
                'FollowLinks','on','BlockType','RandomNumber')));
            triggers=sort(string(find_system(model,'SearchDepth',1,'BlockType','UniformRandomNumber')));
            assert(numel(triggers)==3,'Expected three outlier trigger sources.');
            relative=extractAfter(random,strlength(model)+1);
            if f==1
                randomNames=relative;
            else
                assert(isequal(relative,randomNames),'Paired noise-source names differ.');
            end
            for b=1:numel(random)
                input=input.setBlockParameter(random(b),'Seed',sprintf('%u',seed+b));
            end
            for b=1:numel(triggers)
                input=input.setBlockParameter(triggers(b),'Seed',sprintf('%u',seed+numel(random)+1));
            end
            delay=str2double(get_param(block,'OutlierRejectionDelay'));
            if isnan(delay), delay=slResolve(get_param(block,'OutlierRejectionDelay'),block); end
            output=sim(input);
            [row,signatures{f}]=reduce(output,row,f==1,delay,options.DivergencePosition_m);
            clear output
        catch exception
            row.ErrorMessage=string(exception.message);
        end
        rows(index)=row;
    end
    if count==2
        paired=~isempty(signatures{1}) && ~isempty(signatures{2}) && ...
            isequaln(signatures{1},signatures{2});
        for f=1:count, rows((run-1)*count+f).MatchedInputs=paired; end
        if ~paired
            warning('LPF:UnmatchedPair','Run %d has unmatched inputs/initialization or a failed simulation.',run);
        end
    end
    fprintf('Completed LPF experiment %d/%d.\n',run,numberOfRuns);
end
summary=struct2table(rows); aggregate=table;
for f=1:count
    mask=summary.Filter==names(f);
    valid=mask & summary.Success & ~summary.Diverged;
    a=table(string(models(f)),nnz(mask),nnz(mask & summary.Success), ...
        nnz(mask & summary.Diverged),nnz(valid), ...
        'VariableNames',{'Model','Requested','Completed','Diverged','Included'});
    metrics=["PositionRMSE_m","VelocityRMSE_mps","MeanNEES","MeanNIS", ...
        "FalseRejections","MissedOutliers","DetectionPrecision","DetectionRecall"];
    for metric=metrics
        a.(metric)=mean(summary.(metric)(valid),'omitnan');
    end
    aggregate=[aggregate;a]; %#ok<AGROW>
end
if options.SaveSummary
    folder=options.ResultsFolder;
    if folder=="", folder=fullfile(root,'matlabSystemObjects',folders(1),'results','monteCarlo'); end
    if ~isfolder(folder), mkdir(folder); end
    stamp=string(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
    writetable(summary,fullfile(folder,'lpf_runs_'+stamp+'.csv'));
    writetable(aggregate,fullfile(folder,'lpf_aggregate_'+stamp+'.csv'));
end
end

function [row,signature]=reduce(output,row,isLPF,delay,divergence)
y=output.yout; expected=20+5*isLPF;
assert(numElements(y)==expected,'Unexpected root output layout.');
shift=5*isLPF;
x=signal(1); v=signal(2); flag=signal(3); init=signal(4);
P=signal(5); nu=signal(6); S=signal(7); K=signal(8);
truth=signal(10+shift); tv=signal(17+shift);
assert(isequal(x.time,v.time,flag.time,init.time,P.time,nu.time,S.time,K.time));
assert(isequal(truth.time,tv.time));
initialized=init.values(:,1)>0.5;
state=[x.values,v.values];
reference=filterTruthAtTimes(truth.time,[truth.values,tv.values],x.time(initialized));
error=state(initialized,:)-reference;
norms=[vecnorm(error(:,1:3),2,2),vecnorm(error(:,4:6),2,2)];
attempt=flag.values(:,1)>0.5 & initialized;
first=find(initialized,1); attempt(first)=false;
accepted=attempt & any(abs(K.values)>0,2);
nees=filterQuadraticStatistic(error,reshape(P.values(initialized,:),[],6,6));
nis=filterQuadraticStatistic(nu.values(attempt,:),reshape(S.values(attempt,:),[],3,3));
row.PositionRMSE_m=sqrt(mean(norms(:,1).^2));
row.VelocityRMSE_mps=sqrt(mean(norms(:,2).^2));
row.MeanNEES=mean(nees,'omitnan'); row.MeanNIS=mean(nis,'omitnan');
row.InvalidNEES=nnz(~isfinite(nees)); row.InvalidNIS=nnz(~isfinite(nis));
row.Attempts=nnz(attempt); row.Accepted=nnz(accepted);
row.Diverged=any(~isfinite(error),'all') || any(norms(:,1)>divergence) || any(~isfinite(nees));
indices=find(flag.values(:,1)>0.5 & initialized);
indices=indices(min(numel(indices),max(1,delay))+1:end);
outliers=false(numel(indices),1); flags=cell(1,3); measured=cell(1,3); ideal=cell(1,3);
for c=1:3
    flags{c}=signal(10+c+shift);
    [known,r]=ismember(x.time(indices),flags{c}.time);
    assert(all(known),'Missing exact outlier timestamps.');
    outliers=outliers | flags{c}.values(r,1)>0.5;
    measured{c}=signal(13+c+shift); ideal{c}=signal(17+c+shift);
end
rejected=~accepted(indices); tp=nnz(outliers & rejected);
row.EvaluatedUpdates=numel(indices); row.FalseRejections=nnz(~outliers & rejected);
row.MissedOutliers=nnz(outliers & ~rejected);
row.DetectionPrecision=tp/max(1,nnz(rejected));
row.DetectionRecall=tp/max(1,nnz(outliers));
if ~any(rejected), row.DetectionPrecision=NaN; end
if ~any(outliers), row.DetectionRecall=NaN; end
row.Success=true;
signature=struct('truth',truth,'velocity',tv,'measurements',{measured}, ...
    'ideal',{ideal},'flags',{flags},'update',flag,'initialTime',x.time(first), ...
    'initialState',state(first,:),'initialP',P.values(first,:));
    function s=signal(port)
        element=y.getElement(port);
        if isa(element,'Simulink.SimulationData.Signal'), element=element.Values; end
        assert(isa(element,'timeseries'),'Expected timeseries output.');
        time=double(element.Time(:)); values=element.Data;
        if isscalar(time)
            values=reshape(values,1,[]);
        elseif element.IsTimeFirst
            values=reshape(values,numel(time),[]);
        else
            values=reshape(permute(values,[ndims(values),1:ndims(values)-1]),numel(time),[]);
        end
        s=struct('time',time,'values',double(values));
    end
end
function row=emptyRow
row=struct('Run',NaN,'Seed',NaN,'Filter',"",'Success',false, ...
    'InitializationSeed',NaN,'StopTime',"",'PseudoTimeSteps',NaN, ...
    'MatchedInputs',false,'Diverged',false,'PositionRMSE_m',NaN, ...
    'VelocityRMSE_mps',NaN,'MeanNEES',NaN,'MeanNIS',NaN, ...
    'InvalidNEES',NaN,'InvalidNIS',NaN,'Attempts',NaN,'Accepted',NaN, ...
    'EvaluatedUpdates',NaN,'FalseRejections',NaN,'MissedOutliers',NaN, ...
    'DetectionPrecision',NaN,'DetectionRecall',NaN,'ErrorMessage',"");
end


