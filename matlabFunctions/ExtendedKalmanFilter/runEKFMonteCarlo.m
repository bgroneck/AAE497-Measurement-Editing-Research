function [summary, simOutputs, summaryFile, aggregateSummary, ...
        aggregateSummaryFile] = runEKFMonteCarlo(numberOfRuns, options)
%RUNEKFMONTECARLO Run repeated extended Kalman-filter Simulink simulations.
%
%   SUMMARY = RUNEKFMONTECARLO(N) runs the
%   cartesianOrbitalExtendedKalmanFilterSystem model N times. Every run receives a
%   distinct seeds for the Gaussian noise blocks and one shared seed for
%   the three uniform outlier triggers, so they fire at the same times.
%   The model StopFcn is disabled only for these simulations, preventing
%   parallel runs from overwriting the standard single-run CSV files.
%
%   [SUMMARY, SIMOUTPUTS, SUMMARYFILE, AGGREGATESUMMARY,
%   AGGREGATESUMMARYFILE] = RUNEKFMONTECARLO(...) also returns the
%   reduced SimulationOutput objects, the per-run CSV path, a two-row table
%   of averages, and its CSV path. Full yout histories are removed before
%   the reduced SimulationOutput objects are returned to the caller.
%
%   Name-value options:
%       BaseSeed              First run seed. Default: 10000
%       StopTime              Temporary model stop time. An empty value
%                             uses the stop time stored in the model.
%       UseFastRestart        Request parsim fast restart. Default: false.
%                             The reduced PostSimFcn workflow currently
%                             disables it to preserve yout on every run.
%       ShowSimulationManager Open Simulation Manager. Default: true
%       SaveSummary           Write the summary CSV. Default: true
%       ResultsFolder         Summary output folder. Default: results
%       MaxMeasurementFalseRejections
%                             Maximum false measurement rejections included
%                             in the filtered aggregate row. Default: 10
%
%   Example:
%       summary = runEKFMonteCarlo(100);
%
%   Short test run:
%       summary = runEKFMonteCarlo(3, StopTime="3600", ...
%           ShowSimulationManager=false);
%
%   Define posVec and velVec in the base workspace as for a normal model run.
%   State-error columns match runKalmanMonteCarlo. Innovation magnitudes
%   use range (m), azimuth (rad), and elevation (rad). Detection statistics
%   describe the joint measurement gate after its initialization delay.
%   Aggregate rows contain arithmetic means across successful runs, then
%   across successful runs meeting MaxMeasurementFalseRejections.

    arguments
        numberOfRuns (1,1) double {mustBeInteger, mustBePositive}
        options.BaseSeed (1,1) double {mustBeInteger, mustBeNonnegative} = 10000
        options.StopTime (1,1) string = ""
        options.UseFastRestart (1,1) logical = false
        options.ShowSimulationManager (1,1) logical = true
        options.SaveSummary (1,1) logical = true
        options.ResultsFolder (1,1) string = ""
        options.MaxMeasurementFalseRejections (1,1) double ...
            {mustBeInteger, mustBeNonnegative} = 10
    end

    model = "cartesianOrbitalExtendedKalmanFilterSystem";
    functionFolder = string(fileparts(mfilename('fullpath')));
    repositoryFolder = fileparts(fileparts(functionFolder));
    modelFolder = fullfile(repositoryFolder, ...
        "matlabSystemObjects", "ExtendedKalmanFilter");
    addpath(repositoryFolder);
    setupFilteringPaths();
    addpath(modelFolder);

    originalFolder = string(pwd);
    folderCleanup = onCleanup(@() cd(originalFolder));
    cd(modelFolder);

    modelWasLoaded = bdIsLoaded(model);
    load_system(model);
    % Only close models owned by this invocation. An existing model may
    % contain unsaved edits that must survive success or error cleanup.
    if ~modelWasLoaded
        modelCleanup = onCleanup(@() close_system(model, 0));
    end

    randomBlocks = find_system(model, 'LookUnderMasks', 'all', ...
        'FollowLinks', 'on', 'BlockType', 'RandomNumber');
    randomBlocks = sort(unique(string(randomBlocks)));
    outlierTriggers = find_system(model, 'SearchDepth', 1, ...
        'BlockType', 'UniformRandomNumber');
    assert(numel(outlierTriggers) == 3, ...
        'Expected three uniform outlier triggers in the EKF model.');
    if isempty(randomBlocks)
        error('runEKFMonteCarlo:NoRandomBlocks', ...
            'No random-source blocks were found in %s.', model);
    end

    filterBlock = model + "/CartesianPosVelKalmanFilterSys";
    rejectionDelay = resolveNumericBlockParameter( ...
        filterBlock, 'OutlierRejectionDelay', 0);
    % Initialization counts as the first measurement update.
    % It is always accepted, even when rejectionDelay is zero.
    ungatedUpdateCount = max(1, rejectionDelay);

    useFastRestart = options.UseFastRestart;
    if useFastRestart
        warning('runEKFMonteCarlo:FastRestartDisabled', ...
            ['Fast restart is incompatible with this reduced PostSimFcn ' ...
             'workflow because yout is not preserved on reused workers. ' ...
             'Running without fast restart.']);
        useFastRestart = false;
    end

    simInputs(1:numberOfRuns) = Simulink.SimulationInput(model);
    runSeeds = zeros(numberOfRuns, 1);
    for runIndex = 1:numberOfRuns
        runSeed = options.BaseSeed + 1000*(runIndex-1);
        runSeeds(runIndex) = runSeed;

        currentInput = simInputs(runIndex);
        currentInput = currentInput.setModelParameter('StopFcn', '');
        currentInput = currentInput.setModelParameter( ...
            'SaveOutput', 'on', 'OutputSaveName', 'yout', ...
            'SaveFormat', 'Dataset');
        if strlength(options.StopTime) > 0
            currentInput = currentInput.setModelParameter( ...
                'StopTime', char(options.StopTime));
        end

        for blockIndex = 1:numel(randomBlocks)
            blockSeed = runSeed + blockIndex;
            currentInput = currentInput.setBlockParameter( ...
                char(randomBlocks(blockIndex)), 'Seed', ...
                sprintf('%u', blockSeed));
        end
        triggerSeed = sprintf('%u', runSeed + numel(randomBlocks) + 1);
        for triggerIndex = 1:numel(outlierTriggers)
            currentInput = currentInput.setBlockParameter( ...
                outlierTriggers{triggerIndex}, 'Seed', triggerSeed);
        end

        currentInput = currentInput.setPostSimFcn( ...
            @(simOut) reduceSimulationOutput(simOut, runIndex, ...
            runSeed, ungatedUpdateCount));
        currentInput.UserString = sprintf( ...
            'Monte Carlo run %d, base seed %d', runIndex, runSeed);
        simInputs(runIndex) = currentInput;
    end

    simOutputs = parsim(simInputs, ...
        'UseFastRestart', onOff(useFastRestart), ...
        'ShowSimulationManager', onOff(options.ShowSimulationManager), ...
        'ManageDependencies', 'on', ...
        'TransferBaseWorkspaceVariables', 'on', ...
        'ShowProgress', 'on');

    rows = repmat(emptySummary(), numberOfRuns, 1);
    for runIndex = 1:numberOfRuns
        rows(runIndex).Run = runIndex;
        rows(runIndex).Seed = runSeeds(runIndex);
        if strlength(string(simOutputs(runIndex).ErrorMessage)) > 0
            rows(runIndex).ErrorMessage = ...
                string(simOutputs(runIndex).ErrorMessage);
        elseif isprop(simOutputs(runIndex), 'MonteCarloSummary')
            rows(runIndex) = simOutputs(runIndex).MonteCarloSummary;
        else
            rows(runIndex).ErrorMessage = ...
                "Simulation completed without a Monte Carlo summary.";
        end
    end
    summary = struct2table(rows);
    aggregateSummary = aggregateRunStatistics(summary, ...
        options.MaxMeasurementFalseRejections);

    if options.SaveSummary
        if strlength(options.ResultsFolder) == 0
            resultsFolder = fullfile(modelFolder, "results");
        else
            resultsFolder = options.ResultsFolder;
        end
        if ~isfolder(resultsFolder)
            mkdir(resultsFolder);
        end
        timestamp = string(datetime('now', ...
            'Format', 'yyyyMMdd_HHmmss'));
        summaryFile = fullfile(resultsFolder, ...
            "monte_carlo_summary_" + timestamp + ".csv");
        aggregateSummaryFile = fullfile(resultsFolder, ...
            "monte_carlo_aggregate_" + timestamp + ".csv");
        writetable(summary, summaryFile);
        writetable(aggregateSummary, aggregateSummaryFile);
    else
        summaryFile = "";
        aggregateSummaryFile = "";
    end

    fprintf('\nMonte Carlo runs complete: %d successful, %d failed.\n', ...
        nnz(summary.Success), nnz(~summary.Success));
    if strlength(summaryFile) > 0
        fprintf('Summary written to %s\n', summaryFile);
        fprintf('Aggregate summary written to %s\n', ...
            aggregateSummaryFile);
    end

    clear modelCleanup folderCleanup
