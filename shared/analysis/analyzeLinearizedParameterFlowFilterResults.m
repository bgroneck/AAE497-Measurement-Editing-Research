function analysis = analyzeLinearizedParameterFlowFilterResults(folder, prefix, saveFigures, figureVisible)
% Analyze CSVs from saveLinearizedParameterFlowSimulationCSVs and optionally export plots.
% State diagnostics are Cartesian. Measurement diagnostics use range and angles.

if nargin < 3
    saveFigures = true;
end
if nargin < 4
    figureVisible = 'off';
end
folder = string(folder);
prefix = string(prefix);

data = loadLinearizedParameterFlowSimulationCSVs(folder,prefix);
prefix = data.prefix;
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
    'LPF state, innovation, and update timestamps must match.');

positionColumns = {'X_m', 'Y_m', 'Z_m'};
velocityColumns = {'VX_mps', 'VY_mps', 'VZ_mps'};
stateColumns = [positionColumns, velocityColumns];
measurementColumns = {'Range_m', 'Azimuth_rad', 'Elevation_rad'};

truthState = filterTruthAtTimes(truth.Time_s,truth{:,stateColumns},filterTime);
estimatedState = filtered{:, stateColumns};
stateError = estimatedState - truthState;

%% Separate measurement attempts from accepted corrections
% The first observation triggers truth-based noisy initialization; that
% observation is skipped. Later nonzero gains identify accepted corrections.
attempted = data.attempted;
accepted = data.accepted;
acceptedAttempts = accepted(attempted);
attemptTime = filterTime(attempted);
attemptInnovation = innovation{attempted, measurementColumns};

stateSigma = covarianceSigma(stateCovariance);
attemptCovariance = innovationCovariance(attempted, :, :);
innovationSigma = covarianceSigma(attemptCovariance);

% NEES uses initialized state samples. NIS uses post-initialization attempts,
% including the measurements that the gate rejected.
nees = filterQuadraticStatistic(stateError, stateCovariance);
nees(~data.initialized)=NaN;
nis = filterQuadraticStatistic(attemptInnovation, attemptCovariance);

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
    legend('Truth', 'LPF estimate', 'Location', 'best');
    grid on;
end
finishFigure(fig, plots, prefix + "_" + 'state_estimates', saveFigures, figureVisible);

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
    warning('LPF:IncompleteMeasurementLog', ...
        'Only one shared measurement sample is available. Check measurement export timestamps.');
    fig = newFigure('Incomplete measurement log', figureVisible, [100 100 1100 400]);
    axis off;
    text(0.05, 0.6, 'Measurement-error plot unavailable: only one shared sample was exported.', ...
        'FontSize', 12, 'Interpreter', 'none');
    text(0.05, 0.4, 'Re-export the original simulation output after checking per-port timestamps.', ...
        'FontSize', 11, 'Interpreter', 'none');
    finishFigure(fig, plots, prefix + "_" + 'measurement_errors', saveFigures, figureVisible);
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
% Gate is configuration dependent; do not hard-code it here.
legend('Accepted', 'Rejected', 'Location', 'best');
ylabel('NIS');
xlabel(timeLabel);
grid on;
finishFigure(fig, plots, prefix + "_" + 'normalized_consistency', saveFigures, figureVisible);

fig = newFigure('Gain', figureVisible, [100 100 1400 1100]);
tiledlayout(6, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
for stateIndex = 1:6
    for measurementIndex = 1:3
        nexttile;
        plot(attemptHours, gain(attempted, stateIndex, measurementIndex), ...
            '.', 'Color', estimateColor);
        title(sprintf('K(%d,%d): %s', stateIndex, measurementIndex, ...
            measurementLabels{measurementIndex}));
        ylabel(string(stateLabels{stateIndex}) + ' / ' + string(measurementLabels{measurementIndex}));
        xlabel(timeLabel);
        grid on;
    end
end
finishFigure(fig, plots, prefix + "_" + 'gain_convergence', saveFigures, figureVisible);

%% Report vector RMSE
positionRMSE = sqrt(mean(sum(stateError(data.initialized, 1:3).^2, 2)));
velocityRMSE = sqrt(mean(sum(stateError(data.initialized, 4:6).^2, 2)));
metrics = table(["Position"; "Velocity"], [positionRMSE; velocityRMSE], ...
    'VariableNames', {'State', 'VectorRMSE'});
if saveFigures
    summary = addvars(metrics, ["m"; "m/s"], 'NewVariableNames', 'Units');
    writetable(summary, fullfile(plots, prefix + '_linearized_parameter_flow_summary.csv'));
end
analysis = struct('metrics', metrics, 'NEES', nees, 'NIS', nis, ...
    'accepted', accepted, 'plotFolder', plots, 'data', data);
analysis = plotLinearizedParameterFlowDiagnostics(analysis,stateError,saveFigures,figureVisible);

    function result = readResult(label)
        switch string(label)
            case "state_covariance", entry=data.P;
            case "innovation_covariance", entry=data.S;
            case "gain", entry=data.K;
            otherwise, entry=data.(label);
        end
        result=entry.table;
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

        for channel = order
            nexttile;
            hold on;
            if nargin == 6
                plot(hours(acceptedRows), values(acceptedRows, channel), '.', ...
                    'Color', errorColor, 'MarkerSize', 7, 'DisplayName', 'Accepted');
                plot(hours(~acceptedRows), values(~acceptedRows, channel), 'x', ...
                    'Color', rejectedColor, 'MarkerSize', 7, 'DisplayName', 'Rejected');
            else
                plot(hours, values(:, channel), '-', 'Color', errorColor, ...
                    'LineWidth', 0.9, 'DisplayName', 'Error');
            end
            if ~isempty(bounds)
                plot(hours, bounds(:, channel), 'k-', 'DisplayName', '+3 sigma');
                plot(hours, -bounds(:, channel), 'k-', 'DisplayName', '-3 sigma');
            end
            yline(0, 'k:', 'HandleVisibility', 'off');
            ylabel(labels{channel});
            xlabel(timeLabel);
            grid on;
            legend('Location', 'best');
        end
        finishFigure(fig, plots, prefix + "_" + name, saveFigures, figureVisible);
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



