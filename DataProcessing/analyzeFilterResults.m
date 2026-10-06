function analysis = analyzeFilterResults(saveFigures, figureVisible)
%ANALYZEFILTERRESULTS Compare saved Kalman and Parameter Flow filter runs.
%
%   analyzeFilterResults
%   loads the CSV files produced by saveFilterSimulationCSVs for both
%   filters, removes each filter's initialization sample, opens a collection
%   of comparison figures, and saves PNG copies plus numerical summaries in
%   DataProcessing/filterComparisonPlots. Dense error curves use cubic
%   Hermite interpolation of the 60-second truth position and velocity;
%   summary accuracy metrics use only timestamps with known truth samples.
%
%   analysis = analyzeFilterResults(saveFigures, figureVisible)
%   controls whether PNGs are written and whether figures are visible.
%   figureVisible must be 'on' or 'off'. Examples:
%
%       analyzeFilterResults                % display and save plots
%       analyzeFilterResults(false)         % display plots only
%       results = analyzeFilterResults(true, 'off'); % save headlessly

    if nargin < 1
        saveFigures = true;
    end
    if nargin < 2
        figureVisible = 'on';
    end
    validateattributes(saveFigures, {'logical'}, {'scalar'});
    figureVisible = validatestring(figureVisible, {'on', 'off'});

    processingFolder = fileparts(mfilename('fullpath'));
    bayesianFolder = fileparts(processingFolder);
    functionsFolder = fullfile(bayesianFolder, 'matlabFunctions');
    addpath(functionsFolder);

    kalmanFolder = fullfile(bayesianFolder, 'matlabSystemObjects', ...
        'KalmanFilter', 'results');
    parameterFlowFolder = fullfile(bayesianFolder, ...
        'matlabSystemObjects', 'ParameterFlowFilter', 'results');

    kalmanPrefix = "cartesianOrbitalKalmanFilterSystem";
    parameterFlowPrefix = "cartesianOrbitalParameterFlowFilterSystem";

    removeFirstDataPoint = true;
    kalman = loadFilterSimulationCSVs( ...
        kalmanFolder, kalmanPrefix, removeFirstDataPoint);
    parameterFlow = loadFilterSimulationCSVs( ...
        parameterFlowFolder, parameterFlowPrefix, removeFirstDataPoint);

    plotFolder = fullfile(processingFolder, 'filterComparisonPlots');
    if saveFigures && ~isfolder(plotFolder)
        mkdir(plotFolder);
    end

    % The two simulations use the same deterministic truth and noise. Use
    % Parameter Flow's truth as the reference after checking consistency.
    compareSourceData(kalman, parameterFlow);
    reference = parameterFlow.truth;

    stateNames = ["Position", "Velocity"];
    stateFields = ["position", "velocity"];
    units = ["m", "m/s"];
    axisNames = ["X", "Y", "Z"];

    dense = struct;
    sampled = struct;
    comparisonStart = max([kalman.filtered.time(1), ...
        parameterFlow.filtered.time(1), reference.time(1)]);
    comparisonEnd = min([kalman.filtered.time(end), ...
        parameterFlow.filtered.time(end), reference.time(end)]);
    sampleMask = reference.time >= comparisonStart & ...
        reference.time <= comparisonEnd;
    sampleTime = reference.time(sampleMask);
    if isempty(sampleTime)
        error('analyzeFilterResults:NoCommonTime', ...
            'The saved CSV files have no common comparison interval.');
    end

    % Truth is saved every 60 seconds, but filter estimates are saved every
    % second. Reconstruct the intervening truth with cubic Hermite segments
    % constrained by BOTH the known position and velocity at each endpoint.
    % Interpolating the two channels independently can produce a position
    % curve whose derivative disagrees with the supplied truth velocity.
    [kalmanTruthPosition, kalmanTruthVelocity] = interpolateTruthState( ...
        reference.time, reference.position, reference.velocity, ...
        kalman.filtered.time);
    [parameterFlowTruthPosition, parameterFlowTruthVelocity] = ...
        interpolateTruthState(reference.time, reference.position, ...
        reference.velocity, parameterFlow.filtered.time);
    dense.position.kalmanTruth = kalmanTruthPosition;
    dense.position.parameterFlowTruth = parameterFlowTruthPosition;
    dense.velocity.kalmanTruth = kalmanTruthVelocity;
    dense.velocity.parameterFlowTruth = parameterFlowTruthVelocity;
    linearTruthPosition = interp1(reference.time, reference.position, ...
        parameterFlow.filtered.time, 'linear');
    linearDifference = rowNorm(linearTruthPosition - ...
        dense.position.parameterFlowTruth);

    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        truthValues = reference.(field);
        sampledTruthValues = truthValues(sampleMask,:);

        dense.(field).kalmanError = kalman.filtered.(field) - ...
            dense.(field).kalmanTruth;
        dense.(field).parameterFlowError = ...
            parameterFlow.filtered.(field) - ...
            dense.(field).parameterFlowTruth;

        sampled.(field).truth = sampledTruthValues;
        sampled.(field).noisy = interpolateSignal( ...
            parameterFlow.noisy.time, parameterFlow.noisy.(field), ...
            sampleTime);
        sampled.(field).kalman = interpolateSignal( ...
            kalman.filtered.time, kalman.filtered.(field), sampleTime);
        sampled.(field).parameterFlow = interpolateSignal( ...
            parameterFlow.filtered.time, ...
            parameterFlow.filtered.(field), sampleTime);
        sampled.(field).noisyError = sampled.(field).noisy - ...
            sampledTruthValues;
        sampled.(field).kalmanError = sampled.(field).kalman - ...
            sampledTruthValues;
        sampled.(field).parameterFlowError = ...
            sampled.(field).parameterFlow - sampledTruthValues;
    end

    figureFiles = strings(0, 1);
    sampleHours = sampleTime / 3600;
    kalmanHours = kalman.filtered.time / 3600;
    parameterFlowHours = parameterFlow.filtered.time / 3600;

    % Each state component before noise, after noise, and
    % after each filter.
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        fig = newFigure(stateNames(stateIndex) + " states", figureVisible);
        layout = tiledlayout(fig, 3, 1, 'TileSpacing', 'compact', ...
            'Padding', 'compact');
        for axisIndex = 1:3
            ax = nexttile(layout);
            plot(ax, parameterFlowHours, ...
                dense.(field).parameterFlowTruth(:, axisIndex), ...
                'k-', 'LineWidth', 1.5);
            hold(ax, 'on');
            plot(ax, parameterFlow.noisy.time/3600, ...
                parameterFlow.noisy.(field)(:, axisIndex), '.', ...
                'Color', [0.55 0.55 0.55], 'MarkerSize', 5);
            plot(ax, kalmanHours, kalman.filtered.(field)(:, axisIndex), ...
                '-', 'Color', [0 0.4470 0.7410], 'LineWidth', 1.0);
            plot(ax, parameterFlowHours, ...
                parameterFlow.filtered.(field)(:, axisIndex), '-', ...
                'Color', [0.8500 0.3250 0.0980], 'LineWidth', 1.0);
            grid(ax, 'on');
            ylabel(ax, axisNames(axisIndex) + " (" + units(stateIndex) + ")");
            if axisIndex == 1
                legend(ax, {'Truth (Hermite between samples)', ...
                    'Noisy measurement', 'Kalman', ...
                    'Parameter Flow'}, 'Location', 'best');
            end
        end
        xlabel(nexttile(layout, 3), 'Elapsed time (hours)');
        title(layout, stateNames(stateIndex) + ...
            ": truth, noisy, and filtered outputs");
        figureFiles(end+1) = finishFigure(fig, plotFolder, ...
            lower(stateNames(stateIndex)) + "_states", saveFigures); %#ok<AGROW>
    end

    % Signed component errors before and after filtering.
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        fig = newFigure(stateNames(stateIndex) + " component errors", ...
            figureVisible);
        layout = tiledlayout(fig, 3, 1, 'TileSpacing', 'compact', ...
            'Padding', 'compact');
        for axisIndex = 1:3
            ax = nexttile(layout);
            plot(ax, sampleHours, ...
                sampled.(field).noisyError(:, axisIndex), '.', ...
                'Color', [0.55 0.55 0.55], 'MarkerSize', 5);
            hold(ax, 'on');
            plot(ax, kalmanHours, ...
                dense.(field).kalmanError(:, axisIndex), '-', ...
                'Color', [0 0.4470 0.7410], 'LineWidth', 1.0);
            plot(ax, parameterFlowHours, ...
                dense.(field).parameterFlowError(:, axisIndex), '-', ...
                'Color', [0.8500 0.3250 0.0980], 'LineWidth', 1.0);
            yline(ax, 0, 'k:');
            grid(ax, 'on');
            ylabel(ax, axisNames(axisIndex) + " error (" + ...
                units(stateIndex) + ")");
            if axisIndex == 1
                legend(ax, {'Before filtering', 'Kalman', ...
                    'Parameter Flow'}, 'Location', 'best');
            end
        end
        xlabel(nexttile(layout, 3), 'Elapsed time (hours)');
        title(layout, stateNames(stateIndex) + " error by component");
        figureFiles(end+1) = finishFigure(fig, plotFolder, ...
            lower(stateNames(stateIndex)) + "_component_errors", ...
            saveFigures); %#ok<AGROW>
    end

    % Euclidean error magnitude for position and velocity.
    fig = newFigure("Error magnitudes", figureVisible);
    layout = tiledlayout(fig, numel(stateFields), 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        ax = nexttile(layout);
        semilogy(ax, sampleHours, rowNorm(sampled.(field).noisyError), '.', ...
            'Color', [0.55 0.55 0.55], 'MarkerSize', 5);
        hold(ax, 'on');
        semilogy(ax, kalmanHours, rowNorm(dense.(field).kalmanError), ...
            '-', 'Color', [0 0.4470 0.7410], 'LineWidth', 1.0);
        semilogy(ax, parameterFlowHours, ...
            rowNorm(dense.(field).parameterFlowError), '-', ...
            'Color', [0.8500 0.3250 0.0980], 'LineWidth', 1.0);
        grid(ax, 'on');
        ylabel(ax, stateNames(stateIndex) + " error (" + ...
            units(stateIndex) + ")");
        if stateIndex == 1
            legend(ax, {'Before filtering', 'Kalman', 'Parameter Flow'}, ...
                'Location', 'best');
        end
    end
    xlabel(nexttile(layout, numel(stateFields)), 'Elapsed time (hours)');
    title(layout, 'Error-vector magnitudes');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "error_magnitudes", saveFigures);

    % Separate the genuine between-measurement drift from the visual bias
    % that a straight-line truth chord would introduce.
    phaseSeconds = (0:59)';
    phaseKalmanRMSE = zeros(size(phaseSeconds));
    phaseParameterFlowRMSE = zeros(size(phaseSeconds));
    phaseLinearBiasRMSE = zeros(size(phaseSeconds));
    for phaseIndex = 1:numel(phaseSeconds)
        phase = phaseSeconds(phaseIndex);
        kalmanMask = mod(kalman.filtered.time, 60) == phase;
        parameterFlowMask = mod(parameterFlow.filtered.time, 60) == phase;
        phaseKalmanRMSE(phaseIndex) = sqrt(mean( ...
            rowNorm(dense.position.kalmanError(kalmanMask,:)).^2));
        phaseParameterFlowRMSE(phaseIndex) = sqrt(mean( ...
            rowNorm(dense.position.parameterFlowError( ...
                parameterFlowMask,:)).^2));
        phaseLinearBiasRMSE(phaseIndex) = sqrt(mean( ...
            linearDifference(parameterFlowMask).^2));
    end
    fig = newFigure("Position error by measurement phase", figureVisible);
    layout = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    ax = nexttile(layout);
    plot(ax, phaseSeconds, phaseKalmanRMSE, '-', ...
        'Color', [0 0.4470 0.7410], 'LineWidth', 1.5);
    hold(ax, 'on');
    plot(ax, phaseSeconds, phaseParameterFlowRMSE, '-', ...
        'Color', [0.8500 0.3250 0.0980], 'LineWidth', 1.5);
    yline(ax, sqrt(mean(rowNorm(sampled.position.noisyError).^2)), ...
        'k:', 'Noisy position at measurement times');
    grid(ax, 'on');
    ylabel(ax, 'Position vector RMSE (m)');
    legend(ax, {'Kalman', 'Parameter Flow', 'Noisy measurement'}, ...
        'Location', 'best');
    title(ax, 'Filter error against position/velocity-interpolated truth');
    ax = nexttile(layout);
    plot(ax, phaseSeconds, phaseLinearBiasRMSE, 'k-', 'LineWidth', 1.5);
    grid(ax, 'on');
    xlabel(ax, 'Seconds since last measurement');
    ylabel(ax, 'Truth-chord difference (m)');
    title(ax, 'Apparent error from using straight-line truth interpolation');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "position_error_by_measurement_phase", saveFigures);

    % Put both filtered outputs on one common dense grid for direct identity
    % checks. The initialization sample was removed while loading.
    commonStart = max(kalman.filtered.time(1), ...
        parameterFlow.filtered.time(1));
    commonEnd = min(kalman.filtered.time(end), ...
        parameterFlow.filtered.time(end));
    commonMask = parameterFlow.filtered.time >= commonStart & ...
        parameterFlow.filtered.time <= commonEnd;
    commonTime = parameterFlow.filtered.time(commonMask);
    commonHours = commonTime / 3600;
    identity = struct;
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        identity.(field).kalman = interpolateSignal( ...
            kalman.filtered.time, kalman.filtered.(field), commonTime);
        identity.(field).parameterFlow = ...
            parameterFlow.filtered.(field)(commonMask,:);
        identity.(field).difference = ...
            identity.(field).parameterFlow - identity.(field).kalman;
    end

    % Direct Parameter Flow minus Kalman comparisons.
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        difference = identity.(field).difference;
        fig = newFigure(stateNames(stateIndex) + ...
            " filter differences", figureVisible);
        layout = tiledlayout(fig, 4, 1, 'TileSpacing', 'compact', ...
            'Padding', 'compact');
        for axisIndex = 1:3
            ax = nexttile(layout);
            plot(ax, commonHours, difference(:, axisIndex), ...
                'Color', [0.4940 0.1840 0.5560]);
            yline(ax, 0, 'k:');
            grid(ax, 'on');
            ylabel(ax, axisNames(axisIndex) + " (" + units(stateIndex) + ")");
        end
        ax = nexttile(layout);
        semilogy(ax, commonHours, rowNorm(difference), ...
            'Color', [0.4940 0.1840 0.5560]);
        grid(ax, 'on');
        ylabel(ax, "Norm (" + units(stateIndex) + ")");
        xlabel(ax, 'Elapsed time (hours)');
        title(layout, "Parameter Flow minus Kalman: " + ...
            lower(stateNames(stateIndex)));
        figureFiles(end+1) = finishFigure(fig, plotFolder, ...
            lower(stateNames(stateIndex)) + "_filter_difference", ...
            saveFigures); %#ok<AGROW>
    end

    % Calculate fair metrics on the common 60-second measurement grid.
    metrics = buildMetrics(sampled, stateNames, stateFields, units);
    identityMetrics = buildIdentityMetrics( ...
        identity, stateNames, stateFields, units, axisNames);
    if saveFigures
        writetable(metrics, fullfile(plotFolder, ...
            'filter_comparison_summary.csv'));
        writetable(identityMetrics, fullfile(plotFolder, ...
            'filter_identity_summary.csv'));
    end

    % Component and vector RMSE bars.
    fig = newFigure("RMSE comparison", figureVisible);
    layout = tiledlayout(fig, 1, numel(stateFields), 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    methods = ["Noisy", "Kalman", "Parameter Flow"];
    for stateIndex = 1:numel(stateFields)
        ax = nexttile(layout);
        subset = metrics(metrics.State == stateNames(stateIndex), :);
        values = [subset.RMSE_X, subset.RMSE_Y, subset.RMSE_Z, ...
            subset.VectorRMSE];
        bar(ax, values);
        grid(ax, 'on');
        xticks(ax, 1:3);
        xticklabels(ax, methods);
        ylabel(ax, "RMSE (" + units(stateIndex) + ")");
        title(ax, stateNames(stateIndex));
        if stateIndex == 1
            legend(ax, {'X', 'Y', 'Z', 'Vector'}, 'Location', 'best');
        end
    end
    title(layout, 'RMSE at common 60-second samples');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "rmse_comparison", saveFigures);

    % Distributions of vector-error magnitude.
    fig = newFigure("Error distributions", figureVisible);
    layout = tiledlayout(fig, 1, numel(stateFields), 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        ax = nexttile(layout);
        histogram(ax, rowNorm(sampled.(field).noisyError), 50, ...
            'Normalization', 'probability', 'DisplayStyle', 'stairs', ...
            'LineWidth', 1.4, 'EdgeColor', [0.35 0.35 0.35]);
        hold(ax, 'on');
        histogram(ax, rowNorm(sampled.(field).kalmanError), 50, ...
            'Normalization', 'probability', 'DisplayStyle', 'stairs', ...
            'LineWidth', 1.4, 'EdgeColor', [0 0.4470 0.7410]);
        histogram(ax, rowNorm(sampled.(field).parameterFlowError), 50, ...
            'Normalization', 'probability', 'DisplayStyle', 'stairs', ...
            'LineWidth', 1.4, 'EdgeColor', [0.8500 0.3250 0.0980]);
        grid(ax, 'on');
        xlabel(ax, "Error magnitude (" + units(stateIndex) + ")");
        ylabel(ax, 'Probability');
        title(ax, stateNames(stateIndex));
        if stateIndex == 1
            legend(ax, {'Before filtering', 'Kalman', ...
                'Parameter Flow'}, 'Location', 'best');
        end
    end
    title(layout, 'Error-magnitude distributions');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "error_distributions", saveFigures);

    % Figure 13: 3-D orbit position comparison.
    fig = newFigure("3-D position comparison", figureVisible);
    ax = axes(fig);
    plot3(ax, dense.position.parameterFlowTruth(:,1)/1000, ...
        dense.position.parameterFlowTruth(:,2)/1000, ...
        dense.position.parameterFlowTruth(:,3)/1000, ...
        'k-', 'LineWidth', 1.8);
    hold(ax, 'on');
    plot3(ax, parameterFlow.noisy.position(:,1)/1000, ...
        parameterFlow.noisy.position(:,2)/1000, ...
        parameterFlow.noisy.position(:,3)/1000, '.', ...
        'Color', [0.55 0.55 0.55], 'MarkerSize', 4);
    plot3(ax, kalman.filtered.position(:,1)/1000, ...
        kalman.filtered.position(:,2)/1000, ...
        kalman.filtered.position(:,3)/1000, '-', ...
        'Color', [0 0.4470 0.7410]);
    plot3(ax, parameterFlow.filtered.position(:,1)/1000, ...
        parameterFlow.filtered.position(:,2)/1000, ...
        parameterFlow.filtered.position(:,3)/1000, '-', ...
        'Color', [0.8500 0.3250 0.0980]);
    axis(ax, 'equal');
    grid(ax, 'on');
    xlabel(ax, 'X (km)'); ylabel(ax, 'Y (km)'); zlabel(ax, 'Z (km)');
    title(ax, 'Three-dimensional position trajectory');
    legend(ax, {'Truth (Hermite between samples)', ...
        'Noisy measurement', 'Kalman', ...
        'Parameter Flow'}, 'Location', 'best');
    view(ax, 3);
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "position_3d", saveFigures);

    % Figure 14: 3-D position-error trajectories on the common grid.
    fig = newFigure("3-D position errors", figureVisible);
    ax = axes(fig);
    plot3(ax, sampled.position.noisyError(:,1), ...
        sampled.position.noisyError(:,2), ...
        sampled.position.noisyError(:,3), '.', ...
        'Color', [0.55 0.55 0.55], 'MarkerSize', 5);
    hold(ax, 'on');
    plot3(ax, sampled.position.kalmanError(:,1), ...
        sampled.position.kalmanError(:,2), ...
        sampled.position.kalmanError(:,3), '-', ...
        'Color', [0 0.4470 0.7410]);
    plot3(ax, sampled.position.parameterFlowError(:,1), ...
        sampled.position.parameterFlowError(:,2), ...
        sampled.position.parameterFlowError(:,3), '-', ...
        'Color', [0.8500 0.3250 0.0980]);
    axis(ax, 'equal');
    grid(ax, 'on');
    xlabel(ax, 'X error (m)');
    ylabel(ax, 'Y error (m)');
    zlabel(ax, 'Z error (m)');
    title(ax, 'Three-dimensional position-error trajectory');
    legend(ax, {'Before filtering', 'Kalman', 'Parameter Flow'}, ...
        'Location', 'best');
    view(ax, 3);
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "position_error_3d", saveFigures);

    % Filtering improvement relative to the noisy measurements.
    fig = newFigure("Filtering improvement", figureVisible);
    layout = tiledlayout(fig, 1, numel(stateFields), 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        noisyNorm = rowNorm(sampled.(field).noisyError);
        floorValue = max(eps(max(noisyNorm)), realmin);
        ax = nexttile(layout);
        plot(ax, sampleHours, 20*log10(max(noisyNorm, floorValue) ./ ...
            max(rowNorm(sampled.(field).kalmanError), floorValue)), ...
            'Color', [0 0.4470 0.7410]);
        hold(ax, 'on');
        plot(ax, sampleHours, 20*log10(max(noisyNorm, floorValue) ./ ...
            max(rowNorm(sampled.(field).parameterFlowError), floorValue)), ...
            'Color', [0.8500 0.3250 0.0980]);
        yline(ax, 0, 'k:');
        grid(ax, 'on');
        xlabel(ax, 'Elapsed time (hours)');
        ylabel(ax, 'Error reduction (dB)');
        title(ax, stateNames(stateIndex));
        if stateIndex == 1
            legend(ax, {'Kalman', 'Parameter Flow'}, 'Location', 'best');
        end
    end
    title(layout, 'Improvement over unfiltered measurements');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "filtering_improvement", saveFigures);

    % Close overlay of both filters during the first 30 minutes
    % after the removed initialization sample.
    zoomEnd = min(commonTime(1) + 30*60, commonTime(end));
    zoomMask = commonTime <= zoomEnd;
    fig = newFigure("Filter identity overlays", figureVisible);
    layout = tiledlayout(fig, numel(stateFields), 3, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        for axisIndex = 1:3
            ax = nexttile(layout);
            plot(ax, commonTime(zoomMask)/60, ...
                identity.(field).kalman(zoomMask,axisIndex), '-', ...
                'Color', [0 0.4470 0.7410], 'LineWidth', 1.5);
            hold(ax, 'on');
            plot(ax, commonTime(zoomMask)/60, ...
                identity.(field).parameterFlow(zoomMask,axisIndex), '--', ...
                'Color', [0.8500 0.3250 0.0980], 'LineWidth', 1.2);
            grid(ax, 'on');
            title(ax, stateNames(stateIndex) + " " + axisNames(axisIndex));
            ylabel(ax, units(stateIndex));
            if stateIndex == numel(stateFields)
                xlabel(ax, 'Elapsed time (minutes)');
            end
            if stateIndex == 1 && axisIndex == 1
                legend(ax, {'Kalman', 'Parameter Flow'}, ...
                    'Location', 'best');
            end
        end
    end
    title(layout, 'Filter-output overlays: first 30 minutes after initialization');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "filter_identity_overlays", saveFigures);

    % One-to-one scatter. Identical filters lie on the dashed
    % diagonal in every component.
    pointCount = min(numel(commonTime), 5000);
    scatterIndices = unique(round(linspace(1, numel(commonTime), pointCount)));
    fig = newFigure("Filter identity scatter", figureVisible);
    layout = tiledlayout(fig, numel(stateFields), 3, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        for axisIndex = 1:3
            ax = nexttile(layout);
            x = identity.(field).kalman(scatterIndices,axisIndex);
            y = identity.(field).parameterFlow(scatterIndices,axisIndex);
            plot(ax, x, y, '.', 'Color', [0.4940 0.1840 0.5560], ...
                'MarkerSize', 4);
            hold(ax, 'on');
            limits = [min([x; y]), max([x; y])];
            if limits(1) == limits(2)
                padding = max(1, abs(limits(1))) * 1e-9;
                limits = limits + [-padding, padding];
            end
            plot(ax, limits, limits, 'k--', 'LineWidth', 1.0);
            xlim(ax, limits); ylim(ax, limits);
            axis(ax, 'square');
            grid(ax, 'on');
            title(ax, stateNames(stateIndex) + " " + axisNames(axisIndex));
            xlabel(ax, 'Kalman');
            ylabel(ax, 'Parameter Flow');
        end
    end
    title(layout, 'Parameter Flow versus Kalman outputs');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "filter_identity_scatter", saveFigures);

    % Component-wise distributions of the direct differences.
    fig = newFigure("Filter difference distributions", figureVisible);
    layout = tiledlayout(fig, numel(stateFields), 3, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        for axisIndex = 1:3
            ax = nexttile(layout);
            histogram(ax, identity.(field).difference(:,axisIndex), 80, ...
                'Normalization', 'probability', ...
                'FaceColor', [0.4940 0.1840 0.5560], ...
                'EdgeColor', 'none');
            xline(ax, 0, 'k--');
            grid(ax, 'on');
            title(ax, stateNames(stateIndex) + " " + axisNames(axisIndex));
            xlabel(ax, "PF - KF (" + units(stateIndex) + ")");
            ylabel(ax, 'Probability');
        end
    end
    title(layout, 'Distributions of Parameter Flow minus Kalman');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "filter_difference_distributions", saveFigures);

    % RMS and maximum absolute filter-to-filter differences.
    fig = newFigure("Filter difference statistics", figureVisible);
    layout = tiledlayout(fig, 1, numel(stateFields), 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        ax = nexttile(layout);
        subset = identityMetrics( ...
            identityMetrics.State == stateNames(stateIndex) & ...
            identityMetrics.Axis ~= "Vector", :);
        values = max([subset.RMSDifference, ...
            subset.MaximumAbsoluteDifference], realmin);
        bar(ax, values);
        set(ax, 'YScale', 'log');
        grid(ax, 'on');
        xticks(ax, 1:3);
        xticklabels(ax, axisNames);
        ylabel(ax, "Difference (" + units(stateIndex) + ")");
        title(ax, stateNames(stateIndex));
        if stateIndex == 1
            legend(ax, {'RMS', 'Maximum absolute'}, 'Location', 'best');
        end
    end
    title(layout, 'Direct filter-to-filter difference statistics');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "filter_difference_statistics", saveFigures);

    % Difference magnitude normalized by Kalman output magnitude.
    fig = newFigure("Relative filter differences", figureVisible);
    layout = tiledlayout(fig, numel(stateFields), 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        denominator = max(rowNorm(identity.(field).kalman), realmin);
        relativeDifference = rowNorm(identity.(field).difference) ./ ...
            denominator;
        ax = nexttile(layout);
        semilogy(ax, commonHours, max(relativeDifference, realmin), ...
            'Color', [0.4940 0.1840 0.5560]);
        grid(ax, 'on');
        ylabel(ax, stateNames(stateIndex));
        if stateIndex == numel(stateFields)
            xlabel(ax, 'Elapsed time (hours)');
        end
    end
    title(layout, 'Relative norm of Parameter Flow minus Kalman');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "filter_relative_difference", saveFigures);

    % Differences at every dense sample and specifically at the
    % common 60-second measurement times.
    measurementMask = ismember(commonTime, sampleTime);
    fig = newFigure("Filter differences at measurement times", ...
        figureVisible);
    layout = tiledlayout(fig, numel(stateFields), 1, 'TileSpacing', 'compact', ...
        'Padding', 'compact');
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        differenceNorm = rowNorm(identity.(field).difference);
        ax = nexttile(layout);
        semilogy(ax, commonHours, max(differenceNorm, realmin), '-', ...
            'Color', [0.65 0.65 0.65]);
        hold(ax, 'on');
        semilogy(ax, commonHours(measurementMask), ...
            max(differenceNorm(measurementMask), realmin), '.', ...
            'Color', [0.4940 0.1840 0.5560], 'MarkerSize', 8);
        grid(ax, 'on');
        ylabel(ax, "Difference (" + units(stateIndex) + ")");
        if stateIndex == 1
            legend(ax, {'All samples', 'Measurement times'}, ...
                'Location', 'best');
        end
        if stateIndex == numel(stateFields)
            xlabel(ax, 'Elapsed time (hours)');
        end
    end
    title(layout, 'Filter difference norms at measurement times');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "filter_difference_measurement_times", saveFigures);

    % The Kalman model retains the J2 acceleration calculated from noisy
    % position as an input, although acceleration is not a filter state.
    if ~isempty(kalman.noisy.acceleration)
        fig = newFigure("Kalman acceleration input", figureVisible);
        layout = tiledlayout(fig, 3, 1, 'TileSpacing', 'compact', ...
            'Padding', 'compact');
        for axisIndex = 1:3
            ax = nexttile(layout);
            plot(ax, kalman.noisy.time/3600, ...
                kalman.noisy.acceleration(:,axisIndex), ...
                'Color', [0.4940 0.1840 0.5560]);
            grid(ax, 'on');
            ylabel(ax, axisNames(axisIndex) + " (m/s^2)");
        end
        xlabel(nexttile(layout, 3), 'Elapsed time (hours)');
        title(layout, 'Kalman J2 acceleration from noisy position');
        figureFiles(end+1) = finishFigure(fig, plotFolder, ...
            "kalman_acceleration_input", saveFigures);
    end

    analysis = struct;
    analysis.metrics = metrics;
    analysis.identityMetrics = identityMetrics;
    analysis.figureFiles = figureFiles(figureFiles ~= "");
    analysis.plotFolder = string(plotFolder);
    analysis.denseTruthMethod = "cubic Hermite using truth position and velocity";
    analysis.linearTruthInterpolationDifference = struct( ...
        'VectorRMSE_m', sqrt(mean(linearDifference.^2)), ...
        'Maximum_m', max(linearDifference));
    previousSplinePosition = interpolateSignal( ...
        reference.time, reference.position, parameterFlow.filtered.time);
    splineDifference = rowNorm(previousSplinePosition - ...
        dense.position.parameterFlowTruth);
    analysis.previousSplineTruthInterpolationDifference = struct( ...
        'VectorRMSE_m', sqrt(mean(splineDifference.^2)), ...
        'Maximum_m', max(splineDifference));

    disp(metrics);
    disp(identityMetrics);
    if saveFigures
        fprintf('Saved %d figures and the summary CSVs to:\n%s\n', ...
            numel(analysis.figureFiles), plotFolder);
    end