end

function simOut = reduceSimulationOutput( ...
        simOut, runIndex, runSeed, ungatedUpdateCount)
    yout = simOut.get('yout');
    if ~isa(yout, 'Simulink.SimulationData.Dataset') || ...
            numElements(yout) ~= 20
        error('runEKFMonteCarlo:UnexpectedOutputLayout', ...
            'Expected the current 20-output EKF model layout.');
    end

    filteredPosition = getSignal(yout, 1, 3);
    filteredVelocity = getSignal(yout, 2, 3);
    updateFlag = getSignal(yout, 3, 1);
    stateCovar = getSignal(yout, 5, 36);
    innovation = getSignal(yout, 6, 3);
    gain = getSignal(yout, 8, 18);
    truthPosition = getSignal(yout, 10, 3);
    truthVelocity = getSignal(yout, 17, 3);
    rangeOutlier = getSignal(yout, 11, 1);
    azimuthOutlier = getSignal(yout, 12, 1);
    elevationOutlier = getSignal(yout, 13, 1);

    filteredAtTruthPosition = interpolateSignal( ...
        filteredPosition, truthPosition.time);
    filteredAtTruthVelocity = interpolateSignal( ...
        filteredVelocity, truthVelocity.time);
    positionError = filteredAtTruthPosition - truthPosition.data;
    velocityError = filteredAtTruthVelocity - truthVelocity.data;
    positionErrorNorm = rowNorm(positionError);
    velocityErrorNorm = rowNorm(velocityError);

    covarianceAtTruthPosition = interpolateSignal( ...
        stateCovar, truthPosition.time);
    covarianceAtTruthVelocity = interpolateSignal( ...
        stateCovar, truthVelocity.time);
    diagonalIndices = 1:7:36;
    positionCovariance3Sigma = 3*sqrt(max( ...
        covarianceAtTruthPosition(:,diagonalIndices(1:3)), 0));
    velocityCovariance3Sigma = 3*sqrt(max( ...
        covarianceAtTruthVelocity(:,diagonalIndices(4:6)), 0));

    updateMask = logical(updateFlag.data(:,1));
    updateIndices = find(updateMask);
    evaluatedIndices = updateIndices((ungatedUpdateCount+1):end);

    assert(isequal(updateFlag.time, gain.time, innovation.time), ...
        'EKF update, gain, and innovation timestamps must match.');
    gainActive = any(abs(gain.data) > 1e-12, 2);
    rejected = ~gainActive(evaluatedIndices);
    evaluationTime = gain.time(evaluatedIndices);
    evaluatedInnovation = innovation.data(evaluatedIndices,:);

    rangeTruth = sampleFlags(rangeOutlier, evaluationTime);
    azimuthTruth = sampleFlags(azimuthOutlier, evaluationTime);
    elevationTruth = sampleFlags(elevationOutlier, evaluationTime);
    % The EKF accepts or rejects all three measurement channels together.
    measurementTruth = rangeTruth | azimuthTruth | elevationTruth;
    detection = detectionMetrics(measurementTruth, rejected);
    result = emptySummary();
    result.Run = runIndex;
    result.Seed = runSeed;
    result.Success = true;
    result.PositionRMSE_m = sqrt(mean(positionErrorNorm.^2));
    result.VelocityRMSE_mps = sqrt(mean(velocityErrorNorm.^2));
    result.MaxPositionError_m = max(positionErrorNorm);
    result.MaxVelocityError_mps = max(velocityErrorNorm);
    result.FinalPositionError_m = positionErrorNorm(end);
    result.FinalVelocityError_mps = velocityErrorNorm(end);
    result.MeanRangeInnovationMagnitude_m = safeMean(abs(evaluatedInnovation(:,1)));
    result.MeanAzimuthInnovationMagnitude_rad = safeMean(abs(evaluatedInnovation(:,2)));
    result.MeanElevationInnovationMagnitude_rad = safeMean(abs(evaluatedInnovation(:,3)));
    result.MeanPositionCovariance3Sigma_m = safeMean( ...
        positionCovariance3Sigma(:));
    result.MeanVelocityCovariance3Sigma_mps = safeMean( ...
        velocityCovariance3Sigma(:));
    result.PositionSample3Sigma_m = mean(3*std(positionError, 0, 1));
    result.VelocitySample3Sigma_mps = mean( ...
        3*std(velocityError, 0, 1));
    result.EvaluatedUpdates = numel(evaluationTime);
    result.RangeOutliers = nnz(rangeTruth);
    result.AzimuthOutliers = nnz(azimuthTruth);
    result.ElevationOutliers = nnz(elevationTruth);
    result.MeasurementOutliers = detection.Outliers;
    result.MeasurementRejections = detection.Rejections;
    result.MeasurementFalseRejections = detection.FalseRejections;
    result.MeasurementMissedOutliers = detection.MissedOutliers;
    result.MeasurementDetectionPrecision = detection.Precision;
    result.MeasurementDetectionRecall = detection.Recall;
    result.Diverged = any(~isfinite([positionErrorNorm; ...
        velocityErrorNorm])) || result.MaxPositionError_m > 1e7;
    result.ErrorMessage = "";

    simOut = struct('MonteCarloSummary', result);
