function analysis = analyzeParameterFlowFilterResults( ...
        resultsFolder, filePrefix, saveFigures, figureVisible)
%ANALYZEPARAMETERFLOWFILTERRESULTS Analyze one Parameter Flow simulation.
%
%   The standard state, error, covariance, innovation, consistency, and
%   gain figures match the single-run Kalman analysis. Additional figures
%   show the internal trajectory through pseudotime at representative
%   measurement updates and across the complete run.

    if nargin < 1 || strlength(string(resultsFolder)) == 0
        processingFolder = fileparts(mfilename('fullpath'));
        bayesianFolder = fileparts(processingFolder);
        resultsFolder = fullfile(bayesianFolder, 'matlabSystemObjects', ...
            'ParameterFlowFilter', 'results');
    end
    if nargin < 2 || strlength(string(filePrefix)) == 0
        filePrefix = "cartesianOrbitalParameterFlowFilterSystem";
    end
    if nargin < 3
        saveFigures = true;
    end
    if nargin < 4
        figureVisible = 'on';
    end

    resultsFolder = string(resultsFolder);
    filePrefix = string(filePrefix);
    validateattributes(saveFigures, {'logical'}, {'scalar'});
    figureVisible = validatestring(figureVisible, {'on', 'off'});

    processingFolder = fileparts(mfilename('fullpath'));
    bayesianFolder = fileparts(processingFolder);
    addpath(fullfile(bayesianFolder, 'matlabFunctions'));

    analysis = analyzeKalmanFilterResults( ...
        resultsFolder, filePrefix, saveFigures, figureVisible, ...
        "Parameter Flow", "parameter_flow_filter_summary.csv");
    data = loadParameterFlowSimulationCSVs( ...
        resultsFolder, filePrefix, false);
    history = organizePseudoHistory(data.pseudo);

    plotFolder = analysis.plotFolder;
    figureFiles = strings(0,1);
    positionCorrection = zeros(0,0);
    velocityCorrection = zeros(0,0);
    if ~isempty(history.time)
        selected = representativeUpdates(numel(history.time), 5);
        selectedColors = lines(numel(selected));
        selectedLabels = compose('t = %.2f h', history.time(selected)/3600);
        stateNames = ["X", "Y", "Z", "VX", "VY", "VZ"];
        stateUnits = ["m", "m", "m", "m/s", "m/s", "m/s"];

        % Component corrections show how each measurement update moves from
        % the predicted state at lambda=0 to the posterior at lambda=1.
        fig = newFigure('Pseudotime state corrections', figureVisible, ...
            [100 100 1300 900]);
        layout = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', ...
            'Padding', 'compact');
        for stateIndex = 1:6
            ax = nexttile(layout);
            hold(ax, 'on');
            for selectedIndex = 1:numel(selected)
                updateIndex = selected(selectedIndex);
                values = squeeze(history.state(updateIndex,:,stateIndex));
                plot(ax, history.lambda, values-values(1), ...
                    'Color', selectedColors(selectedIndex,:), ...
                    'LineWidth', 1.1);
            end
            yline(ax, 0, 'k:');
            grid(ax, 'on');
            ylabel(ax, stateNames(stateIndex) + " correction (" + ...
                stateUnits(stateIndex) + ")");
            if stateIndex <= 2
                title(ax, stateNames(stateIndex));
            end
            if stateIndex >= 5
                xlabel(ax, 'Pseudotime, \lambda');
            end
            if stateIndex == 1
                legend(ax, cellstr(selectedLabels), 'Location', 'best');
            end
        end
        title(layout, 'State correction through pseudotime');
        figureFiles(end+1) = finishFigure(fig, plotFolder, ...
            "pseudotime_state_corrections", saveFigures, figureVisible);

        stateSigma = groupedRmsSigma(history.stateCovar);
        innovationSigma = groupedRmsSigma(history.innovationCovar);
        diagonalGain = groupedMeanDiagonal(history.gain);

        % Covariance and gain histories for the same representative updates.
        fig = newFigure('Pseudotime covariance and gain', figureVisible, ...
            [100 100 1300 900]);
        layout = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', ...
            'Padding', 'compact');
        quantities = {stateSigma(:,:,1), stateSigma(:,:,2), ...
            innovationSigma(:,:,1), innovationSigma(:,:,2), ...
            diagonalGain(:,:,1), diagonalGain(:,:,2)};
        yLabels = ["RMS state sigma (m)", "RMS state sigma (m/s)", ...
            "RMS innovation sigma (m)", "RMS innovation sigma (m/s)", ...
            "Mean diagonal gain", "Mean diagonal gain"];
        panelTitles = ["Position covariance", "Velocity covariance", ...
            "Position innovation covariance", ...
            "Velocity innovation covariance", ...
            "Position gain", "Velocity gain"];
        for panel = 1:6
            ax = nexttile(layout);
            hold(ax, 'on');
            values = quantities{panel};
            for selectedIndex = 1:numel(selected)
                plot(ax, history.lambda, values(selected(selectedIndex),:), ...
                    'Color', selectedColors(selectedIndex,:), ...
                    'LineWidth', 1.1);
            end
            grid(ax, 'on');
            ylabel(ax, yLabels(panel));
            title(ax, panelTitles(panel));
            if panel >= 5
                xlabel(ax, 'Pseudotime, \lambda');
            end
            if panel == 1
                legend(ax, cellstr(selectedLabels), 'Location', 'best');
            end
        end
        title(layout, 'Uncertainty and gain through pseudotime');
        figureFiles(end+1) = finishFigure(fig, plotFolder, ...
            "pseudotime_covariance_gain", saveFigures, figureVisible);

        % Heat maps retain every available flow update while keeping the
        % simulation-time and pseudotime axes visually separate.
        initialState = history.state(:,1,:);
        stateCorrection = history.state - initialState;
        positionCorrection = sqrt(sum(stateCorrection(:,:,1:3).^2, 3));
        velocityCorrection = sqrt(sum(stateCorrection(:,:,4:6).^2, 3));
        fig = newFigure('Pseudotime history across the run', figureVisible, ...
            [100 100 1300 800]);
        layout = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', ...
            'Padding', 'compact');
        heatmapValues = {positionCorrection, velocityCorrection, ...
            stateSigma(:,:,1), stateSigma(:,:,2)};
        heatmapTitles = ["Position correction norm (m)", ...
            "Velocity correction norm (m/s)", ...
            "Position RMS sigma (m)", "Velocity RMS sigma (m/s)"];
        for panel = 1:4
            ax = nexttile(layout);
            imagesc(ax, history.lambda, history.time/3600, ...
                heatmapValues{panel});
            axis(ax, 'xy');
            colorbar(ax);
            xlabel(ax, 'Pseudotime, \lambda');
            ylabel(ax, 'Simulation time (hours)');
            title(ax, heatmapTitles(panel));
        end
        title(layout, 'Parameter-flow behavior at updates with flow histories');
        figureFiles(end+1) = finishFigure(fig, plotFolder, ...
            "pseudotime_run_heatmaps", saveFigures, figureVisible);
    end

    outlierEffect = [];
    if isempty(data.outliers)
        warning('analyzeParameterFlowFilterResults:MissingOutlierFlags', ...
            ['No outlier flag CSV was found. Outlier-specific figures ' ...
             'were skipped.']);
    else
        % Final diagnostics exist even when both measurement groups were
        % rejected and no pseudotime history was exported.
        updates = data.diagnostics.measUpdateBool;
        updateMask = logical(updates.MeasUpdateBool);
        updateTime = updates.Time_s(updateMask);
        flagRows = matchingTimeIndices(data.outliers.time, updateTime, ...
            'outlier flags', 'measurement updates');
        positionOutlier = data.outliers.position(flagRows);
        velocityOutlier = data.outliers.velocity(flagRows);

        truthRows = matchingTimeIndices(data.truth.time, updateTime, ...
            'truth states', 'measurement updates');
        noisyRows = matchingTimeIndices(data.noisy.time, updateTime, ...
            'noisy measurements', 'measurement updates');
        filteredRows = matchingTimeIndices( ...
            data.filtered.time, updateTime, ...
            'filtered states', 'measurement updates');

        truthState = [data.truth.position(truthRows,:), ...
            data.truth.velocity(truthRows,:)];
        noisyState = [data.noisy.position(noisyRows,:), ...
            data.noisy.velocity(noisyRows,:)];
        filteredState = [data.filtered.position(filteredRows,:), ...
            data.filtered.velocity(filteredRows,:)];
        measurementError = noisyState - truthState;
        estimationError = filteredState - truthState;
        measurementPositionError = vectorNorm(measurementError(:,1:3));
        measurementVelocityError = vectorNorm(measurementError(:,4:6));
        estimationPositionError = vectorNorm(estimationError(:,1:3));
        estimationVelocityError = vectorNorm(estimationError(:,4:6));

        % Show the direct measurement corruption and the corresponding
        % posterior error at exactly the same update epochs.
        fig = newFigure('Outlier update error impact', figureVisible, ...
            [100 100 1300 850]);
        layout = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', ...
            'Padding', 'compact');
        plotUpdateCategories(nexttile(layout), updateTime/3600, ...
            measurementPositionError, positionOutlier, velocityOutlier, ...
            'Measurement position error', 'Error norm (m)');
        plotUpdateCategories(nexttile(layout), updateTime/3600, ...
            estimationPositionError, positionOutlier, velocityOutlier, ...
            'Posterior position error', 'Error norm (m)');
        plotUpdateCategories(nexttile(layout), updateTime/3600, ...
            measurementVelocityError, positionOutlier, velocityOutlier, ...
            'Measurement velocity error', 'Error norm (m/s)');
        plotUpdateCategories(nexttile(layout), updateTime/3600, ...
            estimationVelocityError, positionOutlier, velocityOutlier, ...
            'Posterior velocity error', 'Error norm (m/s)');
        title(layout, ...
            'Measurement outliers and Parameter Flow estimation error');
        figureFiles(end+1) = finishFigure(fig, plotFolder, ...
            "outlier_update_error_impact", saveFigures, ...
            figureVisible);

        % Compare how ordinary and flagged measurements move the state
        % through pseudotime. Position and velocity use their own flags so
        % independent outlier generators remain distinguishable. Export
        % already omits initialization, so keep the first actual correction.
        profileRows = matchingTimeIndices(updateTime, history.time, ...
            'measurement updates', 'pseudotime updates');
        if ~isempty(history.time)
            fig = newFigure('Outlier pseudotime response', figureVisible, ...
                [100 100 1200 520]);
            layout = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', ...
                'Padding', 'compact');
            plotCorrectionProfiles(nexttile(layout), history.lambda, ...
                positionCorrection, ...
                positionOutlier(profileRows), ...
                'Position correction through pseudotime', ...
                'Correction norm (m)');
            plotCorrectionProfiles(nexttile(layout), history.lambda, ...
                velocityCorrection, ...
                velocityOutlier(profileRows), ...
                'Velocity correction through pseudotime', ...
                'Correction norm (m/s)');
            title(layout, 'Normal and outlier measurement-update response');
            figureFiles(end+1) = finishFigure(fig, plotFolder, ...
                "outlier_pseudotime_response", saveFigures, ...
                figureVisible);
        end

        outlierEffect = struct( ...
            'time', updateTime, ...
            'positionOutlier', positionOutlier, ...
            'velocityOutlier', velocityOutlier, ...
            'measurementPositionError', measurementPositionError, ...
            'measurementVelocityError', measurementVelocityError, ...
            'estimationPositionError', estimationPositionError, ...
            'estimationVelocityError', estimationVelocityError, ...
            'positionRejected', analysis.positionRejected(updateMask), ...
            'velocityRejected', analysis.velocityRejected(updateMask), ...
            'pseudoTime', history.time, ...
            'positionCorrection', positionCorrection, ...
            'velocityCorrection', velocityCorrection);
    end

    analysis.figureFiles = [analysis.figureFiles(:); ...
        reshape(figureFiles(figureFiles ~= ""), [], 1)];
    analysis.pseudo = data.pseudo;
    analysis.pseudoHistory = history;
    analysis.outliers = data.outliers;
    analysis.outlierEffect = outlierEffect;
