function analysis=analyzeEKFFilterResults(folder,prefix,saveFigures,figureVisible)
% EKF-specific adaptation of analyzeKalmanFilterResults.
% State errors remain Cartesian; measurement diagnostics use range and angles.
if nargin<3, saveFigures=true; end
if nargin<4, figureVisible='off'; end
folder=string(folder); prefix=string(prefix);
truth=readResult('truth'); filtered=readResult('filtered');
measurements=readResult('measurements'); ideal=readResult('ideal_measurements');
innovation=readResult('innovation'); residual=readResult('post_fit_residual');
flags=readResult('meas_update_bool');
P=readMatrix('state_covariance',6,6); S=readMatrix('innovation_covariance',3,3);
K=readMatrix('gain',6,3);
assert(isequal(filtered.Time_s,innovation.Time_s,flags.Time_s),'Diagnostic timestamps differ.');
[truthPosition,truthVelocity]=interpolateTruthState(truth.Time_s,truth{:,2:4},truth{:,5:7},filtered.Time_s);
error=filtered{:,2:7}-[truthPosition,truthVelocity];
mask=logical(flags{:,2}); first=find(mask,1); if ~isempty(first),mask(first)=false;end
accepted=mask & reshape(any(any(abs(K)>1e-12,2),3),[],1);
sigma=zeros(height(filtered),6); measurementSigma=zeros(height(filtered),3);
for j=1:6,sigma(:,j)=sqrt(max(P(:,j,j),0));end
for j=1:3,measurementSigma(:,j)=sqrt(max(S(:,j,j),0));end
nees=quadraticStatistic(error,P);
nis=quadraticStatistic(innovation{mask,2:4},S(mask,:,:));
plots=fullfile(folder,'plots');if saveFigures && ~isfolder(plots),mkdir(plots);end
stateLabels={'X (m)','Y (m)','Z (m)','VX (m/s)','VY (m/s)','VZ (m/s)'};
measLabels={'Range (m)','Azimuth (rad)','Elevation (rad)'};
fig=newFigure('State estimates',figureVisible,[100 100 1300 900]);tiledlayout(3,2,'TileSpacing','compact','Padding','compact');
for j=[1 4 2 5 3 6],nexttile;plot(filtered.Time_s/3600,[truthPosition,truthVelocity]*unitColumn(j),'k-','LineWidth',1.3);hold on;plot(filtered.Time_s/3600,filtered{:,j+1},'Color',[0 0.4470 0.7410],'LineWidth',1);ylabel(stateLabels{j});xlabel('Elapsed time (hours)');legend('Truth','EKF estimate','Location','best');grid on;end
finishFigure(fig,plots,'state_estimates',saveFigures,figureVisible);
plotComponents('estimation_error_3sigma',filtered.Time_s,error,3*sigma,stateLabels);
plotComponents('normalized_estimation_error',filtered.Time_s,error./max(sigma,realmin),3*ones(size(sigma)),stateLabels);
plotComponents('innovation_3sigma',innovation.Time_s(mask),innovation{mask,2:4},3*measurementSigma(mask,:),measLabels);
plotComponents('normalized_innovation',innovation.Time_s(mask),innovation{mask,2:4}./max(measurementSigma(mask,:),realmin),3*ones(sum(mask),3),measLabels);
plotComponents('post_fit_residual',residual.Time_s(accepted),residual{accepted,2:4},[],measLabels);
[measurementTimes,measuredRows,idealRows]=intersect( ...
    measurements.Time_s,ideal.Time_s,'stable');
assert(~isempty(measurementTimes),'No shared ideal/noisy measurement timestamps.');
measurementError=measurements{measuredRows,2:4}-ideal{idealRows,2:4};
measurementError(:,2:3)=atan2(sin(measurementError(:,2:3)),cos(measurementError(:,2:3)));
if numel(measurementTimes)>1
    plotComponents('measurement_errors',measurementTimes,measurementError,[],measLabels);
else
    warning('EKF:IncompleteMeasurementLog','Only one shared measurement sample is available; check measurement export timestamps.');
    fig=newFigure('Incomplete measurement log',figureVisible,[100 100 1100 400]);
    axis off;text(0.05,0.6,'Measurement-error plot unavailable: only one shared sample was exported.','FontSize',12,'Interpreter','none');
    text(0.05,0.4,'Re-export the original simulation output after checking per-port timestamps.','FontSize',11,'Interpreter','none');
    finishFigure(fig,plots,'measurement_errors',saveFigures,figureVisible);
