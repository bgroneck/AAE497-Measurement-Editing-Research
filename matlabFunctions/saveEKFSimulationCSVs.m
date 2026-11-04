function files = saveEKFSimulationCSVs(simulationOutput, outputFolder, filePrefix)
% Export only the 32-port orbital EKF model. Units: m, m/s, radians.
if isa(simulationOutput,'Simulink.SimulationOutput')
    yout = simulationOutput.yout;
else
    yout = simulationOutput;
end
assert(numElements(yout)==32,'EKF exporter requires the 32-output model.');
if ~isfolder(outputFolder), mkdir(outputFolder); end
files = struct;
writeGroup('truth',[17 28],{'X_m','Y_m','Z_m','VX_mps','VY_mps','VZ_mps'},[3 3]);
writeGroup('filtered',[1 2],{'X_m','Y_m','Z_m','VX_mps','VY_mps','VZ_mps'},[3 3]);
% Port 26 is the ideal azimuth; export the actual noisy azimuth from port 32.
writeGroup('measurements',[25 32 27],{'Range_m','Azimuth_rad','Elevation_rad'},[1 1 1]);
writeGroup('ideal_measurements',[29 30 31],{'Range_m','Azimuth_rad','Elevation_rad'},[1 1 1]);
writeGroup('outlier_flags',[22 23 24],{'RangeOutlier','AzimuthOutlier','ElevationOutlier'},[1 1 1]);
writeGroup('meas_update_bool',8,{'MeasUpdateBool'},1);
writeGroup('has_initial_measurement',9,{'HasInitialMeasurement'},1);
writeGroup('innovation',11,{'Range_m','Azimuth_rad','Elevation_rad'},3);
writeGroup('post_fit_residual',14,{'Range_m','Azimuth_rad','Elevation_rad'},3);
writeGroup('state_covariance',10,matrixNames('P',6,6),36);
writeGroup('innovation_covariance',12,matrixNames('S',3,3),9);
writeGroup('gain',13,matrixNames('K',6,3),18);
    function writeGroup(label,ports,names,widths)
        values=[]; times=[];
        for j=1:numel(ports)
            e=yout.getElement(ports(j)); v=e.Values;
            t=double(v.Time(:)); d=v.Data;
            if v.IsTimeFirst
                d=reshape(d,numel(t),[]);
            else
                d=reshape(permute(d,[ndims(d),1:ndims(d)-1]),numel(t),[]);
            end
            assert(size(d,2)==widths(j),'Unexpected width at output %d.',ports(j));
            if j==1
                times=t;
            else
                % Root outputs can inherit different sample rates. Keep
                % actual common samples; do not interpolate noisy data.
                [commonTime,previousRows,currentRows]=intersect(times,t,'stable');
                assert(~isempty(commonTime), ...
                    'No common timestamps in %s at output %d.',label,ports(j));
                times=commonTime;
                values=values(previousRows,:);
                d=d(currentRows,:);
            end
            values=[values,double(d)]; %#ok<AGROW>
        end
        filename=fullfile(outputFolder,string(filePrefix)+"_"+label+".csv");
        writetable(array2table([times,values],'VariableNames',[{'Time_s'},names]),filename);
        files.(label)=filename;
    end
end
function names=matrixNames(prefix,n,m)
names=cell(1,n*m); k=0;
for c=1:m
    for r=1:n
        k=k+1; names{k}=sprintf('%s_%d_%d',prefix,r,c);
    end
end
end
