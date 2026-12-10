function result = compareOrbitalFilterResults(runs, outputFolder, saveFigures)
    % Compare arbitrary KF/PF/EKF/LPF CSV runs on exact shared state timestamps.
    % runs: struct array with fields Name, Folder, Prefix, MeasurementSpace.
    % MeasurementSpace is "Cartesian" or "RangeAngle". No measurement conversion.
    arguments
        runs (1, :) struct
        outputFolder (1, 1) string = "filterComparisonPlots"
        saveFigures (1, 1) logical = true
    end

    assert(numel(runs) >= 2, 'At least two runs are required.');
    n = numel(runs);
    data = cell(1, n);
    errors = cell(1, n);

    summary = table;

    for i = 1:n
        data{i} = loadRun(runs(i));

        if i == 1,
            time = data{i}.time;
        else,
            time = intersect(time, data{i}.time);
        end
    end

    assert(~isempty(time), 'No exact shared state timestamps.');

    for i = 1:n
        d = data{i};
        [~, r] = ismember(time, d.time);
        truth = filterTruthAtTimes(d.truthTime, d.truth, time);
        errors{i} = d.state(r, :) - truth;
        e = errors{i};
        nees = filterQuadraticStatistic(e, d.P(r, :, :));
        row = table(string(runs(i).Name), string(runs(i).MeasurementSpace), ...
            sqrt(mean(sum(e(:, 1:3).^2, 2))), sqrt(mean(sum(e(:, 4:6).^2, 2))), ...
            mean(nees, 'omitnan'), mean(d.NIS(d.NISTime >= time(1) & d.NISTime <= time(end)), 'omitnan'), d.measurementDimension, ...
            'VariableNames', {'Filter', 'MeasurementSpace', 'PositionRMSE_m', ...
            'VelocityRMSE_mps', 'MeanRawNEES', 'MeanRawNIS', 'NISNominalMean'});

        for c = 1:6,
            row.(sprintf('Component%dRMSE', c)) = sqrt(mean(e(:, c).^2));
        end

        summary = [summary;row]; %#ok<AGROW>
    end

    pairs = table;
    differences = cell(n);

    for i = 1:n - 1
        for j = i + 1:n
            a = data{i};
            b = data{j};
            [~, ra] = ismember(time, a.time);
            [~, rb] = ismember(time, b.time);
            delta = b.state(rb, :) - a.state(ra, :);
            differences{i, j} = delta;
            sameSpace = strcmpi(runs(i).MeasurementSpace, runs(j).MeasurementSpace);
            sameTruth = isequaln(a.truthTime, b.truthTime) && isequaln(a.truth, b.truth);
            sameCoverage = isequal(a.time, b.time);
            sameMeasurements = sameSpace && isequaln(a.measurements, b.measurements) && isequaln(a.ideal, b.ideal);
            sameOutliers = sameSpace && ~isempty(a.outliers) && isequaln(a.outliers, b.outliers);
            sameInitial = isequaln(a.time(1), b.time(1)) && isequaln(a.state(1, :), b.state(1, :)) && ...
                isequaln(a.P(1, :, :), b.P(1, :, :));
            sameUpdates = isequaln(a.updates, b.updates);
            matched = sameSpace && sameTruth && sameCoverage && sameMeasurements && sameOutliers && sameInitial && sameUpdates;
            pair = table(string(runs(i).Name), string(runs(j).Name), sameSpace, ...
                sameTruth, sameCoverage, sameMeasurements, sameOutliers, sameInitial, sameUpdates, matched, ...
                sqrt(mean(sum(delta(:, 1:3).^2, 2))), sqrt(mean(sum(delta(:, 4:6).^2, 2))), ...
                max(vecnorm(delta(:, 1:3), 2, 2)), max(vecnorm(delta(:, 4:6), 2, 2)), ...
                'VariableNames', {'First', 'Second', 'SameMeasurementSpace', 'SameTruth', ...
                'SameTimeCoverage', 'SameMeasurements', 'SameOutliers', 'SameInitialCondition', ...
                'SameUpdateSchedule', 'Matched', 'PositionDifferenceRMS_m', 'VelocityDifferenceRMS_mps', ...
                'MaxPositionDifference_m', 'MaxVelocityDifference_mps'});

            pairs = [pairs;pair]; %#ok<AGROW>
        end
    end

    result = struct('summary', summary, 'pairs', pairs, 'time', time, ...
        'errors', {errors}, 'differences', {differences});

    if ~saveFigures,
        return;
    end

    if ~isfolder(outputFolder),
        mkdir(outputFolder);
    end

    writetable(summary, fullfile(outputFolder, 'orbital_filter_summary.csv'));
    writetable(pairs, fullfile(outputFolder, 'orbital_filter_matching.csv'));

    labels = ["X (m)", "Y (m)", "Z (m)", "VX (m/s)", "VY (m/s)", "VZ (m/s)"];
    f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1400 900]);
    tiledlayout(3, 2);

    for c = 1:6
        nexttile;
        hold on;

        for i = 1:n,
            plot(time / 3600, errors{i}(:, c), 'DisplayName', runs(i).Name);
        end

        ylabel(labels(c));
        xlabel('Time (hours)');
        grid on;
        legend('Location', 'best');
    end

    exportgraphics(f, fullfile(outputFolder, 'component_errors.png'));
    close(f);
    f = figure('Visible', 'off', 'Color', 'w');
    tiledlayout(2, 1);
    nexttile;
    bar(categorical(summary.Filter), summary.PositionRMSE_m);
    ylabel('Position RMSE (m)');
    nexttile;
    bar(categorical(summary.Filter), summary.VelocityRMSE_mps);
    ylabel('Velocity RMSE (m/s)');
    exportgraphics(f, fullfile(outputFolder, 'rmse.png'));
    close(f);
    f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1400 900]);
    tiledlayout(3, 2);

    for c = 1:6
        nexttile;
        hold on;

        for i = 1:n - 1
            for j = i + 1:n
                plot(time / 3600, differences{i, j}(:, c), 'DisplayName', string(runs(j).Name) + " - " + string(runs(i).Name));
            end
        end

        ylabel(labels(c));
        xlabel('Time (hours)');
        legend('Location', 'best');
        grid on;
    end

    exportgraphics(f, fullfile(outputFolder, 'output_differences.png'));
    close(f);
    f = figure('Visible', 'off', 'Color', 'w');
    tiledlayout(2, 1);
    nexttile;
    bar(categorical(summary.Filter), summary.MeanRawNEES);
    yline(6);
    ylabel('Mean raw NEES');
    nexttile;
    bar(categorical(summary.Filter), summary.MeanRawNIS ./ summary.NISNominalMean);
    yline(1);
    ylabel('Mean NIS / measurement dimension');
    exportgraphics(f, fullfile(outputFolder, 'consistency.png'));
    close(f);
