function figures = plotDPFBackupSlides(outputFolder)
%PLOTDPFBACKUPSLIDES Export three backup figures from existing single-run CSVs.
% No simulations are run and the saved source CSVs are not changed.
%   setupFilteringPaths; plotDPFBackupSlides
%   plotDPFBackupSlides("C:\myPresentation\figures")
arguments
    outputFolder (1,1) string = ""
end
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(root); setupFilteringPaths();
if outputFolder == ""
    outputFolder = fullfile(root,'comparisons','presentation');
end
if ~isfolder(outputFolder), mkdir(outputFolder); end
base = loadLinearizedParameterFlowSimulationCSVs( ...
    fullfile(root,'filters','LPF','results','csv'), ...
    "cartesianOrbitalLPFSystem",true);
colors = [0.35 0.78 1; 1 0.75 0.22; 1 0.38 0.38; 0.75 0.55 1];

%% 1. Nominal/corrupt observations: mean cumulative correction norms.
p = base.pseudo;
times = p.updateTimes;
[known,flagRows] = ismember(times,base.outlier_flags.time);
assert(all(known),'Outlier flags missing for pseudotime updates.');
bad = any(base.outlier_flags.values(flagRows,:)>0.5,2);
gridTime = linspace(0,1,101)';
curves = nan(101,numel(times),2);
for j = 1:numel(times)
    rows = p.keys(:,1)==times(j);
    dx = p.state.values(rows,:) - p.state.values(find(rows,1),:);
    curves(:,j,1) = interp1(p.keys(rows,3),vecnorm(dx(:,1:3),2,2)/1000,gridTime);
    curves(:,j,2) = interp1(p.keys(rows,3),vecnorm(dx(:,4:6),2,2),gridTime);
end
assert(any(bad) && any(~bad),'Both observation classes are required.');
figures = gobjects(3,1);
figures(1) = makeFigure('Response to nominal and corrupt observations');
layout = tiledlayout(figures(1),2,1,'TileSpacing','compact','Padding','compact');
labels = {'Mean position correction norm (km)','Mean velocity correction norm (m/s)'};
for c = 1:2
    ax = nexttile(layout); hold(ax,'on');
    for group = 0:1
        mask = bad==logical(group);
        names = {'Nominal','Corrupt'};
        plot(ax,gridTime,mean(curves(:,mask,c),2,'omitnan'), ...
            'Color',colors(1+2*group,:),'LineWidth',2, ...
            'DisplayName',sprintf('%s observations (n=%d)',names{group+1},nnz(mask)));
    end
    ylabel(ax,labels{c}); xlabel(ax,'Pseudotime'); xlim(ax,[0 1]);
    style(ax); legend(ax,'Location','northwest'); styleLegend(ax);
end
saveFigure(figures(1),'dpf_nominal_corrupt_response');

%% 2. Preliminary underweighting: compare matching saved single runs.
ids = ["LPF","LPF_Underweight","LPF_PostEditAndUnderweight"];
prefixes = ["cartesianOrbitalLPFSystem", ...
    "cartesianOrbitalLPF_UnderweightSystem", ...
    "cartesianOrbitalLPF_PostEditAndUnderweightSystem"];
names = {'Base DPF','Underweighted DPF','Residual-gated + underweighted DPF'};
data = cell(3,1); data{1}=base;
for j=2:3
    data{j}=loadLinearizedParameterFlowSimulationCSVs( ...
        fullfile(root,'filters',ids(j),'results','csv'),prefixes(j),false);
    for name = ["truth","measurements","outlier_flags"]
        assert(isequaln(base.(name).time,data{j}.(name).time) && ...
            isequaln(base.(name).values,data{j}.(name).values), ...
            'Saved comparison inputs differ: %s in %s.',name,ids(j));
    end
    assert(isequal(base.filtered.time,data{j}.filtered.time), ...
        'Saved filter timelines differ.');
    first1=find(base.initialized,1); first2=find(data{j}.initialized,1);
    assert(isequal(first1,first2) && ...
        isequaln(base.filtered.values(first1,:),data{j}.filtered.values(first2,:)) && ...
        isequaln(base.P.values(first1,:,:),data{j}.P.values(first2,:,:)), ...
        'Saved comparison initial conditions differ in %s.',ids(j));
