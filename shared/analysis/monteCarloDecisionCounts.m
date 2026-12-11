function counts = monteCarloDecisionCounts(csvFolder)
%MONTECARLODECISIONCOUNTS Count outcomes for post-initialization attempts.
% The zero-gain convention is shared by the saved KF/EKF/PF/LPF outputs.
updateFiles=dir(fullfile(csvFolder,'*_meas_update_bool.csv'));
assert(isscalar(updateFiles),'MonteCarloComparison:UpdateFiles', ...
    'Expected one measurement-update CSV in %s',csvFolder);
prefix=erase(string(updateFiles.name),'_meas_update_bool.csv');
update=readmatrix(fullfile(csvFolder,prefix+'_meas_update_bool.csv'));
initialized=readmatrix(fullfile(csvFolder,prefix+'_has_initial_measurement.csv'));
gain=readmatrix(fullfile(csvFolder,prefix+'_gain.csv'));
flags=readmatrix(fullfile(csvFolder,prefix+'_outlier_flags.csv'));
assert(size(update,2)==2 && size(initialized,2)==2 && ...
    size(gain,2)>2 && size(flags,2)>1, ...
    'MonteCarloComparison:Schema','Unexpected decision CSV columns in %s',csvFolder);
time=update(:,1);
assert(isequal(time,initialized(:,1),gain(:,1)) && ...
    all(isfinite(time)) && all(diff(time)>0) && ...
    all(isfinite(flags),'all') && all(diff(flags(:,1))>0), ...
    'MonteCarloComparison:Time','Invalid or mismatched timestamps in %s',csvFolder);
ready=initialized(:,2)>0.5;
initial=find(ready,1);
assert(~isempty(initial),'MonteCarloComparison:Initialization', ...
    'No initialized sample in %s',csvFolder);
attempt=ready & update(:,2)>0.5;
attempt(initial)=false;
times=time(attempt);
[found,indices]=ismember(times,flags(:,1));
assert(all(found),'MonteCarloComparison:FlagTime', ...
    'Outlier flags missing for attempted measurements in %s',csvFolder);
attemptGain=gain(attempt,2:end);
assert(all(isfinite(attemptGain),'all'),'MonteCarloComparison:Gain', ...
    'Nonfinite gain at a measurement attempt in %s',csvFolder);
accepted=any(attemptGain~=0,2);
outlier=any(flags(indices,2:end)>0.5,2);
counts=[nnz(accepted & ~outlier),nnz(accepted & outlier), ...
    nnz(~accepted & outlier),nnz(~accepted & ~outlier)];
end
