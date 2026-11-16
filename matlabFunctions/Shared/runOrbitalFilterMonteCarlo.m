function [summary, simOutputs, summaryFile, aggregateSummary, ...
        aggregateSummaryFile] = runOrbitalFilterMonteCarlo( ...
        numberOfRuns, options, model, filterFolder, outputOffset, pseudoTimeSteps)
% Shared Monte Carlo runner for the EKF and linearized parameter-flow models.
    repositoryFolder = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    modelFolder = fullfile(repositoryFolder, "matlabSystemObjects", filterFolder);

    [rows, simOutputs] = runModel(numberOfRuns, options, model, ...
        modelFolder, outputOffset, pseudoTimeSteps);
    summary = struct2table(rows);
    aggregateSummary = aggregateRunStatistics(summary, ...
        options.MaxMeasurementFalseRejections);

    if options.PairedEKF
        if outputOffset == 0
            otherName = "LPF";
            primaryName = "EKF";
            otherModel = "cartesianOrbitalLPFFilterSystem";
            otherFolder = "LinearizedParameterFlowFilter";
            otherOffset = 5;
            otherSteps = options.PseudoTimeSteps;
        else
            otherName = "EKF";
            primaryName = "LPF";
            otherModel = "cartesianOrbitalExtendedKalmanFilterSystem";
            otherFolder = "ExtendedKalmanFilter";
            otherOffset = 0;
            otherSteps = [];
        end
        [otherRows, otherOutputs] = runModel(numberOfRuns, options, otherModel, ...
            fullfile(repositoryFolder, "matlabSystemObjects", otherFolder), ...
            otherOffset, otherSteps);
        otherSummary = struct2table(otherRows);
        otherAggregate = aggregateRunStatistics(otherSummary, ...
            options.MaxMeasurementFalseRejections);

        matched = false(numberOfRuns, 1);
        for index = 1:numberOfRuns
            if isprop(simOutputs(index), 'PairSignature') && ...
                    isprop(otherOutputs(index), 'PairSignature')
                matched(index) = isequal(simOutputs(index).PairSignature, ...
                    otherOutputs(index).PairSignature);
            end
        end
        if any(~matched)
            warning('runOrbitalFilterMonteCarlo:UnmatchedPairs', ...
                '%d of %d run pairs have different inputs or initialization, or failed.', ...
                nnz(~matched), numberOfRuns);
        end
        summary.Filter = repmat(primaryName, numberOfRuns, 1);
        otherSummary.Filter = repmat(otherName, numberOfRuns, 1);
        summary.MatchedInputs = matched;
        otherSummary.MatchedInputs = matched;
        summary = [summary; otherSummary];
        simOutputs = [simOutputs(:); otherOutputs(:)];

        aggregateSummary.Filter = repmat(primaryName, height(aggregateSummary), 1);
        otherAggregate.Filter = repmat(otherName, height(otherAggregate), 1);
        aggregateSummary = [aggregateSummary; otherAggregate];
    end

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

end

function [rows, simOutputs] = runModel(numberOfRuns, options, model, ...
        modelFolder, outputOffset, pseudoTimeSteps)
    if options.PairedEKF
        previousRng = rng;
        rngCleanup = onCleanup(@() rng(previousRng));
    end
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
        'Expected three uniform outlier triggers in the filter model.');
    if isempty(randomBlocks)
        error('runOrbitalFilterMonteCarlo:NoRandomBlocks', ...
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
        warning('runOrbitalFilterMonteCarlo:FastRestartDisabled', ...
            ['Fast restart is incompatible with this reduced PostSimFcn ' ...
             'workflow because yout is not preserved on reused workers. ' ...
             'Running without fast restart.']);
        useFastRestart = false;
    end

    originalInit = string(get_param(model, 'InitFcn'));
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

        if options.PairedEKF
            assert(runSeed + 999 < 2^32 && numel(randomBlocks) < 899, ...
                'Paired simulation seeds exceed the available seed range.');
            % The System object uses randn during initialization.
            currentInput = currentInput.setBlockParameter( ...
                filterBlock, 'SimulateUsing', 'Interpreted execution');
            init = originalInit + newline + ...
                sprintf("rng(%u,'twister');", runSeed + 900);
            currentInput = currentInput.setModelParameter('InitFcn', char(init));
        end

        if ~isempty(pseudoTimeSteps)
            currentInput = currentInput.setBlockParameter( ...
                filterBlock, 'PseudoTimeSteps', num2str(pseudoTimeSteps));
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
            runSeed, ungatedUpdateCount, outputOffset, ...
            options.DivergencePosition_m, options.PairedEKF));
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
end

