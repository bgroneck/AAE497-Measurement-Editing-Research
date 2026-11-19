function analysis = analyzeEKFFilterResults(folder, prefix, saveFigures, figureVisible)
% Analyze CSVs from saveEKFSimulationCSVs and optionally export plots.
% State diagnostics are Cartesian. Measurement diagnostics use range and angles.

if nargin < 3
    saveFigures = true;
end
if nargin < 4
    figureVisible = 'off';
end
folder = string(folder);
prefix = string(prefix);

%% Load the results and align the truth to the filter timeline
truth = readResult('truth');
filtered = readResult('filtered');
measurements = readResult('measurements');
idealMeasurements = readResult('ideal_measurements');
innovation = readResult('innovation');
residual = readResult('post_fit_residual');
updateFlags = readResult('meas_update_bool');
stateCovariance = readMatrix('state_covariance', 6, 6);
innovationCovariance = readMatrix('innovation_covariance', 3, 3);
gain = readMatrix('gain', 6, 3);

filterTime = filtered.Time_s;
assert(isequal(filterTime, innovation.Time_s, updateFlags.Time_s), ...
    'EKF state, innovation, and update timestamps must match.');

positionColumns = {'X_m', 'Y_m', 'Z_m'};
velocityColumns = {'VX_mps', 'VY_mps', 'VZ_mps'};
stateColumns = [positionColumns, velocityColumns];
measurementColumns = {'Range_m', 'Azimuth_rad', 'Elevation_rad'};

[truthPosition, truthVelocity] = interpolateTruthState(truth.Time_s, ...
    truth{:, positionColumns}, truth{:, velocityColumns}, filterTime);
truthState = [truthPosition, truthVelocity];
estimatedState = filtered{:, stateColumns};
stateError = estimatedState - truthState;

%% Separate measurement attempts from accepted corrections
% The first measurement initializes the filter. Later attempts with a
% nonzero gain are counted as accepted corrections.
attempted = logical(updateFlags.MeasUpdateBool);
initialRow = find(attempted, 1);
attempted(initialRow) = false;
hasGain = any(any(abs(gain) > 1e-12, 2), 3);
accepted = attempted & hasGain;
acceptedAttempts = accepted(attempted);
attemptTime = filterTime(attempted);
attemptInnovation = innovation{attempted, measurementColumns};

stateSigma = covarianceSigma(stateCovariance);
attemptCovariance = innovationCovariance(attempted, :, :);
innovationSigma = covarianceSigma(attemptCovariance);

% NEES uses all state samples. NIS uses post-initialization attempts,
% including the measurements that the gate rejected.
nees = quadraticStatistic(stateError, stateCovariance);
nis = quadraticStatistic(attemptInnovation, attemptCovariance);

%% Plot the state and measurement diagnostics
plots = fullfile(fileparts(folder), 'plots');
if saveFigures && ~isfolder(plots)
    mkdir(plots);
end

stateLabels = {'X (m)', 'Y (m)', 'Z (m)', 'VX (m/s)', 'VY (m/s)', 'VZ (m/s)'};
measurementLabels = {'Range (m)', 'Azimuth (rad)', 'Elevation (rad)'};
statePlotOrder = [1 4 2 5 3 6];
estimateColor = [0 0.4470 0.7410];
errorColor = [0.8500 0.3250 0.0980];
rejectedColor = [0.6350 0.0780 0.1840];
timeLabel = 'Elapsed time (hours)';
filterHours = filterTime / 3600;
attemptHours = attemptTime / 3600;