end

function d = loadRun(run)
    folder = string(run.Folder);
    prefix = string(run.Prefix);
    truth = read('truth');

    filtered = read('filtered');
    update = read('meas_update_bool');
    init = read('has_initial_measurement');
    P = read('state_covariance');
    nu = read('innovation');
    S = read('innovation_covariance');
    assert(isequal(filtered.Time_s, update.Time_s, init.Time_s, P.Time_s, nu.Time_s, S.Time_s));
    keep = init{:, 2}>0.5;
    assert(any(keep), 'No initialized states.');
    columns = {'X_m', 'Y_m', 'Z_m', 'VX_mps', 'VY_mps', 'VZ_mps'};
    d.time = filtered.Time_s(keep);
    d.state = filtered{keep, columns};
    d.truthTime = truth.Time_s;
    d.truth = truth{:, columns};
    d.P = reshape(P{keep, 2:end}, nnz(keep), 6, 6);
    attempt = update{:, 2}>0.5 & keep;
    attempt(find(keep, 1)) = false;

    m = width(nu) - 1;
    d.measurementDimension = m;
    d.NIS = filterQuadraticStatistic(nu{attempt, 2:end}, reshape(S{attempt, 2:end}, nnz(attempt), m, m));
    d.NISTime = filtered.Time_s(attempt);
    d.updates = update;

    if strcmpi(run.MeasurementSpace, 'RangeAngle')
        d.measurements = read('measurements');
        d.ideal = read('ideal_measurements');
    else
        assert(strcmpi(run.MeasurementSpace, 'Cartesian'), 'Unknown measurement space.');
        d.measurements = read('noisy');
        d.ideal = truth;
    end

    file = fullfile(folder, prefix + '_outlier_flags.csv');

    if isfile(file),
        d.outliers = readtable(file);
    else,
        d.outliers = [];
    end

    function t = read(label)
        t = readtable(fullfile(folder, prefix + '_' + label + '.csv'));
    end
end
