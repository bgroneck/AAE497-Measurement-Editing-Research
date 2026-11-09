function result=analyzeEKFLinearizedParameterFlowResults(saveFigures,outputFolder)
% Convenience wrapper; compareOrbitalFilterResults also accepts custom runs.
if nargin<1, saveFigures=true; end
root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
if nargin<2, outputFolder=fullfile(root,'DataProcessing','ekfLpfComparisonPlots'); end
runs(1)=struct('Name',"EKF",'Folder',fullfile(root,'matlabSystemObjects','ExtendedKalmanFilter','results'), ...
    'Prefix',"cartesianOrbitalExtendedKalmanFilterSystem",'MeasurementSpace',"RangeAngle");
runs(2)=struct('Name',"LPF",'Folder',fullfile(root,'matlabSystemObjects','LinearizedParameterFlowFilter','results'), ...
    'Prefix',"cartesianOrbitalLPFFilterSystem",'MeasurementSpace',"RangeAngle");
result=compareOrbitalFilterResults(runs,outputFolder,saveFigures);
end
