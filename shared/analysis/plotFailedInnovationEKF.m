function fig = plotFailedInnovationEKF(seed, windowHours)
%PLOTFAILEDINNOVATIONEKF Reproduce and illustrate a failed gated EKF trial.
% From the repository root:
%   setupFilteringPaths
%   plotFailedInnovationEKF
%   plotFailedInnovationEKF(20000, 24)
% Runs a full 24-hour simulation only if its dedicated CSVs do not exist.
% Existing ordinary simulation results are not overwritten. Reuses saved
% data on later calls. A current-code rerun may differ from historical data.
arguments
    seed (1,1) double {mustBeInteger,mustBeNonnegative} = 20000
    windowHours (1,1) double {mustBePositive,mustBeFinite} = 8
end

root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(root);
setupFilteringPaths();
outFolder = fullfile(root, 'comparisons', 'presentation');
runFolder = fullfile(outFolder, sprintf('failed_innovation_ekf_seed%d', seed));
csvFolder = fullfile(runFolder, 'csv');
prefix = 'cartesianOrbitalEKF_PriorMeasEditSystem';
suffixes = ["truth", "filtered", "state_covariance", "innovation", ...
    "innovation_covariance", "gain", "meas_update_bool", ...
    "has_initial_measurement", "outlier_flags"];
files = fullfile(csvFolder, string(prefix) + "_" + suffixes + ".csv");
if ~all(isfile(files))
    assert(~isfolder(runFolder), ...
        'A partial run folder exists: %s. Rename it before retrying.', runFolder);
    fprintf('Reproducing seed %d for 24 hours; this may take several minutes.\n', seed);
    allFiltersRun("EKF_PriorMeasEdit", Seed=seed, StopTime="86400", ...
        ResultsFolder=string(runFolder), MakePlots=false);
end
T = struct;
for k = 1:numel(suffixes)
    T.(suffixes(k)) = readtable(files(k), 'VariableNamingRule', 'preserve');
end
estimate = T.filtered;
t = estimate.Time_s;
assert(all(diff(t)>0) && all(isfinite(t)), 'Invalid estimate timestamps.');
assert(t(1)==0 && t(end)==86400, 'Expected a complete 24-hour trial.');
for name = suffixes(3:8)
    assert(isequal(t,T.(name).Time_s), 'Diagnostic time mismatch: %s', name);
end
truth = filterTruthAtTimes(T.truth.Time_s, ...
    T.truth{:, {'X_m','Y_m','Z_m','VX_mps','VY_mps','VZ_mps'}}, t);
err = estimate{:, {'X_m','Y_m','Z_m','VX_mps','VY_mps','VZ_mps'}} - truth;
assert(all(isfinite(err),'all'), 'Nonfinite state errors.');
positionError = vecnorm(err(:,1:3),2,2)/1000;
positionRMSE_km = sqrt(mean(sum(err(:,1:3).^2,2)))/1000;
assert(positionRMSE_km >= 10000, ...
    'Rerun did not meet the divergence criterion (RMSE %.2f km).', positionRMSE_km);
P = T.state_covariance;
tracePosition = P.P_1_1 + P.P_2_2 + P.P_3_3;
assert(all(isfinite(tracePosition) & tracePosition>=0), 'Invalid position covariance.');
covScale = 3*sqrt(tracePosition)/1000;

