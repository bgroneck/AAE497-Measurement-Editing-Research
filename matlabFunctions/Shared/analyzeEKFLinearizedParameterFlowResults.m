function result=analyzeEKFLinearizedParameterFlowResults(saveFigures,outputFolder,lpfVariant)
% Convenience wrapper; compareOrbitalFilterResults also accepts custom runs.
if nargin<1, saveFigures=true; end
root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
if nargin<2 || strlength(string(outputFolder))==0, outputFolder=fullfile(root,'DataProcessing','ekfLpfComparisonPlots'); end
runs(1)=struct('Name',"EKF",'Folder',fullfile(root,'matlabSystemObjects','ExtendedKalmanFilter','results'), ...
    'Prefix',"cartesianOrbitalExtendedKalmanFilterSystem",'MeasurementSpace',"RangeAngle");
if nargin<3, lpfVariant="PriorInnovation"; end
runs(2)=linearizedParameterFlowRun(lpfVariant);
result=compareOrbitalFilterResults(runs,outputFolder,saveFigures);
end
