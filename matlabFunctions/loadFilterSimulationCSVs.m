function results = loadFilterSimulationCSVs( ...
        outputFolder, filePrefix, removeFirstDataPoint)
%LOADFILTERSIMULATIONCSVS Load CSVs written by saveFilterSimulationCSVs.
%
%   results = loadFilterSimulationCSVs( ...
%       outputFolder, filePrefix, removeFirstDataPoint)
%   returns a struct containing truth, noisy, and filtered results. Each
%   result has these fields:
%
%       table           Complete imported table
%       time            N-by-1 time vector, seconds
%       position        N-by-3 position matrix, meters
%       velocity        N-by-3 velocity matrix, meters/second
%       acceleration    N-by-3 acceleration matrix when saved, otherwise []
%
%   When <filePrefix>_outlier_flags.csv exists, RESULTS.OUTLIERS contains
%   the position and velocity outlier flags at their measurement times.
%
%   When REMOVEFIRSTDATAPOINT is true, the first row is removed from the
%   filtered results. The truth and noisy data retain their valid initial
%   sample. This removes the filter-initialization output without discarding
%   the reference data at time zero. The default is false.
%
%   Example in another MATLAB script:
%
%       data = loadFilterSimulationCSVs( ...
%           "results", "parameter_flow", true);
%       positionError = data.filtered.position - data.truth.position;
%       plot(data.filtered.time, positionError);

    arguments
        outputFolder (1,1) string = "filterSimulationResults"
        filePrefix (1,1) string = "filter"
        removeFirstDataPoint (1,1) logical = false
    end

    groups = ["truth", "noisy", "filtered"];
    requiredVariables = ["Time_s", "X_m", "Y_m", "Z_m", ...
        "VX_mps", "VY_mps", "VZ_mps"];
    accelerationVariables = ["AX_mps2", "AY_mps2", "AZ_mps2"];

    results = struct;
    for group = groups
        file = fullfile(outputFolder, filePrefix + "_" + group + ".csv");
        if ~isfile(file)
            error('loadFilterSimulationCSVs:MissingFile', ...
                'Required results file does not exist: %s', file);
        end

        imported = readtable(file, 'VariableNamingRule', 'preserve');
        actualVariables = string(imported.Properties.VariableNames);
        if ~all(ismember(requiredVariables, actualVariables))
            missing = requiredVariables(~ismember( ...
                requiredVariables, actualVariables));
            error('loadFilterSimulationCSVs:MissingColumns', ...
                'File %s is missing columns: %s', ...
                file, strjoin(missing, ', '));
        end

        accelerationPresent = ismember(accelerationVariables, actualVariables);
        if any(accelerationPresent) && ~all(accelerationPresent)
            error('loadFilterSimulationCSVs:IncompleteAcceleration', ...
                'File %s must contain all three acceleration columns or none.', ...
                file);
        end

        if removeFirstDataPoint && group == "filtered"
            if height(imported) < 2
                error('loadFilterSimulationCSVs:InsufficientRows', ...
                    ['Cannot remove the first filtered data point from ' ...
                     '%s because it has fewer than two rows.'], file);
            end
            imported(1,:) = [];
        end

        entry = struct;
        entry.table = imported;
        entry.time = imported{:, "Time_s"};
        entry.position = imported{:, ["X_m", "Y_m", "Z_m"]};
        entry.velocity = imported{:, ["VX_mps", "VY_mps", "VZ_mps"]};
        if all(accelerationPresent)
            entry.acceleration = imported{:, accelerationVariables};
        else
            entry.acceleration = [];
        end
        entry.file = file;
        results.(group) = entry;
    end

    outlierFile = fullfile(outputFolder, ...
        filePrefix + "_outlier_flags.csv");
    if isfile(outlierFile)
        imported = readtable(outlierFile, ...
            'VariableNamingRule', 'preserve');
        requiredOutlierVariables = ["Time_s", "PositionOutlier", ...
            "VelocityOutlier"];
        actualVariables = string(imported.Properties.VariableNames);
        if ~all(ismember(requiredOutlierVariables, actualVariables))
            missing = requiredOutlierVariables(~ismember( ...
                requiredOutlierVariables, actualVariables));
            error('loadFilterSimulationCSVs:MissingOutlierColumns', ...
                'File %s is missing columns: %s', ...
                outlierFile, strjoin(missing, ', '));
        end
        results.outliers = struct( ...
            'table', imported, ...
            'time', imported{:, "Time_s"}, ...
            'position', logical(imported{:, "PositionOutlier"}), ...
            'velocity', logical(imported{:, "VelocityOutlier"}), ...
            'file', outlierFile);
    else
        results.outliers = [];
    end
end
