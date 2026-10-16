function analysis = analyzeKalmanFilterResults( ...
        resultsFolder, filePrefix, saveFigures, figureVisible, ...
        filterLabel, summaryFileName)
%ANALYZEKALMANFILTERRESULTS Plot and summarize one Kalman-filter run.
%
%   This function is designed to run from the Kalman model StopFcn after
%   saveFilterSimulationCSVs has written the state and diagnostic CSVs.

    if nargin < 1 || strlength(string(resultsFolder)) == 0
        processingFolder = fileparts(mfilename('fullpath'));
        bayesianFolder = fileparts(processingFolder);
        resultsFolder = fullfile(bayesianFolder, 'matlabSystemObjects', ...
            'KalmanFilter', 'results');
    end
    if nargin < 2 || strlength(string(filePrefix)) == 0
        filePrefix = "cartesianOrbitalKalmanFilterSystem";
    end
    if nargin < 3
        saveFigures = true;
    end
    if nargin < 4
        figureVisible = 'on';
    end
    if nargin < 5 || strlength(string(filterLabel)) == 0
        filterLabel = "Kalman";
    end
    if nargin < 6 || strlength(string(summaryFileName)) == 0
        summaryFileName = "kalman_filter_summary.csv";
    end

    resultsFolder = string(resultsFolder);
    filePrefix = string(filePrefix);
    filterLabel = string(filterLabel);
    summaryFileName = string(summaryFileName);
    validateattributes(saveFigures, {'logical'}, {'scalar'});
    figureVisible = validatestring(figureVisible, {'on', 'off'});

    processingFolder = fileparts(mfilename('fullpath'));
    bayesianFolder = fileparts(processingFolder);
    addpath(fullfile(bayesianFolder, 'matlabFunctions'));

    data = loadFilterSimulationCSVs(resultsFolder, filePrefix, false);
    diagnostics = loadDiagnostics(resultsFolder, filePrefix);
    requireMatchingTime(data.filtered.time, diagnostics.time, ...
        'filtered states', 'filter diagnostics');

    plotFolder = fullfile(resultsFolder, 'plots');
    if saveFigures && ~isfolder(plotFolder)
        mkdir(plotFolder);
    end

    [truthPosition, truthVelocity] = interpolateTruthState( ...
        data.truth.time, data.truth.position, data.truth.velocity, ...
        data.filtered.time);
    truthState = [truthPosition, truthVelocity];
    filteredState = [data.filtered.position, data.filtered.velocity];
    estimationError = filteredState - truthState;

    stateNames = ["X", "Y", "Z", "VX", "VY", "VZ"];
    stateUnits = ["m", "m", "m", "m/s", "m/s", "m/s"];
    stateGroups = {1:3, 4:6};
    groupNames = ["Position", "Velocity"];
    groupUnits = ["m", "m/s"];
    filteredHours = data.filtered.time / 3600;
    measurementHours = data.truth.time / 3600;
    updateMask = diagnostics.measUpdateBool;
    % The first flagged sample initializes the state directly, so its
    % zero-valued innovation and gain are not a correction-step diagnostic.
    firstUpdate = find(updateMask, 1, 'first');
    if ~isempty(firstUpdate)
        updateMask(firstUpdate) = false;
    end
    updateHours = diagnostics.time(updateMask) / 3600;

    stateSigma = zeros(size(filteredState));
    innovationSigma = zeros(size(filteredState));
    gainDiagonal = zeros(size(filteredState));
    for stateIndex = 1:6
        stateSigma(:,stateIndex) = sqrt(max( ...
            diagnostics.stateCovar(:,stateIndex,stateIndex), 0));
        innovationSigma(:,stateIndex) = sqrt(max( ...
            diagnostics.innovationCovar(:,stateIndex,stateIndex), 0));
        gainDiagonal(:,stateIndex) = ...
            diagnostics.gain(:,stateIndex,stateIndex);
    end

    % A rejected measurement vector has zero gain columns. Infer the
    % filter's decisions from the gain rather than from the simulated truth
    % flags so the plots show what the estimator actually accepted.
    positionRejected = updateMask & ...
        ~gainColumnsActive(diagnostics.gain, 1:3);
    velocityRejected = updateMask & ...
        ~gainColumnsActive(diagnostics.gain, 4:6);
    rejectedByGroup = {positionRejected, velocityRejected};

    normalizedEstimationError = normalizeBySigma( ...
        estimationError, stateSigma);
    normalizedInnovation = normalizeBySigma( ...
        diagnostics.innovation, innovationSigma);

    figureFiles = strings(0,1);

    % Truth, measurements, and state estimates.
    fig = newFigure('State estimates', figureVisible, [100 100 1300 900]);
    layout = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        noisyValues = [data.noisy.position, data.noisy.velocity];
        for componentIndex = 1:3
            stateIndex = indices(componentIndex);
            ax = nexttile(layout, (componentIndex-1)*2 + groupIndex);
            plot(ax, filteredHours, truthState(:,stateIndex), 'k-', ...
                'LineWidth', 1.3);
            hold(ax, 'on');
            plot(ax, data.noisy.time/3600, noisyValues(:,stateIndex), '.', ...
                'Color', [0.60 0.60 0.60], 'MarkerSize', 5);
            plot(ax, filteredHours, filteredState(:,stateIndex), '-', ...
                'Color', [0 0.4470 0.7410], 'LineWidth', 1.0);
            grid(ax, 'on');
            ylabel(ax, stateNames(stateIndex) + " (" + ...
                stateUnits(stateIndex) + ")");
            if componentIndex == 1
                title(ax, groupNames(groupIndex));
                legend(ax, {'Truth', 'Measurement', 'Estimate'}, ...
                    'Location', 'best');
            end
            if componentIndex == 3
                xlabel(ax, 'Elapsed time (hours)');
            end
        end
    end
    title(layout, "Truth, noisy measurements, and " + ...
        filterLabel + " estimates");
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "state_estimates", saveFigures, figureVisible);

    % Estimation error with component covariance bounds, matching the
    % standard error-versus-3-sigma filter diagnostic.
    fig = newFigure('Estimation error consistency', figureVisible, ...
        [100 100 1300 900]);
    layout = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        for componentIndex = 1:3
            stateIndex = indices(componentIndex);
            ax = nexttile(layout, (componentIndex-1)*2 + groupIndex);
            plot(ax, filteredHours, estimationError(:,stateIndex), '-', ...
                'Color', [0.8500 0.3250 0.0980], 'LineWidth', 0.9);
            hold(ax, 'on');
            plot(ax, filteredHours, 3*stateSigma(:,stateIndex), 'k-', ...
                'LineWidth', 1.0);
            plot(ax, filteredHours, -3*stateSigma(:,stateIndex), 'k-', ...
                'LineWidth', 1.0);
            yline(ax, 0, 'k:');
            grid(ax, 'on');
            ylabel(ax, stateNames(stateIndex) + " error (" + ...
                stateUnits(stateIndex) + ")");
            if componentIndex == 1
                title(ax, groupNames(groupIndex));
                legend(ax, {'Estimation error', '+3 sigma', '-3 sigma'}, ...
                    'Location', 'best');
            end
            if componentIndex == 3
                xlabel(ax, 'Elapsed time (hours)');
            end
        end
    end
    title(layout, 'Estimation errors and covariance bounds');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "estimation_error_3sigma", saveFigures, figureVisible);

    % Component estimation errors expressed in standard deviations.
    fig = newFigure('Normalized estimation error', figureVisible, ...
        [100 100 1300 900]);
    layout = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        for componentIndex = 1:3
            stateIndex = indices(componentIndex);
            ax = nexttile(layout, (componentIndex-1)*2 + groupIndex);
            errorLine = plot(ax, filteredHours, ...
                normalizedEstimationError(:,stateIndex), '-', ...
                'Color', [0.8500 0.3250 0.0980], 'LineWidth', 0.9);
            hold(ax, 'on');
            upperBound = yline(ax, 3, 'k-', 'LineWidth', 1.0);
            lowerBound = yline(ax, -3, 'k-', 'LineWidth', 1.0);
            yline(ax, 0, 'k:');
            grid(ax, 'on');
            ylabel(ax, stateNames(stateIndex) + ...
                " error (standard deviations)");
            if componentIndex == 1
                title(ax, groupNames(groupIndex));
                legend(ax, [errorLine, upperBound, lowerBound], ...
                    {'Normalized estimation error', '+3 sigma', ...
                    '-3 sigma'}, 'Location', 'best');
            end
            if componentIndex == 3
                xlabel(ax, 'Elapsed time (hours)');
            end
        end
    end
    title(layout, 'Estimation errors normalized by state uncertainty');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "normalized_estimation_error", saveFigures, ...
        figureVisible);

    % Innovation with innovation-covariance bounds at measurement updates.
    fig = newFigure('Innovation consistency', figureVisible, ...
        [100 100 1300 900]);
    layout = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        rejected = rejectedByGroup{groupIndex}(updateMask);
        accepted = ~rejected;
        for componentIndex = 1:3
            stateIndex = indices(componentIndex);
            ax = nexttile(layout, (componentIndex-1)*2 + groupIndex);
            innovationValues = ...
                diagnostics.innovation(updateMask,stateIndex);
            acceptedPoints = plot(ax, updateHours(accepted), ...
                innovationValues(accepted), '.', ...
                'Color', [0.8500 0.3250 0.0980], 'MarkerSize', 7);
            hold(ax, 'on');
            rejectedPoints = plot(ax, updateHours(rejected), ...
                innovationValues(rejected), 'x', ...
                'Color', [0.6350 0.0780 0.1840], ...
                'MarkerSize', 7, 'LineWidth', 1.1);
            upperBound = plot(ax, updateHours, ...
                3*innovationSigma(updateMask,stateIndex), 'k-', ...
                'LineWidth', 1.0);
            lowerBound = plot(ax, updateHours, ...
                -3*innovationSigma(updateMask,stateIndex), 'k-', ...
                'LineWidth', 1.0);
            yline(ax, 0, 'k:');
            grid(ax, 'on');
            ylabel(ax, stateNames(stateIndex) + " innovation (" + ...
                stateUnits(stateIndex) + ")");
            if componentIndex == 1
                title(ax, groupNames(groupIndex));
                legend(ax, [acceptedPoints, rejectedPoints, ...
                    upperBound, lowerBound], ...
                    {'Accepted innovation', 'Rejected innovation', ...
                    '+3 sigma', '-3 sigma'}, 'Location', 'best');
            end
            if componentIndex == 3
                xlabel(ax, 'Elapsed time (hours)');
            end
        end
    end
    title(layout, 'Innovations and innovation-covariance bounds');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "innovation_3sigma", saveFigures, figureVisible);

    % Component innovations expressed in standard deviations. Rejected
    % vectors use the same distinct marker as the dimensional plot above.
    fig = newFigure('Normalized innovation', figureVisible, ...
        [100 100 1300 900]);
    layout = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        rejected = rejectedByGroup{groupIndex}(updateMask);
        accepted = ~rejected;
        for componentIndex = 1:3
            stateIndex = indices(componentIndex);
            ax = nexttile(layout, (componentIndex-1)*2 + groupIndex);
            values = normalizedInnovation(updateMask,stateIndex);
            acceptedPoints = plot(ax, updateHours(accepted), ...
                values(accepted), '.', ...
                'Color', [0.8500 0.3250 0.0980], 'MarkerSize', 7);
            hold(ax, 'on');
            rejectedPoints = plot(ax, updateHours(rejected), ...
                values(rejected), 'x', ...
                'Color', [0.6350 0.0780 0.1840], ...
                'MarkerSize', 7, 'LineWidth', 1.1);
            upperBound = yline(ax, 3, 'k-', 'LineWidth', 1.0);
            lowerBound = yline(ax, -3, 'k-', 'LineWidth', 1.0);
            yline(ax, 0, 'k:');
            grid(ax, 'on');
            ylabel(ax, stateNames(stateIndex) + ...
                " innovation (standard deviations)");
            if componentIndex == 1
                title(ax, groupNames(groupIndex));
                legend(ax, [acceptedPoints, rejectedPoints, ...
                    upperBound, lowerBound], ...
                    {'Accepted innovation', 'Rejected innovation', ...
                    '+3 sigma', '-3 sigma'}, 'Location', 'best');
            end
            if componentIndex == 3
                xlabel(ax, 'Elapsed time (hours)');
            end
        end
    end
    title(layout, 'Innovations normalized by predicted measurement uncertainty');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "normalized_innovation", saveFigures, figureVisible);

    % Vector-error magnitudes before and after filtering.
    fig = newFigure('Error magnitudes', figureVisible, [100 100 1100 700]);
    layout = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    measurementState = [data.noisy.position, data.noisy.velocity];
    truthSamples = [data.truth.position, data.truth.velocity];
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        ax = nexttile(layout);
        semilogy(ax, measurementHours, max(rowNorm( ...
            measurementState(:,indices) - truthSamples(:,indices)), ...
            realmin), '.', 'Color', [0.55 0.55 0.55], 'MarkerSize', 6);
        hold(ax, 'on');
        semilogy(ax, filteredHours, max(rowNorm( ...
            estimationError(:,indices)), realmin), '-', ...
            'Color', [0 0.4470 0.7410], 'LineWidth', 1.0);
        grid(ax, 'on');
        ylabel(ax, groupNames(groupIndex) + " error (" + ...
            groupUnits(groupIndex) + ")");
        if groupIndex == 1
            legend(ax, {'Noisy measurement', 'Filtered estimate'}, ...
                'Location', 'best');
        end
    end
    xlabel(nexttile(layout, 2), 'Elapsed time (hours)');
    title(layout, 'Measurement and estimation error magnitudes');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "error_magnitudes", saveFigures, figureVisible);

    % Standard normalized consistency statistics.
    nees = quadraticStatistic(estimationError, diagnostics.stateCovar);
    nis = quadraticStatistic( ...
        diagnostics.innovation(updateMask,:), ...
        diagnostics.innovationCovar(updateMask,:,:));
    fig = newFigure('Normalized consistency statistics', figureVisible, ...
        [100 100 1100 700]);
    layout = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    ax = nexttile(layout);
    semilogy(ax, filteredHours, max(nees, realmin), ...
        'Color', [0 0.4470 0.7410]);
    yline(ax, 6, 'k--', 'Expected value');
    grid(ax, 'on');
    ylabel(ax, 'NEES');
    title(ax, 'Normalized estimation error squared');
    ax = nexttile(layout);
    semilogy(ax, updateHours, max(nis, realmin), '.', ...
        'Color', [0.8500 0.3250 0.0980], 'MarkerSize', 7);
    yline(ax, 6, 'k--', 'Expected value');
    grid(ax, 'on');
    ylabel(ax, 'NIS');
    xlabel(ax, 'Elapsed time (hours)');
    title(ax, 'Normalized innovation squared');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "normalized_consistency", saveFigures, figureVisible);

    % Diagonal gain histories show whether the filter gain settles.
    fig = newFigure(filterLabel + ' gain convergence', figureVisible, ...
        [100 100 1100 700]);
    layout = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        ax = nexttile(layout);
        plot(ax, updateHours, gainDiagonal(updateMask,indices), ...
            'LineWidth', 1.0);
        grid(ax, 'on');
        ylabel(ax, 'Diagonal gain');
        legend(ax, cellstr(stateNames(indices)), 'Location', 'best');
        title(ax, groupNames(groupIndex));
    end
    xlabel(nexttile(layout, 2), 'Elapsed time (hours)');
    title(layout, filterLabel + ' gain convergence at measurement updates');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "gain_convergence", saveFigures, figureVisible);

    metrics = buildMetrics(data, truthSamples, stateGroups, ...
        groupNames, groupUnits, filterLabel);
    if saveFigures
        summaryFile = fullfile(plotFolder, summaryFileName);
        writetable(metrics, summaryFile);
    else
        summaryFile = "";
    end

    analysis = struct( ...
        'resultsFolder', resultsFolder, ...
        'plotFolder', string(plotFolder), ...
        'figureFiles', figureFiles(figureFiles ~= ""), ...
        'summaryFile', string(summaryFile), ...
        'metrics', metrics, ...
        'NEES', nees, ...
        'NIS', nis, ...
        'normalizedEstimationError', normalizedEstimationError, ...
        'normalizedInnovation', normalizedInnovation, ...
        'positionRejected', positionRejected, ...
        'velocityRejected', velocityRejected);
