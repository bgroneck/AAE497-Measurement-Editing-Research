function analysis = analyzeFilterResults(saveFigures, figureVisible)
%ANALYZEFILTERRESULTS Compare saved Kalman and Parameter Flow runs.
%
%   This comparison intentionally focuses on the clearest questions:
%   accuracy relative to truth and convergence of the two filter outputs.
%   Single-run covariance and innovation diagnostics are handled by
%   analyzeKalmanFilterResults.

    if nargin < 1
        saveFigures = true;
    end
    if nargin < 2
        figureVisible = 'on';
    end
    validateattributes(saveFigures, {'logical'}, {'scalar'});
    figureVisible = validatestring(figureVisible, {'on', 'off'});

    bayesianFolder = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    processingFolder = fullfile(bayesianFolder, 'DataProcessing');
    addpath(bayesianFolder);
    setupFilteringPaths();

    kalmanFolder = fullfile(bayesianFolder, 'matlabSystemObjects', ...
        'KalmanFilter', 'results');
    parameterFlowFolder = fullfile(bayesianFolder, ...
        'matlabSystemObjects', 'ParameterFlowFilter', 'results');
    kalmanPrefix = "cartesianOrbitalKalmanFilterSystem";
    parameterFlowPrefix = "cartesianOrbitalParameterFlowFilterSystem";

    kalman = loadFilterSimulationCSVs(kalmanFolder, kalmanPrefix, false);
    % The Parameter Flow-specific saver retains the common state CSV
    % schema, so comparisons do not depend on its additional pseudo files.
    parameterFlow = loadFilterSimulationCSVs( ...
        parameterFlowFolder, parameterFlowPrefix, false);
    sourceComparison = compareSourceData(kalman, parameterFlow);

    plotFolder = fullfile(processingFolder, 'filterComparisonPlots');
    if saveFigures && ~isfolder(plotFolder)
        mkdir(plotFolder);
    end

    reference = kalman.truth;
    commonStart = max([kalman.filtered.time(1), ...
        parameterFlow.filtered.time(1), reference.time(1)]);
    commonEnd = min([kalman.filtered.time(end), ...
        parameterFlow.filtered.time(end), reference.time(end)]);
    sampleMask = reference.time >= commonStart & ...
        reference.time <= commonEnd;
    sampleTime = reference.time(sampleMask);
    truthSamples = [reference.position(sampleMask,:), ...
        reference.velocity(sampleMask,:)];
    kalmanNoisySamples = interpolateSignal(kalman.noisy.time, ...
        [kalman.noisy.position, kalman.noisy.velocity], sampleTime);
    parameterFlowNoisySamples = interpolateSignal( ...
        parameterFlow.noisy.time, ...
        [parameterFlow.noisy.position, parameterFlow.noisy.velocity], ...
        sampleTime);
    kalmanSamples = interpolateSignal(kalman.filtered.time, ...
        [kalman.filtered.position, kalman.filtered.velocity], sampleTime);
    parameterFlowSamples = interpolateSignal( ...
        parameterFlow.filtered.time, ...
        [parameterFlow.filtered.position, parameterFlow.filtered.velocity], ...
        sampleTime);

    [kalmanTruthPosition, kalmanTruthVelocity] = interpolateTruthState( ...
        reference.time, reference.position, reference.velocity, ...
        kalman.filtered.time);
    [parameterTruthPosition, parameterTruthVelocity] = ...
        interpolateTruthState(reference.time, reference.position, ...
        reference.velocity, parameterFlow.filtered.time);
    kalmanError = [kalman.filtered.position - kalmanTruthPosition, ...
        kalman.filtered.velocity - kalmanTruthVelocity];
    parameterFlowError = [ ...
        parameterFlow.filtered.position - parameterTruthPosition, ...
        parameterFlow.filtered.velocity - parameterTruthVelocity];

    stateNames = ["X", "Y", "Z", "VX", "VY", "VZ"];
    stateUnits = ["m", "m", "m", "m/s", "m/s", "m/s"];
    stateGroups = {1:3, 4:6};
    groupNames = ["Position", "Velocity"];
    groupUnits = ["m", "m/s"];
    figureFiles = strings(0,1);

    % Component errors show both filters against the same truth reference.
    fig = newFigure('Filter component errors', figureVisible, ...
        [100 100 1300 900]);
    layout = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        for componentIndex = 1:3
            stateIndex = indices(componentIndex);
            ax = nexttile(layout, (componentIndex-1)*2 + groupIndex);
            plot(ax, sampleTime/3600, kalmanNoisySamples(:,stateIndex) - ...
                truthSamples(:,stateIndex), '.', ...
                'Color', [0.55 0.65 0.75], 'MarkerSize', 5);
            hold(ax, 'on');
            plot(ax, sampleTime/3600, ...
                parameterFlowNoisySamples(:,stateIndex) - ...
                truthSamples(:,stateIndex), '.', ...
                'Color', [0.85 0.65 0.45], 'MarkerSize', 5);
            plot(ax, kalman.filtered.time/3600, ...
                kalmanError(:,stateIndex), '-', ...
                'Color', [0 0.4470 0.7410], 'LineWidth', 1.0);
            plot(ax, parameterFlow.filtered.time/3600, ...
                parameterFlowError(:,stateIndex), '-', ...
                'Color', [0.8500 0.3250 0.0980], 'LineWidth', 1.0);
            yline(ax, 0, 'k:');
            grid(ax, 'on');
            ylabel(ax, stateNames(stateIndex) + " error (" + ...
                stateUnits(stateIndex) + ")");
            if componentIndex == 1
                title(ax, groupNames(groupIndex));
                legend(ax, {'Kalman noisy', 'Parameter Flow noisy', ...
                    'Kalman', 'Parameter Flow'}, ...
                    'Location', 'best');
            end
            if componentIndex == 3
                xlabel(ax, 'Elapsed time (hours)');
            end
        end
    end
    title(layout, 'Component accuracy relative to truth');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "component_error_comparison", saveFigures, figureVisible); %#ok<AGROW>

    % Vector error magnitudes provide the clearest overall accuracy view.
    fig = newFigure('Filter accuracy comparison', figureVisible, ...
        [100 100 1100 700]);
    layout = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        ax = nexttile(layout);
        semilogy(ax, sampleTime/3600, max(rowNorm( ...
            kalmanNoisySamples(:,indices)-truthSamples(:,indices)), ...
            realmin), '.', 'Color', [0.55 0.65 0.75], 'MarkerSize', 5);
        hold(ax, 'on');
        semilogy(ax, sampleTime/3600, max(rowNorm( ...
            parameterFlowNoisySamples(:,indices) - ...
            truthSamples(:,indices)), realmin), '.', ...
            'Color', [0.85 0.65 0.45], 'MarkerSize', 5);
        semilogy(ax, kalman.filtered.time/3600, ...
            max(rowNorm(kalmanError(:,indices)), realmin), '-', ...
            'Color', [0 0.4470 0.7410], 'LineWidth', 1.0);
        semilogy(ax, parameterFlow.filtered.time/3600, ...
            max(rowNorm(parameterFlowError(:,indices)), realmin), '-', ...
            'Color', [0.8500 0.3250 0.0980], 'LineWidth', 1.0);
        grid(ax, 'on');
        ylabel(ax, groupNames(groupIndex) + " error (" + ...
            groupUnits(groupIndex) + ")");
        if groupIndex == 1
            legend(ax, {'Kalman noisy', 'Parameter Flow noisy', ...
                'Kalman', 'Parameter Flow'}, ...
                'Location', 'best');
        end
    end
    xlabel(nexttile(layout, 2), 'Elapsed time (hours)');
    title(layout, 'Error-vector magnitudes relative to truth');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "accuracy_comparison", saveFigures, figureVisible); %#ok<AGROW>

    % Put the filters on one grid and show their direct convergence.
    commonTime = parameterFlow.filtered.time( ...
        parameterFlow.filtered.time >= commonStart & ...
        parameterFlow.filtered.time <= commonEnd);
    kalmanCommon = interpolateSignal(kalman.filtered.time, ...
        [kalman.filtered.position, kalman.filtered.velocity], commonTime);
    parameterCommon = interpolateSignal(parameterFlow.filtered.time, ...
        [parameterFlow.filtered.position, parameterFlow.filtered.velocity], ...
        commonTime);
    filterDifference = parameterCommon - kalmanCommon;
    fig = newFigure('Filter convergence', figureVisible, [100 100 1100 700]);
    layout = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        ax = nexttile(layout);
        plot(ax, commonTime/3600, ...
            rowNorm(filterDifference(:,indices)), ...
            'Color', [0.4940 0.1840 0.5560], 'LineWidth', 1.0);
        yline(ax, 0, 'k:');
        grid(ax, 'on');
        ylabel(ax, groupNames(groupIndex) + " difference (" + ...
            groupUnits(groupIndex) + ")");
    end
    xlabel(nexttile(layout, 2), 'Elapsed time (hours)');
    title(layout, 'Norm of Parameter Flow minus Kalman output');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "filter_convergence", saveFigures, figureVisible); %#ok<AGROW>

    metrics = buildMetrics( ...
        kalmanNoisySamples-truthSamples, kalmanSamples-truthSamples, ...
        parameterFlowNoisySamples-truthSamples, ...
        parameterFlowSamples-truthSamples, stateGroups, groupNames, ...
        groupUnits);
    identityMetrics = buildIdentityMetrics( ...
        filterDifference, stateGroups, groupNames, groupUnits);

    % Compact RMSE bars summarize accuracy at common truth samples.
    fig = newFigure('RMSE comparison', figureVisible, [100 100 1250 650]);
    layout = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', ...
        'Padding', 'loose');
    for groupIndex = 1:2
        ax = nexttile(layout);
        subset = metrics(metrics.State == groupNames(groupIndex),:);
        bar(ax, subset.VectorRMSE);
        xticks(ax, 1:height(subset));
        xticklabels(ax, subset.Method);
        xtickangle(ax, 20);
        grid(ax, 'on');
        ylabel(ax, "Vector RMSE (" + groupUnits(groupIndex) + ")");
        title(ax, groupNames(groupIndex));
    end
    title(layout, 'Accuracy at common truth samples');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "rmse_comparison", saveFigures, figureVisible); %#ok<AGROW>

    if saveFigures
        writetable(metrics, fullfile(plotFolder, ...
            'filter_comparison_summary.csv'));
        writetable(identityMetrics, fullfile(plotFolder, ...
            'filter_identity_summary.csv'));
    end

    analysis = struct( ...
        'plotFolder', string(plotFolder), ...
        'figureFiles', figureFiles(figureFiles ~= ""), ...
        'metrics', metrics, ...
        'identityMetrics', identityMetrics, ...
        'sourceComparison', sourceComparison);