end

function compareSourceData(kalman, parameterFlow)
    fields = ["position", "velocity"];
    if ~isequal(kalman.truth.time, parameterFlow.truth.time) || ...
            ~isequal(kalman.noisy.time, parameterFlow.noisy.time)
        warning('analyzeFilterResults:SourceTimeMismatch', ...
            'The two filters do not use identical truth/noisy time grids.');
        return;
    end

    largestDifference = 0;
    for field = fields
        largestDifference = max(largestDifference, ...
            max(abs(kalman.truth.(field) - ...
            parameterFlow.truth.(field)), [], 'all'));
        largestDifference = max(largestDifference, ...
            max(abs(kalman.noisy.(field) - ...
            parameterFlow.noisy.(field)), [], 'all'));
    end
    if largestDifference > 1e-9
        warning('analyzeFilterResults:SourceDataMismatch', ...
            ['Truth/noisy inputs differ between filter simulations. ' ...
             'Largest absolute difference: %.12g'], largestDifference);
    end
end

function interpolated = interpolateSignal(sourceTime, sourceData, targetTime)
    if isequal(sourceTime, targetTime)
        interpolated = sourceData;
        return;
    end
    interpolated = interp1(sourceTime, sourceData, targetTime, 'spline', NaN);
    if any(isnan(interpolated), 'all')
        error('analyzeFilterResults:InterpolationRange', ...
            'A target time lies outside the available source-data range.');
    end
