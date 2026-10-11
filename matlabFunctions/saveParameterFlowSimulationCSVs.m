function files = saveParameterFlowSimulationCSVs( ...
        simulationOutput, outputFolder, filePrefix)
%SAVEPARAMETERFLOWSIMULATIONCSVS Save Parameter Flow results and histories.
%
%   The first fourteen root outputs use the common filter CSV schema. Ports
%   15 through 19 are fixed-size pseudotime histories. Optional ports 20 and
%   21 contain the position and velocity outlier flags and are saved by the
%   common filter saver. Pseudotime histories are written in long form with
%   one row per simulation update and pseudotime index. Rows containing the
%   NaN non-update placeholders are omitted.

    arguments
        simulationOutput
        outputFolder (1,1) string = "filterSimulationResults"
        filePrefix (1,1) string = "parameter_flow"
    end

    yout = getOutputDataset(simulationOutput);
    outputCount = numElements(yout);
    if outputCount ~= 19 && outputCount ~= 21
        error('saveParameterFlowSimulationCSVs:UnexpectedOutputCount', ...
            ['Expected the nineteen-output Parameter Flow layout or the ' ...
             'twenty-one-output layout with outlier flags. Found %d ' ...
             'dataset elements instead.'], outputCount);
    end

    % Reuse the common state and final-diagnostic schema for ports 1:14.
    files = saveFilterSimulationCSVs(yout, outputFolder, filePrefix);

    pseudoTime = getFlatSignal(yout, 15, 'pseudotime');
    pseudoState = getFlatSignal(yout, 16, 'pseudotime state');
    pseudoInnovationCovar = getFlatSignal( ...
        yout, 17, 'pseudotime innovation covariance');
    pseudoGain = getFlatSignal(yout, 18, 'pseudotime gain');
    pseudoStateCovar = getFlatSignal( ...
        yout, 19, 'pseudotime state covariance');

    requireMatchingTime(pseudoTime.time, pseudoState.time, ...
        'pseudotime', 'pseudotime state');
    requireMatchingTime(pseudoTime.time, pseudoInnovationCovar.time, ...
        'pseudotime', 'pseudotime innovation covariance');
    requireMatchingTime(pseudoTime.time, pseudoGain.time, ...
        'pseudotime', 'pseudotime gain');
    requireMatchingTime(pseudoTime.time, pseudoStateCovar.time, ...
        'pseudotime', 'pseudotime state covariance');

    pseudoCount = size(pseudoTime.data, 2);
    requireWidth(pseudoState, 6*pseudoCount, 'pseudotime state');
    requireWidth(pseudoInnovationCovar, 36*pseudoCount, ...
        'pseudotime innovation covariance');
    requireWidth(pseudoGain, 36*pseudoCount, 'pseudotime gain');
    requireWidth(pseudoStateCovar, 36*pseudoCount, ...
        'pseudotime state covariance');

    valid = isfinite(pseudoTime.data);
    keys = buildLongKeys(pseudoTime, valid);
    stateValues = vectorHistoryToLong(pseudoState.data, valid, 6);
    innovationCovarValues = matrixHistoryToLong( ...
        pseudoInnovationCovar.data, valid, 6);
    gainValues = matrixHistoryToLong(pseudoGain.data, valid, 6);
    stateCovarValues = matrixHistoryToLong( ...
        pseudoStateCovar.data, valid, 6);

    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end

    files.pseudoTime = fullfile(outputFolder, ...
        filePrefix + "_pseudo_time.csv");
    files.pseudoState = fullfile(outputFolder, ...
        filePrefix + "_pseudo_state.csv");
    files.pseudoInnovationCovar = fullfile(outputFolder, ...
        filePrefix + "_pseudo_innovation_covariance.csv");
    files.pseudoGain = fullfile(outputFolder, ...
        filePrefix + "_pseudo_gain.csv");
    files.pseudoStateCovar = fullfile(outputFolder, ...
        filePrefix + "_pseudo_state_covariance.csv");

    writetable(keys, files.pseudoTime);
    writetable(appendValues(keys, stateValues, ...
        stateVariableNames('State')), files.pseudoState);
    writetable(appendValues(keys, innovationCovarValues, ...
        matrixVariableNames('S')), files.pseudoInnovationCovar);
    writetable(appendValues(keys, gainValues, ...
        matrixVariableNames('K')), files.pseudoGain);
    writetable(appendValues(keys, stateCovarValues, ...
        matrixVariableNames('P')), files.pseudoStateCovar);
end

