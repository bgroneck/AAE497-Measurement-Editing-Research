function result=analyzeAllOrbitalFilterResults(saveFigures,outputFolder,lpfVariant)
% Compare KF, PF, EKF, and a selected LPF variant.
if nargin<1, saveFigures=true; end
root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
if nargin<2 || strlength(string(outputFolder))==0, outputFolder=fullfile(root,'DataProcessing','allFilterComparisonPlots'); end
if nargin<3, lpfVariant="PriorInnovation"; end
names=["KF","PF","EKF"];
folders=["KalmanFilter","ParameterFlowFilter","ExtendedKalmanFilter"];
prefixes=["cartesianOrbitalKalmanFilterSystem","cartesianOrbitalParameterFlowFilterSystem", ...
    "cartesianOrbitalExtendedKalmanFilterSystem"];
spaces=["Cartesian","Cartesian","RangeAngle"];
for i=1:3
    runs(i)=struct('Name',names(i),'Folder',fullfile(root,'matlabSystemObjects',folders(i),'results'), ...
        'Prefix',prefixes(i),'MeasurementSpace',spaces(i)); %#ok<AGROW>
end
runs(4)=linearizedParameterFlowRun(lpfVariant);
result=compareOrbitalFilterResults(runs,outputFolder,saveFigures);
end
