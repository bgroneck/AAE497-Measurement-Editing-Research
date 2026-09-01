function summary = PropagateOmmXml(xmlPath, options)
%PROPAGATEOMMXML Import OMM XML data, propagate each orbit, and write CSV.
%   SUMMARY = PROPAGATEOMMXML(XMLPATH) imports the Space-Track orbit
%   mean-elements message (OMM) file at XMLPATH. Each orbit is propagated
%   from its own OMM epoch for 24 hours at 60-second intervals. Results are
%   written beside the XML file using the name
%   <XML-name>_propagated.csv.
%
%   SUMMARY = PROPAGATEOMMXML(XMLPATH, Name=Value) specifies options:
%
%     Duration               Propagation duration for every orbit.
%                            Default: hours(24)
%     SampleTime             Interval between output states.
%                            Default: seconds(60)
%     OutputCoordinateFrame  MATLAB R2024b propagateOrbit output frame.
%                            Supported values are "inertial" and
%                            "fixed-frame". Default: "inertial"
%     OutputFileName         Base CSV path and filename. If omitted, the
%                            function uses <XML-name>_propagated.csv beside
%                            the input XML file. A missing .csv extension is
%                            added automatically.
%
%   Orbits are written in batches of 1,000. When more than one batch is
%   required, the function inserts _1, _2, and so on before the .csv
%   extension. A single batch does not receive a numeric suffix. The
%   function stops before propagation if any planned output file exists.
%
%   Each CSV row contains the catalog number, object name, source OMM epoch,
%   absolute UTC sample time, elapsed seconds since that epoch, coordinate
%   frame, position in meters, and velocity in meters per second.
%
%   EpochUTC is the UTC instant at which the source mean elements apply.
%   AbsoluteTimeUTC is the UTC instant of an individual propagated sample.
%   ElapsedTimeSeconds is zero at EpochUTC and increases through Duration.
%
%   SUMMARY contains one row per output batch and records its orbit range,
%   sample count, coordinate frame, and output filename.
%
%   Example:
%     summary = PropagateOmmXml("allOrbits.xml");
%
%     summary = PropagateOmmXml("allOrbits.xml", ...
%         Duration=hours(12), ...
%         SampleTime=seconds(30), ...
%         OutputCoordinateFrame="fixed-frame", ...
%         OutputFileName="results/allOrbitsECEF.csv");
%
%   See also OMMREAD, PROPAGATEORBIT, WRITETABLE.

    arguments (Input)
        xmlPath (1,1) string {mustBeFile}
        options.Duration (1,1) duration {mustBePositiveDuration} = hours(24)
        options.SampleTime (1,1) duration {mustBePositiveDuration} = seconds(60)
        options.OutputCoordinateFrame (1,1) string ...
            {mustBeMember(options.OutputCoordinateFrame, ...
            ["inertial", "fixed-frame"])} = "inertial"
        options.OutputFileName (1,1) string = ""
    end

    batchSize = 1000;
    xmlPath = string(xmlPath);

    [xmlFolder, xmlBaseName, xmlExtension] = fileparts(xmlPath);
    if ~strcmpi(xmlExtension, ".xml")
        error("PropagateOmmXml:InvalidInputExtension", ...
            "The input file must have an .xml extension.");
    end

    baseOutputPath = resolveOutputPath( ...
        options.OutputFileName, xmlFolder, xmlBaseName);
    ensureOutputFolderExists(baseOutputPath);

    fprintf("Importing OMM records from %s ...\n", xmlPath);
    ommData = ommread(xmlPath);
    orbitCount = numel(ommData);
    if orbitCount == 0
        error("PropagateOmmXml:NoOmmRecords", ...
            "The input XML file does not contain any OMM records.");
    end

    batchCount = ceil(orbitCount / batchSize);
    outputFiles = buildOutputFileNames(baseOutputPath, batchCount);
    existingFiles = outputFiles(isfile(outputFiles));
    if ~isempty(existingFiles)
        error("PropagateOmmXml:OutputAlreadyExists", ...
            "Propagation stopped because this output file already exists: %s", ...
            existingFiles(1));
    end

    elapsedDurations = buildElapsedDurations( ...
        options.Duration, options.SampleTime);
    elapsedTimeSeconds = seconds(elapsedDurations);
    samplesPerOrbit = numel(elapsedDurations);

    summary = initializeSummaryTable(batchCount);

    for batchNumber = 1:batchCount
        firstOrbit = (batchNumber - 1) * batchSize + 1;
        lastOrbit = min(batchNumber * batchSize, orbitCount);
        batchData = ommData(firstOrbit:lastOrbit);

        fprintf("Propagating batch %d of %d (orbits %d-%d) ...\n", ...
            batchNumber, batchCount, firstOrbit, lastOrbit);

        outputTable = propagateBatch(batchData, elapsedDurations, ...
            elapsedTimeSeconds, options.OutputCoordinateFrame);
        writetable(outputTable, outputFiles(batchNumber));

        summary.BatchNumber(batchNumber) = batchNumber;
        summary.FirstOrbitIndex(batchNumber) = firstOrbit;
        summary.LastOrbitIndex(batchNumber) = lastOrbit;
        summary.OrbitCount(batchNumber) = lastOrbit - firstOrbit + 1;
        summary.SamplesPerOrbit(batchNumber) = samplesPerOrbit;
        summary.DurationSeconds(batchNumber) = seconds(options.Duration);
        summary.SampleTimeSeconds(batchNumber) = seconds(options.SampleTime);
        summary.CoordinateFrame(batchNumber) = ...
            options.OutputCoordinateFrame;
        summary.OutputFile(batchNumber) = outputFiles(batchNumber);

        fprintf("Wrote %s\n", outputFiles(batchNumber));
    end