fig = newFigure('State estimates', figureVisible, [100 100 1300 900]);
tiledlayout(3, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for component = statePlotOrder
    nexttile;
    plot(filterHours, truthState(:, component), 'k-', 'LineWidth', 1.3);
    hold on;
    plot(filterHours, estimatedState(:, component), 'Color', estimateColor);
    ylabel(stateLabels{component});
    xlabel(timeLabel);
    legend('Truth', 'EKF estimate', 'Location', 'best');
    grid on;
end
finishFigure(fig, plots, 'state_estimates', saveFigures, figureVisible);

plotComponents('estimation_error_3sigma', filterHours, stateError, ...
    3 * stateSigma, stateLabels);
plotComponents('normalized_estimation_error', filterHours, ...
    stateError ./ max(stateSigma, realmin), 3 * ones(size(stateSigma)), ...
    normalizedLabels(stateLabels));
plotComponents('innovation_3sigma', attemptHours, attemptInnovation, ...
    3 * innovationSigma, measurementLabels, acceptedAttempts);
plotComponents('normalized_innovation', attemptHours, ...
    attemptInnovation ./ max(innovationSigma, realmin), ...
    3 * ones(size(innovationSigma)), normalizedLabels(measurementLabels), ...
    acceptedAttempts);
plotComponents('post_fit_residual', residual.Time_s(accepted) / 3600, ...
    residual{accepted, measurementColumns}, [], measurementLabels);

% Compare only actual shared samples and wrap angular differences to [-pi, pi].
[measurementTime, measuredRows, idealRows] = intersect( ...
    measurements.Time_s, idealMeasurements.Time_s, 'stable');
assert(~isempty(measurementTime), 'No shared ideal/noisy measurement timestamps.');
measurementError = measurements{measuredRows, measurementColumns} - ...
    idealMeasurements{idealRows, measurementColumns};
angleError = measurementError(:, 2:3);
measurementError(:, 2:3) = atan2(sin(angleError), cos(angleError));
if numel(measurementTime) > 1
    plotComponents('measurement_errors', measurementTime / 3600, ...
        measurementError, [], measurementLabels);
else
    warning('EKF:IncompleteMeasurementLog', ...
        'Only one shared measurement sample is available. Check measurement export timestamps.');
    fig = newFigure('Incomplete measurement log', figureVisible, [100 100 1100 400]);
    axis off;
    text(0.05, 0.6, 'Measurement-error plot unavailable: only one shared sample was exported.', ...
        'FontSize', 12, 'Interpreter', 'none');
    text(0.05, 0.4, 'Re-export the original simulation output after checking per-port timestamps.', ...
        'FontSize', 11, 'Interpreter', 'none');
    finishFigure(fig, plots, 'measurement_errors', saveFigures, figureVisible);
end

%% Plot consistency and Kalman gain
fig = newFigure('Consistency', figureVisible, [100 100 1100 700]);
tiledlayout(2, 1);
nexttile;
semilogy(filterHours, max(nees, realmin), 'Color', estimateColor);
yline(6, 'k--', 'Nominal mean');
ylabel('NEES');
xlabel(timeLabel);
grid on;

nexttile;
rejectedAttempts = ~acceptedAttempts;
semilogy(attemptHours(acceptedAttempts), max(nis(acceptedAttempts), realmin), ...
    '.', 'Color', errorColor);
hold on;
semilogy(attemptHours(rejectedAttempts), max(nis(rejectedAttempts), realmin), ...
    'x', 'Color', rejectedColor);
yline(3, 'k--', 'Nominal mean');
yline(16.266, '--', 'Default EKF gate');
legend('Accepted', 'Rejected', 'Location', 'best');
ylabel('NIS');
xlabel(timeLabel);
grid on;
finishFigure(fig, plots, 'normalized_consistency', saveFigures, figureVisible);

fig = newFigure('Gain', figureVisible, [100 100 1400 1100]);
tiledlayout(6, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
for stateIndex = 1:6
    for measurementIndex = 1:3
        nexttile;
        plot(attemptHours, gain(attempted, stateIndex, measurementIndex), ...
            '.', 'Color', estimateColor);
        title(sprintf('K(%d,%d): %s', stateIndex, measurementIndex, ...
            measurementLabels{measurementIndex}));
        ylabel(stateLabels{stateIndex});
        xlabel(timeLabel);
        grid on;
    end
end
finishFigure(fig, plots, 'gain_convergence', saveFigures, figureVisible);

%% Report vector RMSE
positionRMSE = sqrt(mean(sum(stateError(:, 1:3).^2, 2)));
velocityRMSE = sqrt(mean(sum(stateError(:, 4:6).^2, 2)));
metrics = table(["Position"; "Velocity"], [positionRMSE; velocityRMSE], ...
    'VariableNames', {'State', 'VectorRMSE'});
if saveFigures
    summary = addvars(metrics, ["m"; "m/s"], 'NewVariableNames', 'Units');
    writetable(summary, fullfile(plots, 'ekf_filter_summary.csv'));
end
analysis = struct('metrics', metrics, 'NEES', nees, 'NIS', nis, ...
    'accepted', accepted, 'plotFolder', plots);

    function result = readResult(label)
        filename = fullfile(folder, prefix + "_" + label + ".csv");
        result = readtable(filename);
    end

    function matrix = readMatrix(label, rowCount, columnCount)
        result = readResult(label);
        assert(isequal(result.Time_s, filtered.Time_s), ...
            'Timestamps in %s must match the filter timeline.', label);
        assert(width(result) == 1 + rowCount * columnCount, ...
            'Unexpected number of columns in %s.', label);
        % The CSV stores each sample's matrix in MATLAB column order.
        matrix = reshape(result{:, 2:end}, height(result), rowCount, columnCount);
    end

    function plotComponents(name, hours, values, bounds, labels, acceptedRows)
        fig = newFigure(name, figureVisible, [100 100 1300 900]);
        componentCount = size(values, 2);
        if componentCount == 6
            order = statePlotOrder;
            layout = tiledlayout(3, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
        else
            order = 1:componentCount;
            layout = tiledlayout(componentCount, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
        end
        title(layout, strrep(name, '_', ' '));

        for plotComponent = order
            nexttile;
            hold on;
            if nargin == 6
                plot(hours(acceptedRows), values(acceptedRows, plotComponent), '.', ...
                    'Color', errorColor, 'MarkerSize', 7, 'DisplayName', 'Accepted');
                plot(hours(~acceptedRows), values(~acceptedRows, plotComponent), 'x', ...
                    'Color', rejectedColor, 'MarkerSize', 7, 'DisplayName', 'Rejected');
            else
                plot(hours, values(:, plotComponent), '-', 'Color', errorColor, ...
                    'LineWidth', 0.9, 'DisplayName', 'Error');
            end
            if ~isempty(bounds)
                plot(hours, bounds(:, plotComponent), 'k-', 'DisplayName', '+3 sigma');
                plot(hours, -bounds(:, plotComponent), 'k-', 'DisplayName', '-3 sigma');
            end
            yline(0, 'k:', 'HandleVisibility', 'off');
            ylabel(labels{plotComponent});
            xlabel(timeLabel);
            grid on;
            legend('Location', 'best');
        end
        finishFigure(fig, plots, name, saveFigures, figureVisible);
    end
end

function sigma = covarianceSigma(covariance)
    sigma = zeros(size(covariance, 1), size(covariance, 2));
    for component = 1:size(covariance, 2)
        sigma(:, component) = sqrt(max(covariance(:, component, component), 0));
    end
end

function labels = normalizedLabels(labels)
    labels = extractBefore(string(labels), ' (') + " (standard deviations)";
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


function fig = newFigure(name, visibility, position)
    fig = figure('Name', name, 'Color', 'white', ...
        'Visible', visibility, 'Position', position);
    set(fig,'DefaultAxesFontSize',11,'DefaultAxesLineWidth',0.8,'DefaultLineLineWidth',1);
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