end

function result = emptySummary()
    result = struct( ...
        'Run', NaN, ...
        'Seed', NaN, ...
        'Success', false, ...
        'PositionRMSE_m', NaN, ...
        'VelocityRMSE_mps', NaN, ...
        'MaxPositionError_m', NaN, ...
        'MaxVelocityError_mps', NaN, ...
        'FinalPositionError_m', NaN, ...
        'FinalVelocityError_mps', NaN, ...
        'MeanRangeInnovationMagnitude_m', NaN, ...
        'MeanAzimuthInnovationMagnitude_rad', NaN, ...
        'MeanElevationInnovationMagnitude_rad', NaN, ...
        'MeanPositionCovariance3Sigma_m', NaN, ...
        'MeanVelocityCovariance3Sigma_mps', NaN, ...
        'PositionSample3Sigma_m', NaN, ...
        'VelocitySample3Sigma_mps', NaN, ...
        'EvaluatedUpdates', NaN, ...
        'RangeOutliers', NaN, ...
        'AzimuthOutliers', NaN, ...
        'ElevationOutliers', NaN, ...
        'MeasurementOutliers', NaN, ...
        'MeasurementRejections', NaN, ...
        'MeasurementFalseRejections', NaN, ...
        'MeasurementMissedOutliers', NaN, ...
        'MeasurementDetectionPrecision', NaN, ...
        'MeasurementDetectionRecall', NaN, ...
        'Diverged', false, ...
        'ErrorMessage', "");
