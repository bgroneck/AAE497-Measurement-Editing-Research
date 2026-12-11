function analysis = plotLinearizedParameterFlowDiagnostics(analysis,error,saveFigures,visible)
% Additional LPF diagnostics. Never pool gains with different physical units.
d=analysis.data; t=d.filtered.time; p=d.pseudo;
labels=["X (m)","Y (m)","Z (m)","VX (m/s)","VY (m/s)","VZ (m/s)"];
measurementLabels=["Range (m)","Azimuth (rad)","Elevation (rad)"];
normLabels=["Position error (m)","Velocity error (m/s)"];
norms=[vecnorm(error(:,1:3),2,2),vecnorm(error(:,4:6),2,2)];
f=newFigure('Error magnitudes'); tiledlayout(2,1);
for c=1:2
    nexttile; plot(t/3600,norms(:,c)); grid on;
    ylabel(normLabels(c));
    xlabel('Time (hours)');
end
finish(f,'error_magnitudes');
% Flags are matched exactly, never interpolated or extrapolated.
[known,rows]=ismember(t,d.outlier_flags.time);
outlier=false(size(t)); outlier(known)=any(d.outlier_flags.values(rows(known),:)>0.5,2);
f=newFigure('Outlier impact'); tiledlayout(3,1);
for c=1:2
    nexttile; plot(t/3600,norms(:,c)); hold on;
    scatter(t(d.attempted & known & outlier)/3600,norms(d.attempted & known & outlier,c),18,'r','filled');
    ylabel(normLabels(c));
    grid on;
end
nexttile; plot(t(d.accepted)/3600,ones(nnz(d.accepted),1),'g.'); hold on;
plot(t(d.rejected)/3600,zeros(nnz(d.rejected),1),'rx');
legend('Accepted','Rejected'); ylabel('Decision'); xlabel('Time (hours)');
finish(f,'outlier_impact');
summary=table(sqrt(mean(norms(d.initialized,1).^2)), ...
    sqrt(mean(norms(d.initialized,2).^2)),mean(analysis.NEES,'omitnan'), ...
    mean(analysis.NIS,'omitnan'),mean(analysis.NIS(d.accepted(d.attempted)),'omitnan'), ...
    mean(analysis.NIS(d.rejected(d.attempted)),'omitnan'), ...
    nnz(d.attempted),nnz(d.accepted),nnz(d.rejected), ...
    nnz(d.initialized & ~isfinite(analysis.NEES)), ...
    'VariableNames',{'PositionRMSE_m','VelocityRMSE_mps','MeanRawNEES', ...
    'MeanRawNIS','MeanAcceptedNIS','MeanRejectedNIS','Attempts','Accepted','Rejected','InvalidNEES'});
analysis.summary=summary;
if saveFigures
    writetable(summary,fullfile(analysis.plotFolder,d.prefix+"_linearized_parameter_flow_summary.csv"));
end
if isempty(p.keys), return; end
times=p.updateTimes; n=numel(times);
correction=p.state.values;
sigma=nan(size(correction));
for c=1:6, sigma(:,c)=sqrt(max(p.P.values(:,c,c),0)); end
for i=1:n
    r=find(p.keys(:,1)==times(i));
    correction(r,:)=correction(r,:)-correction(r(1),:);
end
% Representative first, middle, last, first normal and first outlier updates.
[flagKnown,flagRows]=ismember(times,d.outlier_flags.time);
isOutlier=false(n,1);
isOutlier(flagKnown)=any(d.outlier_flags.values(flagRows(flagKnown),:)>0.5,2);
selection=unique([1;ceil(n/2);n;find(flagKnown & ~isOutlier,1);find(flagKnown & isOutlier,1)]);
f=newFigure('Pseudotime corrections'); tiledlayout(3,2);
for c=1:6
    nexttile; hold on;
    for i=selection'
        r=p.keys(:,1)==times(i);
        plot(p.keys(r,3),correction(r,c),'DisplayName',sprintf('t=%g s, outlier=%d',times(i),isOutlier(i)));
    end
    ylabel("Correction "+labels(c)); xlabel('Pseudotime'); grid on; legend('Location','best');