function simOut = reduceSimulationOutput( ...
        simOut, runIndex, runSeed, ungatedUpdateCount, outputOffset, ...
        divergencePosition, paired)
    yout = simOut.get('yout');
    if ~isa(yout, 'Simulink.SimulationData.Dataset') || ...
            numElements(yout) ~= 20 + outputOffset
        error('runOrbitalFilterMonteCarlo:UnexpectedOutputLayout', ...
            'Expected %d root outputs for the current model layout.', ...
            20 + outputOffset);
    end

    filteredPosition = getSignal(yout, 1, 3);
    filteredVelocity = getSignal(yout, 2, 3);
    updateFlag = getSignal(yout, 3, 1);
    initialized = getSignal(yout, 4, 1);
    stateCovar = getSignal(yout, 5, 36);
    innovation = getSignal(yout, 6, 3);
    innovationCovar = getSignal(yout, 7, 9);
    gain = getSignal(yout, 8, 18);
    truthPosition = getSignal(yout, 10 + outputOffset, 3);
    truthVelocity = getSignal(yout, 17 + outputOffset, 3);
    rangeOutlier = getSignal(yout, 11 + outputOffset, 1);
    azimuthOutlier = getSignal(yout, 12 + outputOffset, 1);
    elevationOutlier = getSignal(yout, 13 + outputOffset, 1);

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
        'Filter update, gain, and innovation timestamps must match.');
    gainActive = any(abs(gain.data) > 1e-12, 2);
    rejected = ~gainActive(evaluatedIndices);
    evaluationTime = gain.time(evaluatedIndices);
    evaluatedInnovation = innovation.data(evaluatedIndices,:);

    rangeTruth = sampleFlags(rangeOutlier, evaluationTime);
    azimuthTruth = sampleFlags(azimuthOutlier, evaluationTime);
    elevationTruth = sampleFlags(elevationOutlier, evaluationTime);
    % The filter accepts or rejects all three measurement channels together.
    measurementTruth = rangeTruth | azimuthTruth | elevationTruth;
    detection = detectionMetrics(measurementTruth, rejected);
    assert(isequal(initialized.time, filteredPosition.time, ...
        filteredVelocity.time, stateCovar.time, updateFlag.time, ...
        innovationCovar.time), 'Filter output timestamps must match.');
    initializedMask = logical(initialized.data(:,1));
    neesTime = stateCovar.time;
    neesMask = initializedMask & ...
        neesTime >= max(truthPosition.time(1), truthVelocity.time(1)) & ...
        neesTime <= min(truthPosition.time(end), truthVelocity.time(end));
    neesError = [filteredPosition.data(neesMask,:) - ...
        interpolateSignal(truthPosition, neesTime(neesMask)), ...
        filteredVelocity.data(neesMask,:) - ...
        interpolateSignal(truthVelocity, neesTime(neesMask))];
    nees = filterQuadraticStatistic(neesError, ...
        reshape(stateCovar.data(neesMask,:), nnz(neesMask), 6, 6));

    % The first initialized sample seeds the filter. Subsequent attempted
    % corrections contribute pre-gate NIS, including rejected measurements.
    nisMask = updateMask & initializedMask;
    nisMask(find(initializedMask, 1)) = false;
    nis = filterQuadraticStatistic(innovation.data(nisMask,:), ...
        reshape(innovationCovar.data(nisMask,:), nnz(nisMask), 3, 3));

    result = emptySummary();
    result.Run = runIndex;
    result.Seed = runSeed;
    result.Success = true;
    result.PositionRMSE_m = sqrt(mean(positionErrorNorm.^2));
    result.VelocityRMSE_mps = sqrt(mean(velocityErrorNorm.^2));
    result.MeanNEES = safeMean(nees);
    result.MeanNIS = safeMean(nis);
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
        velocityErrorNorm])) || result.MaxPositionError_m > divergencePosition;
    result.ErrorMessage = "";

    reducedOutput = struct('MonteCarloSummary', result);
    first = find(initializedMask, 1);
    if paired && ~isempty(first)
        % Compare compact fingerprints of the original logged inputs.
        % Include initialization because identical noise seeds alone are insufficient.
        digest = java.security.MessageDigest.getInstance('SHA-256');
        signals = {truthPosition, truthVelocity, updateFlag, ...
            rangeOutlier, azimuthOutlier, elevationOutlier};
        for channel = 1:3
            signals{end+1} = getSignal(yout, 13 + channel + outputOffset, 1);
            signals{end+1} = getSignal(yout, 17 + channel + outputOffset, 1);
        end
        for index = 1:numel(signals)
            appendPairData(digest, signals{index}.time);
            appendPairData(digest, signals{index}.data);
        end
        appendPairData(digest, [initialized.time(first), ...
            filteredPosition.data(first,:), filteredVelocity.data(first,:), ...
            stateCovar.data(first,:)]);
        reducedOutput.PairSignature = int8(digest.digest());
    end
    simOut = reducedOutput;
end

function appendPairData(digest, values)
    values(values == 0) = 0;  % Match positive and negative zero.
    values(isnan(values)) = NaN;
    digest.update(typecast(double(size(values)), 'int8'));
    digest.update(typecast(values(:), 'int8'));
end

function result = emptySummary()
    result = struct( ...
        'Run', NaN, ...
        'Seed', NaN, ...
        'Success', false, ...
        'PositionRMSE_m', NaN, ...
        'VelocityRMSE_mps', NaN, ...
        'MeanNEES', NaN, ...
        'MeanNIS', NaN, ...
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
    if isscalar(signal.time)
        interpolated = repmat(signal.data, numel(targetTime), 1);
        interpolated(targetTime ~= signal.time,:) = NaN;
    else
        interpolated = interp1(signal.time, signal.data, ...
            targetTime, 'linear', NaN);
    end
    if any(isnan(interpolated), 'all')
        error('runOrbitalFilterMonteCarlo:InterpolationRange', ...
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
        if isscalar(time) || values.IsTimeFirst
            data = reshape(data, numel(time), []);
        else
            order = [ndims(data), 1:(ndims(data)-1)];
            data = reshape(permute(data, order), numel(time), []);
        end
    elseif istimetable(values)
        time = seconds(values.Properties.RowTimes - ...
            values.Properties.RowTimes(1));
        data = orientSamplesByRow(values.Variables, numel(time), elementIndex);
    else
        error('runOrbitalFilterMonteCarlo:UnsupportedSignalType', ...
            'Root output %d is not a timeseries or timetable.', ...
            elementIndex);
    end

    if size(data, 2) ~= expectedWidth
        error('runOrbitalFilterMonteCarlo:WrongSignalWidth', ...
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
        error('runOrbitalFilterMonteCarlo:SampleCountMismatch', ...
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