end
figures(2)=makeFigure('Preliminary DPF underweighting results');
layout=tiledlayout(figures(2),2,1,'TileSpacing','compact','Padding','compact');
ax1=nexttile(layout); hold(ax1,'on');
ax2=nexttile(layout); hold(ax2,'on');
for j=1:3
    d=data{j}; t=d.filtered.time;
    truth=filterTruthAtTimes(d.truth.time,d.truth.values,t);
    err=d.filtered.values-truth;
    nees=filterQuadraticStatistic(err,d.P.values);
    nees(~d.initialized)=NaN;
    plot(ax1,t/3600,max(vecnorm(err(:,1:3),2,2)/1000,eps), ...
        'Color',colors(j,:),'LineWidth',1.1,'DisplayName',names{j});
    plot(ax2,t/3600,max(nees,eps),'Color',colors(j,:), ...
        'LineWidth',1.1,'DisplayName',names{j});
    fprintf('%s: invalid initialized NEES samples = %d\n',names{j}, ...
        nnz(d.initialized & ~isfinite(nees)));
end
for ax=[ax1 ax2]
    set(ax,'YScale','log'); style(ax); xlim(ax,[0 24]);
    xline(ax,600/3600,':','Color',[.65 .65 .65],'HandleVisibility','off');
    xline(ax,11400/3600,':','Color',[.65 .65 .65],'HandleVisibility','off');
end
ylabel(ax1,'Position error norm (km)');
ylabel(ax2,'NEES'); xlabel(ax2,'Elapsed time (hours)');
yline(ax2,6,'--','Nominal mean: 6','Color',[.9 .9 .9], ...
    'HandleVisibility','off','LabelHorizontalAlignment','left');
legend(ax1,'Location','northoutside','Orientation','horizontal','FontSize',10);
styleLegend(ax1); linkaxes([ax1 ax2],'x');
saveFigure(figures(2),'dpf_underweighting_preliminary');

%% 3. Component standard deviations during representative base DPF updates.
targets=[60;11400;times(find(bad,1));times(end)];
selection=zeros(size(targets));
for j=1:numel(targets), [~,selection(j)]=min(abs(times-targets(j))); end
selection=unique(selection,'stable');
figures(3)=makeFigure('Uncertainty reduction within a DPF update');
layout=tiledlayout(figures(3),2,1,'TileSpacing','compact','Padding','compact');
components=[1 4]; scales=[1000 1];
labels={'Position standard deviation: sigma_x (km)', ...
    'Velocity standard deviation: sigma_{v_x} (m/s)'};
for c=1:2
    ax=nexttile(layout); hold(ax,'on');
    for j=1:numel(selection)
        k=selection(j); rows=p.keys(:,1)==times(k);
        variance=p.P.values(rows,components(c),components(c));
        assert(all(isfinite(variance) & variance>=0),'Invalid pseudotime variance.');
        classes={'nominal','corrupt'};
        plot(ax,p.keys(rows,3),sqrt(variance)/scales(c),'-o', ...
            'Color',colors(j,:),'LineWidth',1.5,'MarkerSize',3, ...
            'DisplayName',sprintf('t = %.3f h (%s)',times(k)/3600,classes{1+bad(k)}));
    end
    style(ax); ylabel(ax,labels{c}); xlabel(ax,'Pseudotime'); xlim(ax,[0 1]);
    legend(ax,'Location','northeast','FontSize',10); styleLegend(ax);
end
saveFigure(figures(3),'dpf_uncertainty_within_update');
fprintf('Exported all three backup plots to %s\n',outputFolder);

    function f=makeFigure(name)
        f=figure('Name',name,'Color','k','InvertHardcopy','off', ...
            'Position',[80 80 1400 750]);
    end
    function style(ax)
        set(ax,'Color','k','XColor','w','YColor','w','FontSize',13, ...
            'GridColor',[.6 .6 .6],'GridAlpha',.2);
        grid(ax,'on'); box(ax,'on');
    end
    function styleLegend(ax)
        lg=legend(ax); set(lg,'TextColor','w','Color','k', ...
            'EdgeColor',[.35 .35 .35]);
    end
    function saveFigure(f,name)
        drawnow;
        exportgraphics(f,fullfile(outputFolder,string(name)+".png"), ...
            'Resolution',400,'BackgroundColor','black');
        exportgraphics(f,fullfile(outputFolder,string(name)+".pdf"), ...
            'ContentType','image','Resolution',400,'BackgroundColor','black');
    end
end