end

function history = organizePseudoHistory(pseudo)
    updateTimes = unique(pseudo.time, 'stable');
    pseudoIndices = unique(pseudo.index, 'sorted');
    updateCount = numel(updateTimes);
    pseudoCount = numel(pseudoIndices);
    state = zeros(updateCount, pseudoCount, 6);
    innovationCovar = zeros(updateCount, pseudoCount, 6, 6);
    gain = zeros(updateCount, pseudoCount, 6, 6);
    stateCovar = zeros(updateCount, pseudoCount, 6, 6);
    lambda = zeros(1, pseudoCount);

    for updateIndex = 1:updateCount
        rows = find(pseudo.time == updateTimes(updateIndex));
        [~, order] = sort(pseudo.index(rows));
        rows = rows(order);
        if numel(rows) ~= pseudoCount || ...
                ~isequal(pseudo.index(rows), pseudoIndices)
            error('analyzeParameterFlowFilterResults:IncompleteHistory', ...
                'The update at t=%.12g s has an incomplete pseudo history.', ...
                updateTimes(updateIndex));
        end
        if updateIndex == 1
            lambda = pseudo.lambda(rows)';
        elseif ~isequal(pseudo.lambda(rows)', lambda)
            error('analyzeParameterFlowFilterResults:PseudoTimeMismatch', ...
                'Pseudotime grids are not identical across updates.');
        end
        state(updateIndex,:,:) = reshape(pseudo.state(rows,:), ...
            1, pseudoCount, 6);
        innovationCovar(updateIndex,:,:,:) = reshape( ...
            pseudo.innovationCovar(rows,:,:), 1, pseudoCount, 6, 6);
        gain(updateIndex,:,:,:) = reshape( ...
            pseudo.gain(rows,:,:), 1, pseudoCount, 6, 6);
        stateCovar(updateIndex,:,:,:) = reshape( ...
            pseudo.stateCovar(rows,:,:), 1, pseudoCount, 6, 6);
    end

    history = struct('time', updateTimes, 'lambda', lambda, ...
        'state', state, 'innovationCovar', innovationCovar, ...
        'gain', gain, 'stateCovar', stateCovar);
end

function selected = representativeUpdates(updateCount, requestedCount)
    selected = unique(round(linspace(1, updateCount, ...
        min(requestedCount, updateCount))));
end

function result = groupedRmsSigma(matrixHistory)
    result = zeros(size(matrixHistory,1), size(matrixHistory,2), 2);
    groups = {1:3, 4:6};
    for groupIndex = 1:2
        variances = zeros(size(matrixHistory,1), ...
            size(matrixHistory,2), 3);
        for component = 1:3
            stateIndex = groups{groupIndex}(component);
            variances(:,:,component) = ...
                matrixHistory(:,:,stateIndex,stateIndex);
        end
        result(:,:,groupIndex) = sqrt(max(mean(variances, 3), 0));
    end
end

function result = groupedMeanDiagonal(gainHistory)
    result = zeros(size(gainHistory,1), size(gainHistory,2), 2);
    groups = {1:3, 4:6};
    for groupIndex = 1:2
        diagonal = zeros(size(gainHistory,1), size(gainHistory,2), 3);
        for component = 1:3
            stateIndex = groups{groupIndex}(component);
            diagonal(:,:,component) = ...
                gainHistory(:,:,stateIndex,stateIndex);
        end
        result(:,:,groupIndex) = mean(diagonal, 3);
    end
end

function norms = vectorNorm(values)
    norms = sqrt(sum(values.^2, 2));
end

function indices = matchingTimeIndices(sourceTime, targetTime, ...
        sourceName, targetName)
    sourceTime = double(sourceTime(:));
    targetTime = double(targetTime(:));
    indices = round(interp1(sourceTime, 1:numel(sourceTime), ...
        targetTime, 'nearest', 'extrap'));
    scale = max(1, max(abs([sourceTime; targetTime])));
    tolerance = 100 * eps(scale);
    if any(abs(sourceTime(indices) - targetTime) > tolerance)
        error('analyzeParameterFlowFilterResults:TimeMismatch', ...
            '%s do not contain every time in %s.', sourceName, targetName);
    end
end

function plotUpdateCategories(ax, timeHours, values, ...
        positionOutlier, velocityOutlier, panelTitle, yLabel)
    hold(ax, 'on');
    values = positiveForLogScale(values);
    normal = ~positionOutlier & ~velocityOutlier;
    positionOnly = positionOutlier & ~velocityOutlier;
    velocityOnly = ~positionOutlier & velocityOutlier;
    both = positionOutlier & velocityOutlier;
    plotCategory(ax, timeHours, values, normal, [0.55 0.55 0.55], ...
        'o', "Normal");
    plotCategory(ax, timeHours, values, positionOnly, [0.85 0.20 0.15], ...
        '^', "Position outlier");
    plotCategory(ax, timeHours, values, velocityOnly, [0.10 0.40 0.85], ...
        's', "Velocity outlier");
    plotCategory(ax, timeHours, values, both, [0.55 0.15 0.65], ...
        'd', "Position and velocity outlier");
    set(ax, 'YScale', 'log');
    grid(ax, 'on');
    xlabel(ax, 'Elapsed time (hours)');
    ylabel(ax, yLabel);
    title(ax, panelTitle);
    legend(ax, 'Location', 'best');
end

function plotCategory(ax, timeHours, values, mask, color, marker, label)
    if any(mask)
        scatter(ax, timeHours(mask), values(mask), 18, color, marker, ...
            'filled', 'DisplayName', ...
            sprintf('%s (n=%d)', label, nnz(mask)));
    end
end

function values = positiveForLogScale(values)
    values = double(values(:));
    positiveValues = values(values > 0 & isfinite(values));
    if isempty(positiveValues)
        values(:) = 1;
    else
        values(values <= 0 | ~isfinite(values)) = ...
            min(positiveValues) / 2;
    end
end

function plotCorrectionProfiles(ax, lambda, corrections, outlier, ...
        panelTitle, yLabel)
    hold(ax, 'on');
    plotMedianBand(ax, lambda, corrections, ~outlier, ...
        [0.25 0.35 0.45], "Normal");
    plotMedianBand(ax, lambda, corrections, outlier, ...
        [0.85 0.20 0.15], "Outlier");
    grid(ax, 'on');
    xlabel(ax, 'Pseudotime, \lambda');
    ylabel(ax, yLabel);
    title(ax, panelTitle);
    legend(ax, 'Location', 'best');
end

function plotMedianBand(ax, lambda, values, mask, color, label)
    if ~any(mask)
        return;
    end
    selected = values(mask,:);
    lower = quantile(selected, 0.25, 1);
    upper = quantile(selected, 0.75, 1);
    center = median(selected, 1);
    fill(ax, [lambda, fliplr(lambda)], ...
        [lower, fliplr(upper)], color, ...
        'FaceAlpha', 0.15, 'EdgeColor', 'none', ...
        'HandleVisibility', 'off');
    plot(ax, lambda, center, 'Color', color, 'LineWidth', 1.8, ...
        'DisplayName', sprintf('%s median (n=%d)', label, nnz(mask)));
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
