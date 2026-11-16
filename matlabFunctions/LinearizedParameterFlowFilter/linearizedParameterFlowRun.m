function run = linearizedParameterFlowRun(variant)
% Identify the model and results folder for an LPF measurement-editing variant.
arguments
    variant (1,1) string {mustBeMember(variant, ["PriorInnovation","PostResidual"])} = "PriorInnovation"
end
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
modelFolder = fullfile(root, "matlabSystemObjects", ...
    "LinearizedParameterFlowFilter", variant + "MeasEdit");
run = struct('Name', "LPF-" + variant, 'Folder', fullfile(modelFolder, "results"), ...
    'Prefix', "cartesianOrbitalLPF" + variant + "System", 'MeasurementSpace', "RangeAngle");
end
