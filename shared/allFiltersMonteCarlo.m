function summary = allFiltersMonteCarlo(id, numberOfRuns, options)
    % Sequential trials retain compact comparison metrics by default.
    % Equal trial seeds use the same per-channel streams and outlier events.
    % SaveTrialCSVs=false still exports one trial temporarily to calculate its
    % metrics, then removes that trial folder after summary.csv is updated.
    arguments
        id (1, 1) string
        numberOfRuns (1, 1) double {mustBeInteger, mustBePositive}
        options.BaseSeed (1, 1) double {mustBeInteger, mustBeNonnegative} = 10000
        options.StopTime (1, 1) string = ""
        options.ResultsFolder (1, 1) string = ""
        options.MakePlots (1, 1) logical = true
        options.SaveTrialCSVs (1, 1) logical = false
    end

    setupFilteringPaths();
    entry = allFiltersEntry(id);
    assert(options.BaseSeed + 1000 * (numberOfRuns - 1) <= 2^32 - 3002, ...
        'AllFilters:SeedRange', 'Requested seeds exceed the supported range.');

    parent = string(options.ResultsFolder);

    if strlength(parent) == 0,
        parent = fullfile(entry.results, 'monte_carlo');
    end

    if ~isfolder(parent),
        mkdir(parent);
    end

    batch = string(tempname(parent));
    mkdir(batch);

    metadata = struct('Filter', id, 'SourceCommit', entry.sourceCommit, ...
        'BaseSeed', options.BaseSeed, 'RequestedRuns', numberOfRuns, ...
        'StopTimeOverride', options.StopTime, ...
        'SaveTrialCSVs', options.SaveTrialCSVs, ...
        'SeedPolicy', 'Seed plus physical-channel offsets (see pairedRandomSeedOffset); all outlier flags share Seed+3001 across families. Initialization uses Seed+900.');
    fid = fopen(fullfile(batch, 'metadata.json'), 'w');
    assert(fid >= 0, 'Could not write batch metadata.');
    fprintf(fid, '%s', jsonencode(metadata, PrettyPrint = true));
    fclose(fid);

    Run = (1:numberOfRuns)';
    Seed = options.BaseSeed + 1000 * (Run - 1);
    Success = false(numberOfRuns, 1);
    PositionRMSE_m = nan(numberOfRuns, 1);
    VelocityRMSE_mps = nan(numberOfRuns, 1);
    MaxPositionError_m = nan(numberOfRuns, 1);
    CorrectInclusions = nan(numberOfRuns, 1);
    FalsePositiveInclusions = nan(numberOfRuns, 1);
    CorrectExclusions = nan(numberOfRuns, 1);
    FalseNegativeInclusions = nan(numberOfRuns, 1);
    ErrorMessage = strings(numberOfRuns, 1);
    RunFolder = strings(numberOfRuns, 1);

    for k = 1:numberOfRuns
        RunFolder(k) = fullfile(batch, sprintf('run_%04d', k));

        try
            allFiltersRun(id, StopTime = options.StopTime, ResultsFolder = RunFolder(k), ...
                Seed = Seed(k), MakePlots = false);
            csvFolder = fullfile(RunFolder(k), 'csv');
            truth = readtable(fullfile(csvFolder, string(entry.model) + "_truth.csv"));
            estimate = readtable(fullfile(csvFolder, string(entry.model) + "_filtered.csv"));
            columns = {'X_m', 'Y_m', 'Z_m', 'VX_mps', 'VY_mps', 'VZ_mps'};
            actual = filterTruthAtTimes(truth.Time_s, truth{:, columns}, estimate.Time_s);
            errors = estimate{:, columns} - actual;
            assert(all(isfinite(errors), 'all'), 'AllFilters:Nonfinite', 'Nonfinite state errors.');
            PositionRMSE_m(k) = sqrt(mean(sum(errors(:, 1:3).^2, 2)));
            VelocityRMSE_mps(k) = sqrt(mean(sum(errors(:, 4:6).^2, 2)));
            MaxPositionError_m(k) = max(vecnorm(errors(:, 1:3), 2, 2));

            counts = monteCarloDecisionCounts(csvFolder);
            CorrectInclusions(k) = counts(1);
            FalsePositiveInclusions(k) = counts(2);
            CorrectExclusions(k) = counts(3);
            FalseNegativeInclusions(k) = counts(4);
            Success(k) = true;
        catch exception
            ErrorMessage(k) = string(exception.message);
        end

        summary = table(Run, Seed, Success, PositionRMSE_m, VelocityRMSE_mps, ...
            MaxPositionError_m, CorrectInclusions, FalsePositiveInclusions, ...
            CorrectExclusions, FalseNegativeInclusions, ErrorMessage, RunFolder);

        writetable(summary(1:k, :), fullfile(batch, 'summary.csv'));

        if ~options.SaveTrialCSVs && isfolder(RunFolder(k))
            assert(string(fileparts(RunFolder(k))) == batch, ...
                'AllFilters:CleanupPath', 'Refusing to remove an unexpected trial folder.');
            [removed, message] = rmdir(RunFolder(k), 's');

            if ~removed
                warning('AllFilters:TrialCleanup', ...
                    'Could not remove temporary trial files in %s: %s', ...
                    RunFolder(k), message);
            end
        end
    end

    requested = numberOfRuns;
    completed = nnz(Success);
    failed = requested - completed;
    meanPosition = mean(PositionRMSE_m(Success));
    meanVelocity = mean(VelocityRMSE_mps(Success));
    writetable(table(requested, completed, failed, meanPosition, meanVelocity), ...
        fullfile(batch, 'aggregate.csv'));

    if options.MakePlots
        f = figure('Visible', 'off');
        figureCleanup = onCleanup(@() close(f));
        tiledlayout(2, 1);
        nexttile;
        plot(Run, PositionRMSE_m, 'o-');
        ylabel('Position RMSE (m)');
        grid on;
        nexttile;
        plot(Run, VelocityRMSE_mps, 'o-');
        ylabel('Velocity RMSE (m/s)');
        xlabel('Run');
        grid on;
        exportgraphics(f, fullfile(batch, 'rmse.png'));
    end

    fprintf('Monte Carlo: %d/%d completed. Results: %s\n', completed, requested, batch);
end