end
finish(f,'pseudo_state_corrections');
f=newFigure('Pseudotime state covariance'); tiledlayout(3,2);
for c=1:6
    nexttile; hold on;
    for i=selection'
        r=p.keys(:,1)==times(i); plot(p.keys(r,3),sigma(r,c));
    end
    ylabel("Sigma "+labels(c)); xlabel('Pseudotime'); grid on;
end
finish(f,'pseudo_covariance');
f=newFigure('Pseudotime innovation covariance'); tiledlayout(3,1);
for c=1:3
    nexttile; hold on;
    for i=selection'
        r=p.keys(:,1)==times(i) & p.diagnosticValid;
        plot(p.keys(r,3),sqrt(max(p.S.values(r,c,c),0)));
    end
    ylabel("Sigma "+measurementLabels(c)); xlabel('Pseudotime'); grid on;
end
finish(f,'pseudo_innovation_covariance');
f=newFigure('Pseudotime gains'); tiledlayout(6,3);
for a=1:6
    for b=1:3
        nexttile; hold on;
        for i=selection'
            r=p.keys(:,1)==times(i) & p.diagnosticValid;
            plot(p.keys(r,3),p.K.values(r,a,b));
        end
        title(labels(a)+" / "+measurementLabels(b)); xlabel('Pseudotime'); grid on;
    end
end
finish(f,'pseudo_gain');
f=newFigure('Pseudotime gain heat maps'); tiledlayout(6,3);
valid=p.diagnosticValid;
for a=1:6
    for b=1:3
        nexttile; scatter(p.keys(valid,1)/3600,p.keys(valid,3),12,p.K.values(valid,a,b),'filled');
        colorbar; title(labels(a)+" / "+measurementLabels(b));
        xlabel('Time (hours)'); ylabel('Pseudotime');
    end
end
finish(f,'pseudo_gain_heatmap');
% Scatter heat maps retain irregular update times and varying step counts.
for quantity=["correction","sigma"]
    if quantity=="correction", values=correction; else, values=sigma; end
    f=newFigure('Pseudotime heat maps'); tiledlayout(3,2);
    for c=1:6
        nexttile; scatter(p.keys(:,1)/3600,p.keys(:,3),12,values(:,c),'filled');
        colorbar; title(quantity+" "+labels(c)); xlabel('Time (hours)'); ylabel('Pseudotime');
    end
    finish(f,'pseudo_heatmap_'+quantity);
end
% Separate normal/outlier responses per state channel; no mixing units.
f=newFigure('Normal and outlier pseudotime responses'); tiledlayout(3,2);
for c=1:6
    nexttile; hold on;
    for group=0:1
        chosen=find(flagKnown & isOutlier==logical(group));
        gridTime=linspace(0,1,101)'; curves=nan(101,numel(chosen));
        for j=1:numel(chosen)
            r=p.keys(:,1)==times(chosen(j));
            curves(:,j)=interp1(p.keys(r,3),abs(correction(r,c)),gridTime);
        end
        plot(gridTime,mean(curves,2,'omitnan'),'DisplayName',sprintf('Outlier=%d, n=%d',group,numel(chosen)));
    end
    ylabel("Mean |correction| "+labels(c)); xlabel('Pseudotime'); legend; grid on;
end
finish(f,'pseudo_outlier_response');
analysis.outlierKnown=known; analysis.outlier=outlier;

    function f=newFigure(name)
        f=figure('Name',name,'Visible',visible,'Color','w','Position',[50 50 1400 1000]);
    end
    function finish(f,name)
        if saveFigures
            exportgraphics(f,fullfile(analysis.plotFolder,d.prefix+"_"+name+".png"),'Resolution',150);
        end
        if strcmpi(visible,'off'), close(f); end
    end
end


