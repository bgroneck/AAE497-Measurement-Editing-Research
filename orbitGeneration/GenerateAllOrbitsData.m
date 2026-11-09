%GENERATEALLORBITSDATA Propagate every OMM record in a configured XML file.
%   Run this script from MATLAB by opening it and selecting Run, or by
%   navigating to the repository root and entering:
%
%       GenerateAllOrbitsData
%
%   The script propagates every orbit from its own OMM epoch for 24 hours
%   at 60-second intervals in MATLAB's "inertial" coordinate frame.
%   With xmlFileName="allOrbits.xml", PropagateOmmXml writes batches of
%   1,000 orbits to:
%
%       tleFiles/propagatedOrbits/allOrbits_propagated_1.csv
%       tleFiles/propagatedOrbits/allOrbits_propagated_2.csv
%       ...
%
%   The function stops without starting propagation if any planned output
%   file already exists. The first-batch validation file has a different
%   name and therefore does not conflict with these production files.

%% Configuration

propagationDuration = hours(24);
sampleTime = seconds(60);
outputCoordinateFrame = "inertial";
xmlFileName = "leoOrbits.xml";

%% Resolve project paths

scriptPath = string(mfilename("fullpath"));
orbitFolder = string(fileparts(scriptPath));
repositoryRoot = fileparts(orbitFolder);
functionsFolder = fullfile(repositoryRoot, "matlabFunctions");
xmlFile = fullfile(orbitFolder, "tleFiles", "xmlFiles", ...
    xmlFileName);
[~, outputBaseName] = fileparts(xmlFileName);
outputFileName = fullfile(orbitFolder, "tleFiles", ...
    "propagatedOrbits", outputBaseName + "_propagated.csv");

if ~isfile(xmlFile)
    error("GenerateAllOrbitsData:XmlFileNotFound", ...
        "The configured XML file was not found at: %s", xmlFile);
end

if ~isfolder(functionsFolder)
    error("GenerateAllOrbitsData:FunctionsFolderNotFound", ...
        "The MATLAB functions folder was not found at: %s", ...
        functionsFolder);
end

addpath(repositoryRoot);
setupFilteringPaths();
if isempty(which("PropagateOmmXml"))
    error("GenerateAllOrbitsData:FunctionNotFound", ...
        "MATLAB could not find PropagateOmmXml.m.");
end

%% Confirm the full production run

fprintf("Input XML: %s\n", xmlFile);
fprintf("Output base: %s\n", outputFileName);
fprintf("Duration: %.0f hours per orbit\n", ...
    hours(propagationDuration));
fprintf("Sample spacing: %.0f seconds\n", seconds(sampleTime));
fprintf("Coordinate frame: %s\n", outputCoordinateFrame);
fprintf("Output will be written in batches of up to 1,000 orbits.\n");

response = lower(strtrim(string(input( ...
    "Proceed with propagation of the configured XML file? [y/n]: ", ...
    "s"))));
if response ~= "y" && response ~= "yes"
    fprintf("Propagation cancelled. No output files were created.\n");
    return
end

%% Propagate and export

runTimer = tic;
propagationSummary = PropagateOmmXml(xmlFile, ...
    Duration=propagationDuration, ...
    SampleTime=sampleTime, ...
    OutputCoordinateFrame=outputCoordinateFrame, ...
    OutputFileName=outputFileName);
elapsedHours = toc(runTimer) / 3600;

fprintf("Completed %s propagation in %.2f hours.\n", ...
    xmlFileName, elapsedHours);
disp(propagationSummary);