function yout = getOutputDataset(simulationOutput)
    if isa(simulationOutput, 'Simulink.SimulationData.Dataset')
        yout = simulationOutput;
        return;
    end
    if isa(simulationOutput, 'Simulink.SimulationOutput')
        available = string(who(simulationOutput));
        if ~any(available == "yout")
            error('saveParameterFlowSimulationCSVs:MissingYout', ...
                'The SimulationOutput does not contain yout.');
        end
        yout = get(simulationOutput, 'yout');
        if isa(yout, 'Simulink.SimulationData.Dataset')
            return;
        end
    end
    error('saveParameterFlowSimulationCSVs:UnsupportedInput', ...
        ['The first input must be a Simulink.SimulationOutput or a ' ...
         'Simulink.SimulationData.Dataset.']);
end

function signal = getFlatSignal(yout, index, description)
    element = yout.getElement(index);
    if isa(element, 'Simulink.SimulationData.Signal')
        values = element.Values;
    else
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
        error('saveParameterFlowSimulationCSVs:UnsupportedSignalType', ...
            '%s must be stored as a timeseries or timetable.', description);
    end

    sampleCount = numel(time);
    if sampleCount == 1
        data = reshape(data, 1, []);
    elseif size(data, 1) == sampleCount
        data = reshape(data, sampleCount, []);
    elseif size(data, ndims(data)) == sampleCount
        order = [ndims(data), 1:(ndims(data)-1)];
        data = reshape(permute(data, order), sampleCount, []);
    else
        error('saveParameterFlowSimulationCSVs:SampleCountMismatch', ...
            'Cannot match %s dimensions to its %d time samples.', ...
            description, sampleCount);
    end
    signal = struct('time', time, 'data', double(data));
end

function requireWidth(signal, expectedWidth, description)
    if size(signal.data, 2) ~= expectedWidth
        error('saveParameterFlowSimulationCSVs:WrongSignalWidth', ...
            '%s has %d components; expected %d.', ...
            description, size(signal.data, 2), expectedWidth);
    end
end

function keys = buildLongKeys(pseudoTime, valid)
    rowCount = nnz(valid);
    simulationTime = zeros(rowCount, 1);
    pseudoIndex = zeros(rowCount, 1);
    lambda = zeros(rowCount, 1);
    cursor = 0;
    for sampleIndex = 1:size(valid, 1)
        steps = find(valid(sampleIndex,:));
        count = numel(steps);
        rows = cursor + (1:count);
        simulationTime(rows) = pseudoTime.time(sampleIndex);
        pseudoIndex(rows) = steps - 1;
        lambda(rows) = pseudoTime.data(sampleIndex, steps);
        cursor = cursor + count;
    end
    keys = table(simulationTime, pseudoIndex, lambda, ...
        'VariableNames', {'Time_s', 'PseudoIndex', 'PseudoTime'});
end

function output = vectorHistoryToLong(flatData, valid, vectorWidth)
    output = zeros(nnz(valid), vectorWidth);
    cursor = 0;
    for sampleIndex = 1:size(valid, 1)
        steps = find(valid(sampleIndex,:));
        for step = steps
            cursor = cursor + 1;
            columns = (step-1)*vectorWidth + (1:vectorWidth);
            output(cursor,:) = flatData(sampleIndex, columns);
        end
    end
end

function output = matrixHistoryToLong(flatData, valid, matrixWidth)
    output = vectorHistoryToLong(flatData, valid, matrixWidth^2);
end

function outputTable = appendValues(keys, values, variableNames)
    valueTable = array2table(values, ...
        'VariableNames', cellstr(variableNames));
    outputTable = [keys, valueTable];
end

function names = stateVariableNames(prefix)
    stateNames = ["X", "Y", "Z", "VX", "VY", "VZ"];
    names = string(prefix) + "_" + stateNames;
end

function names = matrixVariableNames(prefix)
    names = strings(1, 36);
    index = 0;
    for column = 1:6
        for row = 1:6
            index = index + 1;
            names(index) = string(prefix) + "_" + row + "_" + column;
        end
    end
end

function requireMatchingTime(firstTime, secondTime, firstName, secondName)
    scale = max(1, max(abs([firstTime; secondTime])));
    tolerance = 100 * eps(scale);
    if numel(firstTime) ~= numel(secondTime) || ...
            any(abs(firstTime - secondTime) > tolerance)
        error('saveParameterFlowSimulationCSVs:TimeMismatch', ...
            '%s and %s do not have matching time samples.', ...
            firstName, secondName);
    end
end