end

function diagnostics = loadDiagnostics(folder, prefix)
    diagnostics = struct;
    flagTable = readtable(fullfile(folder, ...
        prefix + "_meas_update_bool.csv"));
    initialTable = readtable(fullfile(folder, ...
        prefix + "_has_initial_measurement.csv"));
    stateCovarTable = readtable(fullfile(folder, ...
        prefix + "_state_covariance.csv"));
    innovationTable = readtable(fullfile(folder, ...
        prefix + "_innovation.csv"));
    innovationCovarTable = readtable(fullfile(folder, ...
        prefix + "_innovation_covariance.csv"));
    gainTable = readtable(fullfile(folder, prefix + "_gain.csv"));
    residualTable = readtable(fullfile(folder, ...
        prefix + "_post_fit_residual.csv"));

    diagnostics.time = flagTable.Time_s;
    diagnostics.measUpdateBool = logical(flagTable.MeasUpdateBool);
    diagnostics.hasInitialMeasurement = ...
        logical(initialTable.HasInitialMeasurement);
    diagnostics.stateCovar = matrixFromTable(stateCovarTable, "P");
    diagnostics.innovation = stateVectorFromTable( ...
        innovationTable, "Innovation");
    diagnostics.innovationCovar = matrixFromTable( ...
        innovationCovarTable, "S");
    diagnostics.gain = matrixFromTable(gainTable, "K");
    diagnostics.postFitResidual = stateVectorFromTable( ...
        residualTable, "PostFitResidual");

    diagnosticTables = {initialTable, stateCovarTable, innovationTable, ...
        innovationCovarTable, gainTable, residualTable};
    for tableIndex = 1:numel(diagnosticTables)
        requireMatchingTime(diagnostics.time, ...
            diagnosticTables{tableIndex}.Time_s, ...
            'measurement-update flag', 'diagnostic output');
    end
