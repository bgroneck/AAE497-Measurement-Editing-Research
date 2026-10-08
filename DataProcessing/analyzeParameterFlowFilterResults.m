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
    selected = representativeUpdates(numel(history.time), 5);
    selectedColors = lines(numel(selected));
    selectedLabels = compose('t = %.2f h', history.time(selected)/3600);
    stateNames = ["X", "Y", "Z", "VX", "VY", "VZ"];
    stateUnits = ["m", "m", "m", "m/s", "m/s", "m/s"];
    figureFiles = strings(0,1);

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
        "pseudotime_state_corrections", saveFigures, figureVisible); %#ok<AGROW>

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
        "pseudotime_covariance_gain", saveFigures, figureVisible); %#ok<AGROW>

    % Heat maps retain every measurement update while keeping the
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
    title(layout, 'Parameter-flow behavior at every measurement update');
    figureFiles(end+1) = finishFigure(fig, plotFolder, ...
        "pseudotime_run_heatmaps", saveFigures, figureVisible); %#ok<AGROW>

    analysis.figureFiles = [analysis.figureFiles(:); ...
        reshape(figureFiles(figureFiles ~= ""), [], 1)];
    analysis.pseudo = data.pseudo;
    analysis.pseudoHistory = history;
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
