function run = linearizedParameterFlowRun(variant)
% Identify the model and results folder for an LPF variant.
arguments
    variant (1,1) string {mustBeMember(variant, ["LPF","measUnderweightedLPF"])} = "LPF"
end
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
modelFolder = fullfile(root, "matlabSystemObjects", ...
    "LinearizedParameterFlowFilter", variant);
if variant == "LPF"
    prefix = "cartesianOrbitalLPFSystem";
else
    prefix = "cartesianOrbitalMeasUnderweightedLPFSystem";
end
run = struct('Name', variant, 'Folder', fullfile(modelFolder, "results"), ...
    'Prefix', prefix, 'MeasurementSpace', "RangeAngle");
end