end

function values = stateVectorFromTable(inputTable, prefix)
    stateNames = ["X", "Y", "Z", "VX", "VY", "VZ"];
    names = prefix + "_" + stateNames;
    values = inputTable{:, cellstr(names)};
end

function values = matrixFromTable(inputTable, prefix)
    sampleCount = height(inputTable);
    values = zeros(sampleCount, 6, 6);
    for column = 1:6
        for row = 1:6
            name = char(prefix + "_" + row + "_" + column);
            values(:,row,column) = inputTable{:,name};
        end
    end
end

function statistic = quadraticStatistic(errors, covariance)
    statistic = zeros(size(errors,1),1);
    for sampleIndex = 1:size(errors,1)
        currentError = errors(sampleIndex,:)';
        currentCovariance = squeeze(covariance(sampleIndex,:,:));
        statistic(sampleIndex) = currentError' * ...
            (currentCovariance \ currentError);
    end
end

function active = gainColumnsActive(gain, columnIndices)
    tolerance = 1e-12;
    active = reshape(any(any( ...
        abs(gain(:,:,columnIndices)) > tolerance, 2), 3), [], 1);
end

function normalized = normalizeBySigma(values, sigma)
    normalized = NaN(size(values));
    valid = isfinite(values) & isfinite(sigma) & sigma > 0;
    normalized(valid) = values(valid) ./ sigma(valid);