end

function result = compareSourceData(kalman, parameterFlow)
    result = struct('timeMatches', true, 'largestDifference', 0, ...
        'matches', true);
    if ~isequal(kalman.truth.time, parameterFlow.truth.time) || ...
            ~isequal(kalman.noisy.time, parameterFlow.noisy.time)
        result.timeMatches = false;
        result.matches = false;
        warning('analyzeFilterResults:SourceTimeMismatch', ...
            'The two filters do not use identical truth/noisy time grids.');
        return;
    end
    for field = ["position", "velocity"]
        result.largestDifference = max(result.largestDifference, ...
            max(abs(kalman.truth.(field) - ...
            parameterFlow.truth.(field)), [], 'all'));
        result.largestDifference = max(result.largestDifference, ...
            max(abs(kalman.noisy.(field) - ...
            parameterFlow.noisy.(field)), [], 'all'));
    end
    result.matches = result.largestDifference <= 1e-9;
    if ~result.matches
        warning('analyzeFilterResults:SourceDataMismatch', ...
            ['Truth/noisy inputs differ between filter simulations. ' ...
             'Largest absolute difference: %.12g'], result.largestDifference);
    end
end

function metrics = buildMetrics(kalmanNoisyError, kalmanError, ...
        parameterNoisyError, parameterError, stateGroups, groupNames, ...
        groupUnits)
    methods = ["Kalman noisy", "Kalman", "Parameter Flow noisy", ...
        "Parameter Flow"];
    errors = {kalmanNoisyError, kalmanError, parameterNoisyError, ...
        parameterError};
    rowCount = numel(stateGroups)*numel(methods);
    stateColumn = strings(rowCount,1);
    methodColumn = strings(rowCount,1);
    unitColumn = strings(rowCount,1);
    vectorRMSE = zeros(rowCount,1);
    medianVectorError = zeros(rowCount,1);
    maximumVectorError = zeros(rowCount,1);
    row = 0;
    for groupIndex = 1:2
        indices = stateGroups{groupIndex};
        for methodIndex = 1:numel(methods)
            row = row + 1;
            norms = rowNorm(errors{methodIndex}(:,indices));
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

function metrics = buildIdentityMetrics( ...
        difference, stateGroups, groupNames, groupUnits)
    rmsDifference = zeros(2,1);
    meanDifference = zeros(2,1);
    maximumDifference = zeros(2,1);
    for groupIndex = 1:2
        norms = rowNorm(difference(:,stateGroups{groupIndex}));
        rmsDifference(groupIndex) = sqrt(mean(norms.^2));
        meanDifference(groupIndex) = mean(norms);
        maximumDifference(groupIndex) = max(norms);
    end
    metrics = table(groupNames', groupUnits', rmsDifference, ...
        meanDifference, maximumDifference, ...
        'VariableNames', {'State', 'Unit', 'RMSDifference', ...
        'MeanDifference', 'MaximumDifference'});
end

function interpolated = interpolateSignal(sourceTime, sourceData, targetTime)
    if isequal(sourceTime, targetTime)
        interpolated = sourceData;
        return;
    end
    interpolated = interp1(sourceTime, sourceData, targetTime, 'linear', NaN);
    if any(isnan(interpolated), 'all')
        error('analyzeFilterResults:InterpolationRange', ...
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
