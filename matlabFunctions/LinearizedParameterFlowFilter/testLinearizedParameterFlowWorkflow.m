function testLinearizedParameterFlowWorkflow(realFolder,realPrefix)
% Non-destructive loader/analyzer/comparison smoke and edge-case tests.
% Optional realFolder validates the saved LPF CSVs without rewriting them.
root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(root);
setupFilteringPaths();
folder=string(tempname); mkdir(folder);
cleanup=onCleanup(@()rmdir(folder,'s'));
prefix="fixture"; t=(0:2)';
stateColumns=["X_m","Y_m","Z_m","VX_mps","VY_mps","VZ_mps"];
measurementColumns=["Range_m","Azimuth_rad","Elevation_rad"];
truth=[7000000+t,ones(3,2),ones(3,1),zeros(3,2)];
write('truth',[t,truth],['Time_s',stateColumns]);
write('filtered',[t,truth+0.1],['Time_s',stateColumns]);
write('measurements',[t(1:2),[1,pi-0.01,0;1,-pi+0.01,0]],['Time_s',measurementColumns]);
write('ideal_measurements',[t(1:2),[1,-pi+0.01,0;1,pi-0.01,0]],['Time_s',measurementColumns]);
write('outlier_flags',[t(1:2),zeros(2,3)],['Time_s',"RangeOutlier","AzimuthOutlier","ElevationOutlier"]);
write('meas_update_bool',[t,[1;1;0]],['Time_s',"MeasUpdateBool"]);
write('has_initial_measurement',[t,ones(3,1)],['Time_s',"HasInitialMeasurement"]);
write('innovation',[t,zeros(3,3)],['Time_s',measurementColumns]);
write('post_fit_residual',[t,zeros(3,3)],['Time_s',measurementColumns]);
P=repmat(reshape(eye(6),1,36),3,1); S=repmat(reshape(eye(3),1,9),3,1);
K=zeros(3,18); K(2,:)=1:18;
write('state_covariance',[t,P],['Time_s',names('P',6,6)]);
write('innovation_covariance',[t,S],['Time_s',names('S',3,3)]);
write('gain',[t,K],['Time_s',names('K',6,3)]);
keys=[1,0,0;1,1,1]; keyNames=["Time_s","PseudoIndex","PseudoTime"];
write('pseudo_time',keys,keyNames);
write('pseudo_state',[keys,repmat(truth(2,:),2,1)], ...
    [keyNames,"State_X","State_Y","State_Z","State_VX","State_VY","State_VZ"]);
write('pseudo_state_covariance',[keys,P(1:2,:)],[keyNames,names('P',6,6)]);
write('pseudo_innovation_covariance',[keys,[zeros(1,9);S(2,:)]],[keyNames,names('S',3,3)]);
write('pseudo_gain',[keys,[zeros(1,18);K(2,:)]],[keyNames,names('K',6,3)]);
d=loadLinearizedParameterFlowSimulationCSVs(folder,prefix);
assert(isequal(size(d.K.values),[3 6 3]) && d.K.values(2,2,3)==14);
assert(isequal(d.attempted,[false;true;false]));
assert(d.initialized(1) && d.pseudo.updateTimes(1)==1);
assert(~d.pseudo.diagnosticValid(1) && d.pseudo.state.values(1,1)==truth(2,1));
wrapped=atan2(sin(d.measurements.values(:,2)-d.ideal_measurements.values(:,2)), ...
    cos(d.measurements.values(:,2)-d.ideal_measurements.values(:,2)));
assert(max(abs(abs(wrapped)-0.02))<1e-12);
assert(abs(filterQuadraticStatistic([1 2 3],reshape(eye(3),1,3,3))-14)<1e-12);
assert(isnan(filterQuadraticStatistic([1 2 3],zeros(1,3,3))));
a=analyzeLinearizedParameterFlowFilterResults(folder,prefix,true,'off');
assert(a.summary.Attempts==1 && a.summary.Accepted==1);
r=struct('Name',"A",'Folder',folder,'Prefix',prefix,'MeasurementSpace',"RangeAngle");
other=r; other.Name="B";
comparison=compareOrbitalFilterResults([r,other],fullfile(folder,'compare'),true);
assert(comparison.pairs.Matched && comparison.pairs.PositionDifferenceRMS_m==0);
% Reject mismatched pseudotime keys.
bad=readtable(fullfile(folder,prefix+'_pseudo_gain.csv')); bad.PseudoTime(2)=0.9;
writetable(bad,fullfile(folder,prefix+'_pseudo_gain.csv'));
failed=false;
try
    loadLinearizedParameterFlowSimulationCSVs(folder,prefix);
catch e
    failed=strcmp(e.identifier,'LPF:PseudoKeys');
end
assert(failed);
% Empty history files are valid; no accepted updates remain.
for label=["pseudo_time","pseudo_state","pseudo_state_covariance","pseudo_innovation_covariance","pseudo_gain"]
    file=fullfile(folder,prefix+'_'+label+'.csv'); tab=readtable(file); writetable(tab([],:),file);
end
write('gain',[t,zeros(3,18)],['Time_s',names('K',6,3)]);
d=loadLinearizedParameterFlowSimulationCSVs(folder,prefix);
assert(isempty(d.pseudo.keys) && nnz(d.rejected)==1);
analyzeLinearizedParameterFlowFilterResults(folder,prefix,false,'off');
if nargin>0
    if nargin<2, realPrefix=""; end
    d=loadLinearizedParameterFlowSimulationCSVs(realFolder,realPrefix);
    assert(all(ismember(d.pseudo.updateTimes,d.filtered.time(d.accepted))));
end
fprintf('LPF workflow tests passed.\n');
    function write(label,values,columns)
        writetable(array2table(values,'VariableNames',columns),fullfile(folder,prefix+'_'+label+'.csv'));
    end
    function columns=names(symbol,nr,nc)
        columns=strings(1,nr*nc);
        for c=1:nc
            for row=1:nr, columns((c-1)*nr+row)=sprintf('%s_%d_%d',symbol,row,c); end
        end
    end
end