end

function aggregate = aggregateRunStatistics(summary, ...
        maxMeasurementFalseRejections)
    successful = summary.Success;
    includedMasks = { ...
        successful, ...
        successful & summary.MeasurementFalseRejections <= ...
            maxMeasurementFalseRejections};
    cohort = [ ...
        "All successful runs"; ...
        "Measurement false rejections <= " + ...
            string(maxMeasurementFalseRejections)];
    requestedRuns = repmat(height(summary), 2, 1);
    successfulRuns = repmat(nnz(successful), 2, 1);
    failedRuns = repmat(nnz(~successful), 2, 1);
    includedRuns = zeros(2,1);
    excludedSuccessfulRuns = zeros(2,1);
    divergedFraction = NaN(2,1);

    aggregate = table(cohort, requestedRuns, successfulRuns, failedRuns, ...
        includedRuns, excludedSuccessfulRuns, divergedFraction, ...
        'VariableNames', {'Cohort', 'RequestedRuns', 'SuccessfulRuns', ...
        'FailedRuns', 'IncludedRuns', 'ExcludedSuccessfulRuns', ...
        'DivergedFraction'});

    nonMetricNames = ["Run", "Seed", "Success", "Diverged", ...
        "ErrorMessage"];
    metricNames = setdiff(string(summary.Properties.VariableNames), ...
        nonMetricNames, 'stable');
    for metricIndex = 1:numel(metricNames)
        aggregate.(metricNames(metricIndex)) = NaN(2,1);
    end

    for cohortIndex = 1:2
        mask = includedMasks{cohortIndex};
        aggregate.IncludedRuns(cohortIndex) = nnz(mask);
        aggregate.ExcludedSuccessfulRuns(cohortIndex) = ...
            nnz(successful & ~mask);
        if ~any(mask)
            continue;
        end
        aggregate.DivergedFraction(cohortIndex) = ...
            mean(summary.Diverged(mask));
        for metricIndex = 1:numel(metricNames)
            metricName = metricNames(metricIndex);
            aggregate.(metricName)(cohortIndex) = mean( ...
                summary.(metricName)(mask), 'omitnan');
        end
    end