ready = T.has_initial_measurement{:,2}>0.5;
attempt = ready & T.meas_update_bool{:,2}>0.5;
initial = find(ready,1);
assert(~isempty(initial), 'Filter never initialized.');
attempt(initial) = false;
idx = find(attempt);
gain = T.gain{idx,2:end};
assert(all(isfinite(gain),'all'), 'Nonfinite measurement gain.');
accepted = any(gain~=0,2);
[found, flagIdx] = ismember(t(idx), T.outlier_flags.Time_s);
assert(all(found), 'Outlier flags missing at observation times.');
outlier = any(T.outlier_flags{flagIdx,2:end}>0.5,2);
innovation = T.innovation{:,2:end};
covariance = T.innovation_covariance{:,2:end};
nis = nan(numel(idx),1);
for j = 1:numel(idx)
    S = reshape(covariance(idx(j),:),3,3);
    S = (S+S')/2;
    [L,flag] = chol(S,'lower');
    if flag==0 && all(isfinite(S),'all')
        v = innovation(idx(j),:)';
        v(2:3) = atan2(sin(v(2:3)),cos(v(2:3)));
        y = L\v;
        nis(j) = y'*y;
    end
end

fig = figure('Color','k','Position',[100 100 1300 850], ...
    'InvertHardcopy','off','Name','Failed innovation-gated EKF');
layout = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
axesList = gobjects(3,1);
hours = t/3600;
displayMask = hours<=windowHours;
obsHours = t(idx)/3600;
visible = obsHours<=windowHours;
gold = [1 .78 .25]; blue = [.4 .75 1]; red = [1 .35 .35];
axesList(1) = nexttile(layout);
semilogy(hours(displayMask),max(positionError(displayMask),eps), ...
    'Color',gold,'LineWidth',1.5); hold on;
semilogy(hours(displayMask),max(covScale(displayMask),eps),'--', ...
    'Color',blue,'LineWidth',1.3);
ylabel('Position (km)');
legend({'Error norm','3 sqrt(trace(P_{pos}))'}, ...
    'Location','northwest','Interpreter','none');
title(sprintf('Innovation-gated EKF | seed %d | 24-h position RMSE: %.0f km', ...
    seed,positionRMSE_km),'Color','w','FontWeight','normal');

axesList(2) = nexttile(layout);
semilogy(obsHours(visible),max(nis(visible),eps),'.', ...
    'Color',gold,'MarkerSize',7); hold on;
yline(16.266,'--','Color',red,'LineWidth',1.2);
ylabel('Innovation d^2');
legend({'Innovation statistic','Gate threshold: 16.266'},'Location','northwest');

axesList(3) = nexttile(layout); hold on;
nominalAccepted = visible & ~outlier & accepted;
nominalRejected = visible & ~outlier & ~accepted;
bad = visible & outlier;
scatter(obsHours(nominalAccepted),double(accepted(nominalAccepted)), ...
    12,blue,'filled');
scatter(obsHours(nominalRejected),double(accepted(nominalRejected)), ...
    12,gold,'filled');
scatter(obsHours(bad),double(accepted(bad)),28,red,'x');
ylim([-.25 1.25]); yticks([0 1]); yticklabels({'Rejected','Accepted'});
ylabel('Gate decision'); xlabel('Elapsed time (hours)');
legend({'Accepted nominal','Rejected nominal','Injected outlier'}, ...
    'Location','southoutside','Orientation','horizontal');

for ax = axesList'
    set(ax,'Color','k','XColor','w','YColor','w','FontSize',12, ...
        'GridColor',[.6 .6 .6],'GridAlpha',.2);
    grid(ax,'on'); xlim(ax,[0 min(windowHours,24)]);
    xline(ax,600/3600,':','Color',[.7 .7 .7],'HandleVisibility','off');
    xline(ax,11400/3600,':','Color',[.7 .7 .7],'HandleVisibility','off');
    lgd = legend(ax); set(lgd,'TextColor','w','Color','k','EdgeColor',[.3 .3 .3]);
end
linkaxes(axesList,'x');
subtitle(axesList(1),'Dotted lines bound the 3-hour measurement gap', ...
    'Color',[.8 .8 .8]);
drawnow;
base = fullfile(outFolder,sprintf('failed_innovation_ekf_seed%d',seed));
exportgraphics(fig,string(base)+".png",'Resolution',400,'BackgroundColor','black');
exportgraphics(fig,string(base)+".pdf",'ContentType','image', ...
    'Resolution',400,'BackgroundColor','black');
postGap = t(idx)>=11400;
fprintf('24-hour position RMSE: %.2f km\n',positionRMSE_km);
fprintf('Post-gap nominal rejected: %d/%d; outliers accepted: %d/%d\n', ...
    nnz(postGap & ~outlier & ~accepted),nnz(postGap & ~outlier), ...
    nnz(postGap & outlier & accepted),nnz(postGap & outlier));
fprintf('Saved %s.pdf and .png\n',base);
end