end

function metrics = buildMetrics(data, truthSamples, stateGroups, ...
        groupNames, groupUnits, filterLabel)
    filteredSamples = interpolateSignal(data.filtered.time, ...
        [data.filtered.position, data.filtered.velocity], data.truth.time);
    noisySamples = [data.noisy.position, data.noisy.velocity];
    stateColumn = strings(4,1);
    methodColumn = strings(4,1);
    unitColumn = strings(4,1);
    vectorRMSE = zeros(4,1);
    medianVectorError = zeros(4,1);
    maximumVectorError = zeros(4,1);
    methods = ["Noisy", filterLabel];
    row = 0;
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        errors = {noisySamples(:,indices) - truthSamples(:,indices), ...
            filteredSamples(:,indices) - truthSamples(:,indices)};
        for methodIndex = 1:2
            row = row + 1;
            norms = rowNorm(errors{methodIndex});
            stateColumn(row) = groupNames(groupIndex);
            methodColumn(row) = methods(methodIndex);
            unitColumn(row) = groupUnits(groupIndex);
            vectorRMSE(row) = sqrt(mean(norms.^2));
            medianVectorError(row) = median(norms);
            maximumVectorError(row) = max(norms);
        end
    end
    metrics = table(stateColumn, methodColumn, unitColumn, vectorRMSE, ...
        medianVectorError, maximumVectorError, ...
        'VariableNames', {'State', 'Method', 'Unit', 'VectorRMSE', ...
        'MedianVectorError', 'MaximumVectorError'});
