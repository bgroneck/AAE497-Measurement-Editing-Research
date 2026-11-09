function result=analyzeAllOrbitalFilterResults(saveFigures,outputFolder)
% Compare all four current six-state models, without altering the KF/PF API.
if nargin<1, saveFigures=true; end
root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
if nargin<2, outputFolder=fullfile(root,'DataProcessing','allFilterComparisonPlots'); end
names=["KF","PF","EKF","LPF"];
folders=["KalmanFilter","ParameterFlowFilter","ExtendedKalmanFilter","LinearizedParameterFlowFilter"];
prefixes=["cartesianOrbitalKalmanFilterSystem","cartesianOrbitalParameterFlowFilterSystem", ...
    "cartesianOrbitalExtendedKalmanFilterSystem","cartesianOrbitalLPFFilterSystem"];
spaces=["Cartesian","Cartesian","RangeAngle","RangeAngle"];
for i=1:4
    runs(i)=struct('Name',names(i),'Folder',fullfile(root,'matlabSystemObjects',folders(i),'results'), ...
        'Prefix',prefixes(i),'MeasurementSpace',spaces(i)); %#ok<AGROW>
end
result=compareOrbitalFilterResults(runs,outputFolder,saveFigures);
end
