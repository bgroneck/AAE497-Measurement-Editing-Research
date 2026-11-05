function files = saveEKFSimulationCSVs(simulationOutput, outputFolder, filePrefix)
% Export the 20-port orbital EKF model to one CSV per signal group.
% Time_s is elapsed seconds. State and measurement headers include units.
if isa(simulationOutput,'Simulink.SimulationOutput')
    yout = simulationOutput.yout;
else
    yout = simulationOutput;
end
assert(numElements(yout) == 20, 'EKF exporter requires the 20-output model.');
if ~isfolder(outputFolder)
    mkdir(outputFolder);
end
files = struct;
stateColumns = {'X_m', 'Y_m', 'Z_m', 'VX_mps', 'VY_mps', 'VZ_mps'};
measurementColumns = {'Range_m', 'Azimuth_rad', 'Elevation_rad'};

% Cartesian state histories.
writeGroup('truth', [10 17], stateColumns, [3 3]);
writeGroup('filtered', [1 2], stateColumns, [3 3]);

% Measurements and update status.
writeGroup('measurements', [14 15 16], measurementColumns, [1 1 1]);
writeGroup('ideal_measurements', [18 19 20], measurementColumns, [1 1 1]);
writeGroup('outlier_flags', [11 12 13], ...
    {'RangeOutlier', 'AzimuthOutlier', 'ElevationOutlier'}, [1 1 1]);
writeGroup('meas_update_bool', 3, {'MeasUpdateBool'}, 1);
writeGroup('has_initial_measurement', 4, {'HasInitialMeasurement'}, 1);

% Diagnostics on the filter timeline.
writeGroup('innovation', 6, measurementColumns, 3);
writeGroup('post_fit_residual', 9, measurementColumns, 3);
writeGroup('state_covariance', 5, matrixNames('P', 6, 6), 36);
writeGroup('innovation_covariance', 7, matrixNames('S', 3, 3), 9);
writeGroup('gain', 8, matrixNames('K', 6, 3), 18);
    function writeGroup(label, ports, columnNames, portWidths)
        values = [];
        times = [];
        for portIndex = 1:numel(ports)
            port = ports(portIndex);
            signal = yout.getElement(port);
            samples = signal.Values;
            sampleTimes = double(samples.Time(:));
            sampleData = samples.Data;
            if samples.IsTimeFirst
                rows = reshape(sampleData, numel(sampleTimes), []);
            else
                % Move the time dimension first, then flatten each sample.
                timeDimension = ndims(sampleData);
                timeFirst = permute(sampleData, [timeDimension, 1:timeDimension-1]);
                rows = reshape(timeFirst, numel(sampleTimes), []);
            end
            assert(size(rows, 2) == portWidths(portIndex), ...
                'Unexpected width at output %d.', port);
            if portIndex == 1
                times = sampleTimes;
            else
                % Outputs can have different sample rates. Keep shared samples.
                [commonTime, previousRows, currentRows] = intersect(times, sampleTimes, 'stable');
                assert(~isempty(commonTime), ...
                    'No common timestamps in %s at output %d.', label, port);
                times = commonTime;
                values = values(previousRows, :);
                rows = rows(currentRows, :);
            end
            values = [values, double(rows)]; %#ok<AGROW>
        end
        filename = fullfile(outputFolder, string(filePrefix) + "_" + label + ".csv");
        result = array2table([times, values], 'VariableNames', [{'Time_s'}, columnNames]);
        writetable(result, filename);
        files.(label) = filename;
    end
end

function names = matrixNames(prefix, rowCount, columnCount)
    % Match the column order used when flattening each matrix sample.
    names = cell(1, rowCount * columnCount);
    index = 0;
    for column = 1:columnCount
        for row = 1:rowCount
            index = index + 1;
            names{index} = sprintf('%s_%d_%d', prefix, row, column);
        end
    end
end
