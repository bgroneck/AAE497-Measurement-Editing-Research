function files = saveFilterSimulationCSVs(simulationOutput, outputFolder, filePrefix)
%SAVEFILTERSIMULATIONCSVS Save a filter simulation's nine outputs as CSVs.
%
%   files = saveFilterSimulationCSVs(simOut, outputFolder, filePrefix)
%   extracts the root-level output dataset from SIMOUT and writes three
%   files:
%
%       <filePrefix>_truth.csv
%       <filePrefix>_noisy.csv
%       <filePrefix>_filtered.csv
%
%   Each CSV contains:
%
%       Time_s, X_m, Y_m, Z_m, VX_mps, VY_mps, VZ_mps,
%       AX_mps2, AY_mps2, AZ_mps2
%
%   SIMULATIONOUTPUT can be either:
%       * a Simulink.SimulationOutput containing yout, or
%       * the yout Simulink.SimulationData.Dataset itself.
%
%   The expected nine-port order in the current models is:
%       1 filtered position       6 noisy acceleration
%       2 filtered velocity       7 truth position
%       3 filtered acceleration   8 truth velocity
%       4 noisy position          9 truth acceleration
%       5 noisy velocity
%
%   The currently saved Kalman model contains a tenth root outport because
%   port 6 is attached to a commented J2GravModel1 block. That specific
%   ten-port layout is recognized and port 6 is ignored automatically.
%
%   Example, after running a model with workspace output SIMOUT:
%
%       files = saveFilterSimulationCSVs( ...
%           simOut, "results", "parameter_flow");

    arguments
        simulationOutput
        outputFolder (1,1) string = "filterSimulationResults"
        filePrefix (1,1) string = "filter"
    end

    yout = getOutputDataset(simulationOutput);
    portIndices = resolvePortIndices(yout);

    filteredPosition = getVectorSignal(yout, portIndices(1), ...
        "filtered position");
    filteredVelocity = getVectorSignal(yout, portIndices(2), ...
        "filtered velocity");
    filteredAcceleration = getVectorSignal(yout, portIndices(3), ...
        "filtered acceleration");
    noisyPosition = getVectorSignal(yout, portIndices(4), ...
        "noisy position");
    noisyVelocity = getVectorSignal(yout, portIndices(5), ...
        "noisy velocity");
    noisyAcceleration = getVectorSignal(yout, portIndices(6), ...
        "noisy acceleration");
    truthPosition = getVectorSignal(yout, portIndices(7), ...
        "truth position");
    truthVelocity = getVectorSignal(yout, portIndices(8), ...
        "truth velocity");
    truthAcceleration = getVectorSignal(yout, portIndices(9), ...
        "truth acceleration");

    truthTable = combineStateSignals( ...
        truthPosition, truthVelocity, truthAcceleration, "truth");
    noisyTable = combineStateSignals( ...
        noisyPosition, noisyVelocity, noisyAcceleration, "noisy");
    filteredTable = combineStateSignals( ...
        filteredPosition, filteredVelocity, filteredAcceleration, ...
        "filtered");

    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end

    files = struct( ...
        'truth', fullfile(outputFolder, filePrefix + "_truth.csv"), ...
        'noisy', fullfile(outputFolder, filePrefix + "_noisy.csv"), ...
        'filtered', fullfile(outputFolder, filePrefix + "_filtered.csv"));

    writetable(truthTable, files.truth);
    writetable(noisyTable, files.noisy);
    writetable(filteredTable, files.filtered);
end

function yout = getOutputDataset(simulationOutput)
    if isa(simulationOutput, 'Simulink.SimulationData.Dataset')
        yout = simulationOutput;
        return;
    end

    if isa(simulationOutput, 'Simulink.SimulationOutput')
        available = string(who(simulationOutput));
        if ~any(available == "yout")
            error('saveFilterSimulationCSVs:MissingYout', ...
                ['The SimulationOutput does not contain yout. Enable ' ...
                 'model output saving with Dataset format.']);
        end
        yout = get(simulationOutput, 'yout');
        if ~isa(yout, 'Simulink.SimulationData.Dataset')
            error('saveFilterSimulationCSVs:WrongYoutType', ...
                'yout must use the Simulink Dataset save format.');
        end
        return;
    end

    error('saveFilterSimulationCSVs:UnsupportedInput', ...
        ['The first input must be a Simulink.SimulationOutput or a ' ...
         'Simulink.SimulationData.Dataset.']);
end

function indices = resolvePortIndices(yout)
    count = numElements(yout);
    if count == 9
        indices = 1:9;
        return;

    else
        error('saveFilterSimulationCSVs:UnexpectedOutputCount', ...
        ['Expected the current nine-output layout. Found %d dataset ' ...
         'elements instead.'], count);
    end

end

function signal = getVectorSignal(yout, index, description)
    element = yout.getElement(index);
    if isa(element, 'Simulink.SimulationData.Signal')
        values = element.Values;
    else
        % Dataset elements created directly from a timeseries or timetable
        % are returned as that value instead of a Signal wrapper.
        values = element;
    end

    if isa(values, 'timeseries')
        time = double(values.Time(:));
        data = values.Data;
    elseif istimetable(values)
        time = seconds(values.Properties.RowTimes - ...
            values.Properties.RowTimes(1));
        data = values.Variables;
    else
        error('saveFilterSimulationCSVs:UnsupportedSignalType', ...
            '%s must be stored as a timeseries or timetable.', description);
    end

    data = orientSamplesByRow(data, numel(time), description);
    if size(data, 2) ~= 3
        error('saveFilterSimulationCSVs:WrongSignalWidth', ...
            '%s has %d components; expected a three-element vector.', ...
            description, size(data, 2));
    end

    signal = struct('time', time, 'data', double(data));
end

function data = orientSamplesByRow(data, sampleCount, description)
    data = squeeze(data);

    if sampleCount == 1 && numel(data) == 3
        data = reshape(data, 1, 3);
        return;
    end

    if size(data, 1) == sampleCount
        data = reshape(data, sampleCount, []);
        return;
    end

    if size(data, ndims(data)) == sampleCount
        order = [ndims(data), 1:(ndims(data)-1)];
        data = reshape(permute(data, order), sampleCount, []);
        return;
    end

    error('saveFilterSimulationCSVs:SampleCountMismatch', ...
        'Cannot match %s data dimensions to its %d time samples.', ...
        description, sampleCount);
end

function outputTable = combineStateSignals(position, velocity, acceleration, label)
    requireMatchingTime(position.time, velocity.time, ...
        label + " position", label + " velocity");
    requireMatchingTime(position.time, acceleration.time, ...
        label + " position", label + " acceleration");

    outputTable = array2table( ...
        [position.time, position.data, velocity.data, acceleration.data], ...
        'VariableNames', {'Time_s', 'X_m', 'Y_m', 'Z_m', ...
        'VX_mps', 'VY_mps', 'VZ_mps', ...
        'AX_mps2', 'AY_mps2', 'AZ_mps2'});
end

function requireMatchingTime(firstTime, secondTime, firstName, secondName)
    scale = max(1, max(abs([firstTime; secondTime])));
    tolerance = 100 * eps(scale);
    if numel(firstTime) ~= numel(secondTime) || ...
            any(abs(firstTime - secondTime) > tolerance)
        error('saveFilterSimulationCSVs:TimeMismatch', ...
            ['%s and %s do not have matching time samples. No automatic ' ...
             'interpolation was applied.'], firstName, secondName);
    end
end
