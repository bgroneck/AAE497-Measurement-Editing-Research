function files = saveLinearizedParameterFlowSimulationCSVs( ...
        simulationOutput, outputFolder, filePrefix)
% Export the fixed 25-output linearized Parameter Flow model to CSV files.
% States are Cartesian; measurements are range, azimuth, and elevation.
% Pseudotime histories use one row per physical time and pseudotime index.
% NaN pseudotime placeholders for initialization/non-updates are omitted.
% Input is a SimulationOutput containing yout or the yout Dataset itself.
% For interactive R2024b StopFcn use, pass the current out object.

if isa(simulationOutput, 'Simulink.SimulationOutput')
    yout = simulationOutput.yout;
else
    yout = simulationOutput;
end
assert(isa(yout, 'Simulink.SimulationData.Dataset'), ...
    'saveLinearizedParameterFlowSimulationCSVs:UnsupportedInput', ...
    'Input must be a SimulationOutput containing yout or a Dataset.');
assert(numElements(yout) == 25, ...
    'saveLinearizedParameterFlowSimulationCSVs:UnexpectedOutputCount', ...
    'The linearized Parameter Flow exporter requires exactly 25 outputs.');

outputFolder = string(outputFolder);
filePrefix = string(filePrefix);

% Read and validate every output before writing any files.
signals = cell(1, 25);
for port = 1:25
    signals{port} = readSignal(yout, port);
end
pseudoCount = size(signals{10}.data, 2);
widths = [3, 3, 1, 1, 36, 3, 9, 18, 3, ...
    pseudoCount, 6*pseudoCount, 9*pseudoCount, ...
    18*pseudoCount, 36*pseudoCount, ...
    3, 1, 1, 1, 1, 1, 1, 3, 1, 1, 1];
for port = 1:25
    assert(size(signals{port}.data, 2) == widths(port), ...
        'saveLinearizedParameterFlowSimulationCSVs:WrongSignalWidth', ...
        'Output %d has %d components; expected %d.', ...
        port, size(signals{port}.data, 2), widths(port));
end
for port = 11:14
    assert(isequal(signals{10}.time, signals{port}.time), ...
        'saveLinearizedParameterFlowSimulationCSVs:TimeMismatch', ...
        'Pseudotime outputs 10 and %d must have matching timestamps.', port);
end

if ~isfolder(outputFolder)
    mkdir(outputFolder);
end
files = struct;
stateColumns = {'X_m', 'Y_m', 'Z_m', 'VX_mps', 'VY_mps', 'VZ_mps'};
measurementColumns = {'Range_m', 'Azimuth_rad', 'Elevation_rad'};

% Standard CSV schema matches the range/angle EKF exporter.
writeGroup('truth', [15, 22], stateColumns);
writeGroup('filtered', [1, 2], stateColumns);
writeGroup('measurements', 19:21, measurementColumns);
writeGroup('ideal_measurements', 23:25, measurementColumns);
writeGroup('outlier_flags', 16:18, ...
    {'RangeOutlier', 'AzimuthOutlier', 'ElevationOutlier'});
writeGroup('meas_update_bool', 3, {'MeasUpdateBool'});
writeGroup('has_initial_measurement', 4, {'HasInitialMeasurement'});
writeGroup('innovation', 6, measurementColumns);
writeGroup('post_fit_residual', 9, measurementColumns);
writeGroup('state_covariance', 5, matrixNames('P', 6, 6));
writeGroup('innovation_covariance', 7, matrixNames('S', 3, 3));
writeGroup('gain', 8, matrixNames('K', 6, 3));

% Retain sample order and MATLAB's column-wise matrix element order.
valid = isfinite(signals{10}.data);
keys = zeros(nnz(valid), 3);
cursor = 0;
for sample = 1:size(valid, 1)
    steps = find(valid(sample, :));
    for step = steps
        cursor = cursor + 1;
        keys(cursor, :) = [signals{10}.time(sample), step-1, ...
            signals{10}.data(sample, step)];
    end
end
keyColumns = {'Time_s', 'PseudoIndex', 'PseudoTime'};
writeValues('pseudo_time', keys, keyColumns);
writeHistory('pseudo_state', 11, 6, ...
    {'State_X', 'State_Y', 'State_Z', 'State_VX', 'State_VY', 'State_VZ'});
writeHistory('pseudo_innovation_covariance', 12, 9, ...
    matrixNames('S', 3, 3));
writeHistory('pseudo_gain', 13, 18, matrixNames('K', 6, 3));
writeHistory('pseudo_state_covariance', 14, 36, matrixNames('P', 6, 6));

    function writeGroup(label, ports, columnNames)
        time = signals{ports(1)}.time;
        values = signals{ports(1)}.data;
        for portIndex = 2:numel(ports)
            signal = signals{ports(portIndex)};
            [commonTime, previousRows, currentRows] = ...
                intersect(time, signal.time, 'stable');
            assert(~isempty(commonTime), ...
                'saveLinearizedParameterFlowSimulationCSVs:NoSharedTime', ...
                'No shared timestamps in %s at output %d.', ...
                label, ports(portIndex));
            time = commonTime;
            values = [values(previousRows, :), ...
                signal.data(currentRows, :)];
        end
        writeValues(label, [time, values], [{'Time_s'}, columnNames]);
    end

    function writeHistory(label, port, width, columnNames)
        values = zeros(nnz(valid), width);
        row = 0;
        for sampleIndex = 1:size(valid, 1)
            steps = find(valid(sampleIndex, :));
            for stepIndex = steps
                row = row + 1;
                columns = (stepIndex-1)*width + (1:width);
                values(row, :) = signals{port}.data(sampleIndex, columns);
            end
        end
        writeValues(label, [keys, values], [keyColumns, columnNames]);
    end

    function writeValues(label, values, columnNames)
        filename = fullfile(outputFolder, filePrefix + "_" + label + ".csv");
        result = array2table(values, 'VariableNames', columnNames);
        writetable(result, filename);
        files.(label) = filename;
    end
end

function signal = readSignal(yout, port)
    element = yout.getElement(port);
    if isa(element, 'Simulink.SimulationData.Signal')
        samples = element.Values;
    else
        samples = element;
    end
    assert(isa(samples, 'timeseries'), ...
        'saveLinearizedParameterFlowSimulationCSVs:UnsupportedSignalType', ...
        'Output %d must contain a timeseries.', port);
    time = double(samples.Time(:));
    assert(~isempty(time), ...
        'saveLinearizedParameterFlowSimulationCSVs:EmptySignal', ...
        'Output %d contains no samples.', port);
    if isscalar(time)
        % A single matrix sample may have no explicit trailing time axis.
        rows = reshape(samples.Data, 1, []);
    elseif samples.IsTimeFirst
        rows = reshape(samples.Data, numel(time), []);
    else
        timeDimension = ndims(samples.Data);
        timeFirst = permute(samples.Data, ...
            [timeDimension, 1:timeDimension-1]);
        rows = reshape(timeFirst, numel(time), []);
    end
    signal = struct('time', time, 'data', double(rows));
end

function names = matrixNames(prefix, rowCount, columnCount)
    names = cell(1, rowCount * columnCount);
    index = 0;
    for column = 1:columnCount
        for row = 1:rowCount
            index = index + 1;
            names{index} = sprintf('%s_%d_%d', prefix, row, column);
        end
    end
end