end

function [position, velocity] = interpolateTruthState( ...
        sourceTime, sourcePosition, sourceVelocity, targetTime)
    % Piecewise cubic position with an analytic, consistent velocity.
    % These are estimates between truth samples, not new truth samples.
    sourceTime = sourceTime(:);
    targetTime = targetTime(:);
    if numel(sourceTime) < 2 || any(diff(sourceTime) <= 0) || ...
            any(targetTime < sourceTime(1) | targetTime > sourceTime(end))
        error('analyzeFilterResults:TruthInterpolationRange', ...
            'Truth times must increase and cover every filter timestamp.');
    end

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

function metrics = buildMetrics(sampled, stateNames, stateFields, units)
    rowCount = numel(stateFields) * 3;
    stateColumn = strings(rowCount,1);
    methodColumn = strings(rowCount,1);
    unitColumn = strings(rowCount,1);
    rmse = zeros(rowCount,3);
    vectorRMSE = zeros(rowCount,1);
    medianNorm = zeros(rowCount,1);
    maximumNorm = zeros(rowCount,1);
    methods = ["Noisy", "Kalman", "Parameter Flow"];
    errorFields = ["noisyError", "kalmanError", "parameterFlowError"];
    row = 0;
    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        for methodIndex = 1:3
            row = row + 1;
            errors = sampled.(field).(errorFields(methodIndex));
            norms = rowNorm(errors);
            stateColumn(row) = stateNames(stateIndex);
            methodColumn(row) = methods(methodIndex);
            unitColumn(row) = units(stateIndex);
            rmse(row,:) = sqrt(mean(errors.^2, 1));
            vectorRMSE(row) = sqrt(mean(norms.^2));
            medianNorm(row) = median(norms);
            maximumNorm(row) = max(norms);
        end
    end
    metrics = table(stateColumn, methodColumn, unitColumn, ...
        rmse(:,1), rmse(:,2), rmse(:,3), vectorRMSE, medianNorm, ...
        maximumNorm, 'VariableNames', {'State', 'Method', 'Unit', ...
        'RMSE_X', 'RMSE_Y', 'RMSE_Z', 'VectorRMSE', ...
        'MedianVectorError', 'MaximumVectorError'});