end

function interpolated = interpolateSignal(sourceTime, sourceData, targetTime)
    if isequal(sourceTime, targetTime)
        interpolated = sourceData;
        return;
    end
    interpolated = interp1(sourceTime, sourceData, targetTime, 'linear', NaN);
    if any(isnan(interpolated), 'all')
        error('analyzeKalmanFilterResults:InterpolationRange', ...
            'A target time lies outside the available source-data range.');
    end
end

function [position, velocity] = interpolateTruthState( ...
        sourceTime, sourcePosition, sourceVelocity, targetTime)
    sourceTime = sourceTime(:);
    targetTime = targetTime(:);
    interval = interp1(sourceTime, (1:numel(sourceTime))', ...
        targetTime, 'previous');
    interval = min(interval, numel(sourceTime)-1);
    step = sourceTime(interval+1) - sourceTime(interval);
    u = (targetTime - sourceTime(interval)) ./ step;
    p0 = sourcePosition(interval,:);
    p1 = sourcePosition(interval+1,:);
    v0 = sourceVelocity(interval,:);
    v1 = sourceVelocity(interval+1,:);
    position = (2*u.^3 - 3*u.^2 + 1).*p0 + ...
        (u.^3 - 2*u.^2 + u).*(step.*v0) + ...
        (-2*u.^3 + 3*u.^2).*p1 + ...
        (u.^3 - u.^2).*(step.*v1);
    velocity = ((6*u.^2 - 6*u).*p0 + ...
        (3*u.^2 - 4*u + 1).*(step.*v0) + ...
        (-6*u.^2 + 6*u).*p1 + ...
        (3*u.^2 - 2*u).*(step.*v1)) ./ step;
end

function requireMatchingTime(firstTime, secondTime, firstName, secondName)
    if ~isequal(firstTime(:), secondTime(:))
        error('analyzeKalmanFilterResults:TimeMismatch', ...
            '%s and %s do not have identical timestamps.', ...
            firstName, secondName);
    end
end

function magnitude = rowNorm(values)
    magnitude = sqrt(sum(values.^2, 2));
end

function fig = newFigure(name, visibility, position)
    fig = figure('Name', name, 'Color', 'white', ...
        'Visible', visibility, 'Position', position);
end

function file = finishFigure(fig, folder, name, saveFigure, visibility)
    if saveFigure
        file = fullfile(folder, name + ".png");
        exportgraphics(fig, file, 'Resolution', 160);
    else
        file = "";
    end
    if strcmp(visibility, 'off')
        close(fig);
    end
end