end

function outputTable = propagateBatch( ...
        ommData, elapsedDurations, elapsedTimeSeconds, coordinateFrame)
%PROPAGATEBATCH Propagate one batch and arrange it in long-table format.

    orbitCount = numel(ommData);
    samplesPerOrbit = numel(elapsedDurations);
    rowCount = orbitCount * samplesPerOrbit;

    catalogNumber = zeros(rowCount, 1);
    objectName = strings(rowCount, 1);
    epochUTC = NaT(rowCount, 1, TimeZone="UTC");
    absoluteTimeUTC = NaT(rowCount, 1, TimeZone="UTC");
    elapsedSeconds = repmat(elapsedTimeSeconds, orbitCount, 1);
    outputFrame = repmat(coordinateFrame, rowCount, 1);
    xMeters = zeros(rowCount, 1);
    yMeters = zeros(rowCount, 1);
    zMeters = zeros(rowCount, 1);
    vxMetersPerSecond = zeros(rowCount, 1);
    vyMetersPerSecond = zeros(rowCount, 1);
    vzMetersPerSecond = zeros(rowCount, 1);

    for orbitIndex = 1:orbitCount
        orbit = ommData(orbitIndex);
        epoch = orbit.Epoch;
        epoch.TimeZone = "UTC";
        sampleTimes = epoch + elapsedDurations;

        try
            [position, velocity] = propagateOrbit(sampleTimes, orbit, ...
                PropModel="general-perturbations", ...
                OutputCoordinateFrame=coordinateFrame);
        catch exception
            error("PropagateOmmXml:PropagationFailed", ...
                "Propagation failed for catalog number %g (%s). " + ...
                "No CSV was written for this batch. Cause: %s", ...
                orbit.SatelliteCatalogNumber, string(orbit.Name), ...
                exception.message);
        end

        position = reshape(position, 3, []).';
        velocity = reshape(velocity, 3, []).';
        rows = (orbitIndex - 1) * samplesPerOrbit + ...
            (1:samplesPerOrbit);

        catalogNumber(rows) = orbit.SatelliteCatalogNumber;
        objectName(rows) = string(orbit.Name);
        epochUTC(rows) = epoch;
        absoluteTimeUTC(rows) = sampleTimes;
        xMeters(rows) = position(:, 1);
        yMeters(rows) = position(:, 2);
        zMeters(rows) = position(:, 3);
        vxMetersPerSecond(rows) = velocity(:, 1);
        vyMetersPerSecond(rows) = velocity(:, 2);
        vzMetersPerSecond(rows) = velocity(:, 3);
    end

    epochUTC.Format = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS'Z'";
    absoluteTimeUTC.Format = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS'Z'";

    outputTable = table( ...
        catalogNumber, objectName, epochUTC, absoluteTimeUTC, ...
        elapsedSeconds, outputFrame, ...
        xMeters, yMeters, zMeters, ...
        vxMetersPerSecond, vyMetersPerSecond, vzMetersPerSecond, ...
        VariableNames=[ ...
        "CatalogNumber", "Name", "EpochUTC", "AbsoluteTimeUTC", ...
        "ElapsedTimeSeconds", "CoordinateFrame", ...
        "X_m", "Y_m", "Z_m", "VX_mps", "VY_mps", "VZ_mps"]);