end

function metrics = buildIdentityMetrics( ...
        identity, stateNames, stateFields, units, axisNames)
    rowCount = numel(stateFields) * 4;
    stateColumn = strings(rowCount,1);
    axisColumn = strings(rowCount,1);
    unitColumn = strings(rowCount,1);
    rmsDifference = zeros(rowCount,1);
    meanAbsoluteDifference = zeros(rowCount,1);
    maximumAbsoluteDifference = zeros(rowCount,1);
    relativeRMSDifference = zeros(rowCount,1);
    correlation = zeros(rowCount,1);
    row = 0;

    for stateIndex = 1:numel(stateFields)
        field = stateFields(stateIndex);
        kalman = identity.(field).kalman;
        parameterFlow = identity.(field).parameterFlow;
        difference = identity.(field).difference;

        for axisIndex = 1:3
            row = row + 1;
            componentDifference = difference(:,axisIndex);
            referenceComponent = kalman(:,axisIndex);
            comparedComponent = parameterFlow(:,axisIndex);
            stateColumn(row) = stateNames(stateIndex);
            axisColumn(row) = axisNames(axisIndex);
            unitColumn(row) = units(stateIndex);
            rmsDifference(row) = sqrt(mean(componentDifference.^2));
            meanAbsoluteDifference(row) = mean(abs(componentDifference));
            maximumAbsoluteDifference(row) = ...
                max(abs(componentDifference));
            referenceRMS = sqrt(mean(referenceComponent.^2));
            relativeRMSDifference(row) = rmsDifference(row) / ...
                max(referenceRMS, realmin);
            correlation(row) = correlationCoefficient( ...
                referenceComponent, comparedComponent);
        end

        row = row + 1;
        differenceNorm = rowNorm(difference);
        kalmanNorm = rowNorm(kalman);
        parameterFlowNorm = rowNorm(parameterFlow);
        stateColumn(row) = stateNames(stateIndex);
        axisColumn(row) = "Vector";
        unitColumn(row) = units(stateIndex);
        rmsDifference(row) = sqrt(mean(differenceNorm.^2));
        meanAbsoluteDifference(row) = mean(differenceNorm);
        maximumAbsoluteDifference(row) = max(differenceNorm);
        referenceRMS = sqrt(mean(kalmanNorm.^2));
        relativeRMSDifference(row) = rmsDifference(row) / ...
            max(referenceRMS, realmin);
        correlation(row) = correlationCoefficient( ...
            kalmanNorm, parameterFlowNorm);
    end

    metrics = table(stateColumn, axisColumn, unitColumn, ...
        rmsDifference, meanAbsoluteDifference, ...
        maximumAbsoluteDifference, relativeRMSDifference, correlation, ...
        'VariableNames', {'State', 'Axis', 'Unit', 'RMSDifference', ...
        'MeanAbsoluteDifference', 'MaximumAbsoluteDifference', ...
        'RelativeRMSDifference', 'Correlation'});
end

function value = correlationCoefficient(first, second)
    if all(first == first(1)) || all(second == second(1))
        value = double(isequal(first, second));
        return;
    end
    coefficients = corrcoef(first, second);
    value = coefficients(1,2);
end

function fig = newFigure(name, visibility)
    fig = figure('Name', name, 'Color', 'white', ...
        'Visible', visibility, 'Position', [100 100 1200 800]);
end

function file = finishFigure(fig, folder, name, saveFigure)
    if saveFigure
        file = fullfile(folder, name + ".png");
        exportgraphics(fig, file, 'Resolution', 160);
    else
        file = "";
    end
end