end

function metrics = detectionMetrics(truth, rejected)
    truePositive = nnz(truth & rejected);
    falsePositive = nnz(~truth & rejected);
    falseNegative = nnz(truth & ~rejected);
    metrics = struct( ...
        'Outliers', nnz(truth), ...
        'Rejections', nnz(rejected), ...
        'FalseRejections', falsePositive, ...
        'MissedOutliers', falseNegative, ...
        'Precision', safeRatio(truePositive, ...
            truePositive + falsePositive), ...
        'Recall', safeRatio(truePositive, ...
            truePositive + falseNegative));
end

function ratio = safeRatio(numerator, denominator)
    if denominator == 0
        ratio = NaN;
    else
        ratio = numerator / denominator;
    end
end

function value = safeMean(values)
    if isempty(values)
        value = NaN;
    else
        value = mean(values, 'omitnan');
    end
end

function values = sampleFlags(signal, sampleTime)
    if isempty(sampleTime)
        values = false(0,1);
        return;
    end
    values = interp1(signal.time, double(signal.data(:,1)), ...
        sampleTime, 'previous', 'extrap') > 0.5;
end

function interpolated = interpolateSignal(signal, targetTime)
    interpolated = interp1(signal.time, signal.data, ...
        targetTime, 'linear', NaN);
    if any(isnan(interpolated), 'all')
        error('runEKFMonteCarlo:InterpolationRange', ...
            'Truth samples fall outside the filtered-state time range.');
    end
end

function signal = getSignal(yout, elementIndex, expectedWidth)
    element = yout.getElement(elementIndex);
    if isa(element, 'Simulink.SimulationData.Signal')
        values = element.Values;
    else
        values = element;
    end

    if isa(values, 'timeseries')
        time = double(values.Time(:));
        data = values.Data;
    elseif istimetable(values)
        time = seconds(values.Properties.RowTimes - ...
            values.Properties.RowTimes(1));
        data = values.Variables;
    else
        error('runEKFMonteCarlo:UnsupportedSignalType', ...
            'Root output %d is not a timeseries or timetable.', ...
            elementIndex);
    end

    data = orientSamplesByRow(data, numel(time), elementIndex);
    if size(data, 2) ~= expectedWidth
        error('runEKFMonteCarlo:WrongSignalWidth', ...
            'Root output %d has width %d; expected %d.', ...
            elementIndex, size(data,2), expectedWidth);
    end
    signal = struct('time', time, 'data', double(data));
end

function data = orientSamplesByRow(data, sampleCount, elementIndex)
    data = squeeze(data);
    if sampleCount == 1 && isvector(data)
        data = reshape(data, 1, []);
    elseif size(data,1) == sampleCount
        data = reshape(data, sampleCount, []);
    elseif size(data,ndims(data)) == sampleCount
        order = [ndims(data), 1:(ndims(data)-1)];
        data = reshape(permute(data, order), sampleCount, []);
    else
        error('runEKFMonteCarlo:SampleCountMismatch', ...
            ['Cannot align root output %d with its %d time ' ...
             'samples.'], elementIndex, sampleCount);
    end
end

function magnitude = rowNorm(values)
    magnitude = sqrt(sum(values.^2, 2));
end

function value = resolveNumericBlockParameter( ...
        blockPath, parameterName, defaultValue)
    try
        expression = get_param(blockPath, parameterName);
        value = str2double(expression);
        if isnan(value)
            value = double(slResolve(expression, blockPath));
        end
    catch
        value = defaultValue;
    end
    value = max(0, floor(value));
end

function value = onOff(flag)
    if flag
        value = 'on';
    else
        value = 'off';
    end
end