end

function elapsedDurations = buildElapsedDurations(durationValue, sampleTime)
%BUILDELAPSEDDURATIONS Include zero and the requested final duration.

    elapsedDurations = (seconds(0):sampleTime:durationValue).';
    if elapsedDurations(end) < durationValue
        elapsedDurations(end + 1, 1) = durationValue;
    end
end

function outputPath = resolveOutputPath( ...
        requestedPath, xmlFolder, xmlBaseName)
%RESOLVEOUTPUTPATH Apply the default filename and require CSV output.

    if strlength(requestedPath) == 0
        outputPath = fullfile(xmlFolder, xmlBaseName + "_propagated.csv");
        return
    end

    [outputFolder, outputBaseName, outputExtension] = fileparts(requestedPath);
    if strlength(outputExtension) == 0
        outputExtension = ".csv";
    elseif ~strcmpi(outputExtension, ".csv")
        error("PropagateOmmXml:InvalidOutputExtension", ...
            "OutputFileName must use the .csv extension.");
    end

    outputPath = fullfile(outputFolder, outputBaseName + outputExtension);
end

function ensureOutputFolderExists(outputPath)
%ENSUREOUTPUTFOLDEREXISTS Create a requested output folder when necessary.

    outputFolder = fileparts(outputPath);
    if strlength(outputFolder) > 0 && ~isfolder(outputFolder)
        [created, message] = mkdir(outputFolder);
        if ~created
            error("PropagateOmmXml:OutputFolderCreationFailed", ...
                "Unable to create output folder '%s': %s", ...
                outputFolder, message);
        end
    end
end

function outputFiles = buildOutputFileNames(baseOutputPath, batchCount)
%BUILDOUTPUTFILENAMES Add batch suffixes only when multiple files exist.

    [outputFolder, outputBaseName, outputExtension] = ...
        fileparts(baseOutputPath);
    outputFiles = strings(batchCount, 1);

    if batchCount == 1
        outputFiles(1) = baseOutputPath;
        return
    end

    for batchNumber = 1:batchCount
        outputFiles(batchNumber) = fullfile(outputFolder, ...
            outputBaseName + "_" + batchNumber + outputExtension);
    end
end

function summary = initializeSummaryTable(batchCount)
%INITIALIZESUMMARYTABLE Preallocate the batch summary returned to the caller.

    summary = table(Size=[batchCount, 9], ...
        VariableTypes=["double", "double", "double", "double", ...
        "double", "double", "double", "string", "string"], ...
        VariableNames=["BatchNumber", "FirstOrbitIndex", ...
        "LastOrbitIndex", "OrbitCount", "SamplesPerOrbit", ...
        "DurationSeconds", "SampleTimeSeconds", ...
        "CoordinateFrame", "OutputFile"]);
end

function mustBePositiveDuration(value)
%MUSTBEPOSITIVEDURATION Validate a finite duration greater than zero.

    valueInSeconds = seconds(value);
    if ~isfinite(valueInSeconds) || valueInSeconds <= 0
        throwAsCaller(MException( ...
            "PropagateOmmXml:DurationMustBePositive", ...
            "Duration values must be finite and greater than zero."));
    end
end