end
fig=newFigure('Consistency',figureVisible,[100 100 1100 700]);tiledlayout(2,1);
nexttile;semilogy(filtered.Time_s/3600,max(nees,realmin),'Color',[0 0.4470 0.7410]);yline(6,'k--','Nominal mean');ylabel('NEES');xlabel('Elapsed time (hours)');grid on;
nexttile;localAccepted=accepted(mask);semilogy(innovation.Time_s(mask & accepted)/3600,max(nis(localAccepted),realmin),'.','Color',[0.8500 0.3250 0.0980]);hold on;semilogy(innovation.Time_s(mask & ~accepted)/3600,max(nis(~localAccepted),realmin),'x','Color',[0.6350 0.0780 0.1840]);yline(3,'k--','Nominal mean');yline(16.266,'--','Configured gate');legend('Accepted','Rejected','Location','best');ylabel('NIS');xlabel('Elapsed time (hours)');grid on;
finishFigure(fig,plots,'normalized_consistency',saveFigures,figureVisible);
fig=newFigure('Gain',figureVisible,[100 100 1400 1100]);tiledlayout(6,3,'TileSpacing','compact','Padding','compact');
for j=1:6,for c=1:3,nexttile;plot(filtered.Time_s(mask)/3600,K(mask,j,c),'.','Color',[0 0.4470 0.7410]);title(sprintf('K(%d,%d): %s',j,c,measLabels{c}));ylabel(stateLabels{j});xlabel('Hours');grid on;end;end
finishFigure(fig,plots,'gain_convergence',saveFigures,figureVisible);
metrics=table(["Position";"Velocity"],[sqrt(mean(sum(error(:,1:3).^2,2)));sqrt(mean(sum(error(:,4:6).^2,2)))],'VariableNames',{'State','VectorRMSE'});
if saveFigures,writetable(metrics,fullfile(plots,'ekf_filter_summary.csv'));end
analysis=struct('metrics',metrics,'NEES',nees,'NIS',nis,'accepted',accepted,'plotFolder',plots);
    function t=readResult(label)
        t=readtable(fullfile(folder,prefix+"_"+label+".csv"));
    end
    function a=readMatrix(label,n,m)
        t=readResult(label);assert(isequal(t.Time_s,filtered.Time_s),'Matrix timestamps differ.');
        assert(width(t)==1+n*m,'Unexpected matrix width.');a=reshape(t{:,2:end},height(t),n,m);
    end
    function plotComponents(name,time,values,bounds,labels)
        f=newFigure(name,figureVisible,[100 100 1300 900]);
        n=size(values,2);
        if n==6
            order=[1 4 2 5 3 6]; layout=tiledlayout(3,2,'TileSpacing','compact','Padding','compact');
        else
            order=1:n; layout=tiledlayout(n,1,'TileSpacing','compact','Padding','compact');
        end
        title(layout,strrep(name,'_',' '));
        isInnovation=contains(name,'innovation');
        for k=order
            ax=nexttile; hold(ax,'on');
            if isInnovation
                good=accepted(mask);
                plot(time(good)/3600,values(good,k),'.','Color',[0.8500 0.3250 0.0980],'MarkerSize',7,'DisplayName','Accepted');
                plot(time(~good)/3600,values(~good,k),'x','Color',[0.6350 0.0780 0.1840],'MarkerSize',7,'DisplayName','Rejected');
            else
                plot(time/3600,values(:,k),'-','Color',[0.8500 0.3250 0.0980],'LineWidth',0.9,'DisplayName','Error');
            end
            if ~isempty(bounds)
                plot(time/3600,bounds(:,k),'k-','LineWidth',1,'DisplayName','+3 sigma');
                plot(time/3600,-bounds(:,k),'k-','LineWidth',1,'DisplayName','-3 sigma');
            end
            yline(0,'k:','HandleVisibility','off');
            if contains(name,'normalized')
                ylabel(strcat(extractBefore(string(labels{k}),' ('),' (standard deviations)'));
            else
                ylabel(labels{k});
            end
            xlabel('Elapsed time (hours)');grid on;legend('Location','best');
        end
        finishFigure(f,plots,name,saveFigures,figureVisible);
    end
end
function e=unitColumn(j)
e=zeros(6,1);e(j)=1;
end
function statistic = quadraticStatistic(errors, covariance)
    statistic = zeros(size(errors,1),1);
    for sampleIndex = 1:size(errors,1)
        currentError = errors(sampleIndex,:)';
        currentCovariance = squeeze(covariance(sampleIndex,:,:));
        statistic(sampleIndex) = currentError' * ...
            (currentCovariance \ currentError);
    end
end


function [position, velocity] = interpolateTruthState( ...
        sourceTime, sourcePosition, sourceVelocity, targetTime)
    sourceTime = sourceTime(:);
    targetTime = targetTime(:);
    interval = interp1(sourceTime, (1:numel(sourceTime))', ...
        targetTime, 'previous');
    interval = min(interval, numel(sourceTime)-1);
    step = sourceTime(interval+1) - sourceTime(interval);
    u = (targetTime - sourceTime(interval)) ./ step;
    p0 = sourcePosition(interval,:);
    p1 = sourcePosition(interval+1,:);
    v0 = sourceVelocity(interval,:);
    v1 = sourceVelocity(interval+1,:);
    position = (2*u.^3 - 3*u.^2 + 1).*p0 + ...
        (u.^3 - 2*u.^2 + u).*(step.*v0) + ...
        (-2*u.^3 + 3*u.^2).*p1 + ...
        (u.^3 - u.^2).*(step.*v1);
    velocity = ((6*u.^2 - 6*u).*p0 + ...
        (3*u.^2 - 4*u + 1).*(step.*v0) + ...
        (-6*u.^2 + 6*u).*p1 + ...
        (3*u.^2 - 2*u).*(step.*v1)) ./ step;
end


function fig = newFigure(name, visibility, position)
    fig = figure('Name', name, 'Color', 'white', ...
        'Visible', visibility, 'Position', position);
    set(fig,'DefaultAxesFontSize',11,'DefaultAxesLineWidth',0.8,'DefaultLineLineWidth',1);
end


function file = finishFigure(fig, folder, name, saveFigure, visibility)
    if saveFigure
        file = fullfile(folder, name + ".png");
        exportgraphics(fig, file, 'Resolution', 160);
    else
        file = "";
    end
    if strcmp(visibility, 'off')
        close(fig);
    end
end





