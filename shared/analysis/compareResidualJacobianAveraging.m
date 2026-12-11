function result = compareResidualJacobianAveraging(batchFolder, options)
    %COMPARERESIDUALJACOBIANAVERAGING Replay saved LPF_PostMeasEdit candidates.
    % Keep the original trajectory fixed. Compare the implemented final-state H,
    % the initial H, and the arithmetic mean of the N Jacobians USED in the N
    % pseudotime steps (indices 0:N-1; excludes the unused endpoint Jacobian).
    % Rejected candidates are reconstructed from their saved predicted x and P.
    % No simulation/model/source data are modified. This is not a closed-loop run.
    arguments
        batchFolder (1, 1) string
        options.OutputFolder (1, 1) string = ""
        options.MaxRuns (1, 1) double = Inf
        options.PseudoTimeSteps (1, 1) double = 10
        options.Chi2Bound (1, 1) double = 16.266
        options.OutlierRejectionDelay (1, 1) double = 10
        options.MeasNoiseSD (1, 3) double = [1000, 0.00014286, 0.00014286]
    end

    assert(isfolder(batchFolder), 'Batch folder not found.');

    if options.OutputFolder == ""
        repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
        options.OutputFolder = fullfile(repoRoot, 'comparisons', 'residual_jacobian_average');
    end

    if ~isfolder(options.OutputFolder),
        mkdir(options.OutputFolder);
    end

    summary = readtable(fullfile(batchFolder, 'summary.csv'), 'TextType', 'string');
    summary = summary(summary.Success == 1, :);
    summary = summary(1:min(height(summary), options.MaxRuns), :);

    R = diag(options.MeasNoiseSD.^2);
    N = options.PseudoTimeSteps;
    assert(N >= 1 && N == floor(N));

    allTables = cell(height(summary), 1);
    perRun = table;
    start = tic;

    for k = 1:height(summary)
        runNumber = summary.Run(k);
        folder = fullfile(batchFolder, sprintf('run_%04d', runNumber), 'csv');
        fprintf('Reading run %d/%d (seed %g)...\n', k, height(summary), summary.Seed(k));
        files = dir(fullfile(folder, '*_meas_update_bool.csv'));
        assert(isscalar(files), 'Exactly one update file required: %s', folder);
        prefix = erase(string(files.name), '_meas_update_bool.csv');
        read = @(name) readmatrix(fullfile(folder, prefix + '_' + name + '.csv'));
        update = read('meas_update_bool');
        ready = read('has_initial_measurement');
        assert(isequal(update(:, 1), ready(:, 1)));
        initial = find(ready(:, 2) > .5, 1);
        attempt = ready(:, 2) > .5 & update(:, 2) > .5;
        attempt(initial) = false;

        times = update(attempt, 1);
        gateEnabled = (2:(numel(times) + 1))' > options.OutlierRejectionDelay;

        filtered = sampleAt(read('filtered'), times);
        covariance = sampleAt(read('state_covariance'), times);
        gain = sampleAt(read('gain'), times);
        measurement = sampleAt(read('measurements'), times);
        flags = sampleAt(read('outlier_flags'), times);
        loggedInnovation = sampleAt(read('innovation'), times);
        loggedS = sampleAt(read('innovation_covariance'), times);

        ps = read('pseudo_state');
        pc = read('pseudo_state_covariance');
        assert(isequal(ps(:, 1:3), pc(:, 1:3)));
        accepted = any(gain ~= 0, 2);
        outlier = any(flags > .5, 2);
        [hasStart, startRow] = ismember([times, zeros(numel(times), 1)], ps(:, 1:2), 'rows');
        assert(isequal(hasStart, accepted), 'Logged gain and pseudotime availability disagree.');

        m = numel(times);
        scores = nan(m, 4); % final, mean, initial, prior
        pd = false(m, 3);
        fallback = false(m, 3);
        decisions = false(m, 3);
        meanH = zeros(3, 6, m);
        maxStateError = 0;
        maxStateRelativeError = 0;
        maxCovarRelativeError = 0;
        maxInnovationScaledError = 0;
        maxSRelativeError = 0;

        for j = 1:m
            if accepted(j)
                row = startRow(j);
                assert(all(ps(row:row + N, 1) == times(j)) && ...
                    isequal(ps(row:row + N, 2), (0:N)'));
                x0 = ps(row, 4:9)';
                P0 = reshape(pc(row, 4:end), 6, 6);
            else
                % Rejection restores precisely the predicted state/covariance.
                x0 = filtered(j, :)';
                P0 = reshape(covariance(j, :), 6, 6);
            end

            H0 = jacobian(x0);
            v = wrapResidual(measurement(j, :)' - observation(x0));
            S = H0 * P0 * H0' + R;
            scores(j, 4) = v' * (S \ v);
            maxInnovationScaledError = max(maxInnovationScaledError, ...
                norm((v - loggedInnovation(j, :)') ./ options.MeasNoiseSD'));
            savedS = reshape(loggedS(j, :), 3, 3);
            maxSRelativeError = max(maxSRelativeError, norm(S - savedS, 'fro') / max(1, norm(savedS, 'fro')));

            x = x0;
            P = P0;
            Hsum = zeros(3, 6);

            for q = 1:N
                H = jacobian(x);
                Hsum = Hsum + H;
                Phh = H * P * H';
                K = (P * H') / (Phh + N * R);
                x = x + K * wrapResidual(measurement(j, :)' - observation(x));
                P = P - K * Phh * K' - K * (N * R) * K';
                P = (P + P') / 2;

                if accepted(j)
                    savedX = ps(row + q, 4:9)';
                    savedP = reshape(pc(row + q, 4:end), 6, 6);
                    maxStateError = max(maxStateError, norm(x - savedX));
                    maxStateRelativeError = max(maxStateRelativeError, norm(x - savedX) / max(1, norm(savedX)));
                    maxCovarRelativeError = max(maxCovarRelativeError, norm(P - savedP, 'fro') / max(1, norm(savedP, 'fro')));
                end
            end

            meanH(:, :, j) = Hsum / N;

            if accepted(j)
                % Prefer the original retained history over a replay affected by
                % CSV roundoff, especially for severely divergent trials.
                Hsum = zeros(3, 6);

                for q = 0:N - 1
                    Hsum = Hsum + jacobian(ps(row + q, 4:9)');
                end

                meanH(:, :, j) = Hsum / N;
                x = ps(row + N, 4:9)';
                P = reshape(pc(row + N, 4:end), 6, 6);
            end

            r = wrapResidual(measurement(j, :)' - observation(x));

            variants = cat(3, jacobian(x), meanH(:, :, j), H0);

            for variant = 1:3
                H = variants(:, :, variant);
                C = R - H * P * H';
                C = (C + C') / 2;
                [L, flag] = chol(C, 'lower');
                pd(j, variant) = flag == 0;

                if flag == 0
                    y = L \ r;
                    scores(j, variant) = y' * y;
                end

                fallback(j, variant) = flag ~= 0 || ~isfinite(scores(j, variant));
                decisionScore = scores(j, variant);

                if fallback(j, variant),
                    decisionScore = scores(j, 4);
                end

                decisions(j, variant) = ~gateEnabled(j) || ~(decisionScore > options.Chi2Bound);
            end
        end

        mismatches = nnz(decisions(:, 1) ~= accepted);
        assert(mismatches == 0, 'Baseline replay disagrees with %d logged gates in run %d.', mismatches, runNumber);
        assert(maxStateRelativeError < 1e-6 && maxCovarRelativeError < 1e-6 && ...
            maxInnovationScaledError < 1e-4 && maxSRelativeError < 1e-6, ...
            'Replay validation failed for run %d.', runNumber);

        t = table(repmat(runNumber, m, 1), repmat(summary.Seed(k), m, 1), times, gateEnabled, outlier, ...
            accepted, decisions(:, 1), decisions(:, 2), decisions(:, 3), ...
            scores(:, 1), scores(:, 2), scores(:, 3), scores(:, 4), ...
            pd(:, 1), pd(:, 2), pd(:, 3), fallback(:, 1), fallback(:, 2), fallback(:, 3), ...
            'VariableNames', {'Run', 'Seed', 'Time_s', 'GateEnabled', 'Outlier', 'LoggedAccepted', ...
            'FinalAccepted', 'MeanAccepted', 'InitialAccepted', 'FinalDistanceSq', 'MeanDistanceSq', ...
            'InitialDistanceSq', 'PriorDistanceSq', 'FinalPositiveDefinite', 'MeanPositiveDefinite', ...
            'InitialPositiveDefinite', 'FinalFallback', 'MeanFallback', 'InitialFallback'});

        changed = accepted ~= decisions(:, 2);

        runStats = table(runNumber, summary.Seed(k), m, nnz(gateEnabled), nnz(changed), ...
            nnz(changed & accepted), nnz(changed & ~accepted), ...
            nnz(changed & accepted & outlier), nnz(changed & accepted & ~outlier), ...
            nnz(changed & ~accepted & outlier), nnz(changed & ~accepted & ~outlier), ...
            nnz(decisions(:, 3) ~= decisions(:, 2)), mismatches, maxStateError, maxCovarRelativeError, ...
            maxInnovationScaledError, maxSRelativeError, maxStateRelativeError, ...
            'VariableNames', {'Run', 'Seed', 'Updates', 'GatedUpdates', 'ChangedVsLogged', ...
            'AcceptedToRejected', 'RejectedToAccepted', 'OutlierAcceptedToRejected', ...
            'NominalAcceptedToRejected', 'OutlierRejectedToAccepted', 'NominalRejectedToAccepted', ...
            'ChangedVsInitial', 'BaselineMismatches', 'MaxReplayStateError', ...
            'MaxReplayCovarRelativeError', 'MaxInnovationScaledError', 'MaxSRelativeError', ...
            'MaxReplayStateRelativeError'});
        perRun = [perRun;runStats]; %#ok<AGROW>
        allTables{k} = t;
        writetable(perRun, fullfile(options.OutputFolder, 'per_trial.csv'));
        % Save each completed trial for independent inspection.
        save(fullfile(options.OutputFolder, sprintf('run_%04d.mat', runNumber)), ...
            't', 'meanH', 'runStats', 'options', '-v7');
        fprintf('Run %d: %d changes, baseline mismatches %d; elapsed %.1f s\n', ...
            runNumber, nnz(changed), mismatches, toc(start));
    end

    updates = vertcat(allTables{:});

    changed = updates.LoggedAccepted ~= updates.MeanAccepted;
    writetable(updates(changed, :), fullfile(options.OutputFolder, 'changed_decisions.csv'));
    writetable(updates(updates.InitialAccepted ~= updates.MeanAccepted, :), ...
        fullfile(options.OutputFolder, 'changed_vs_initial_decisions.csv'));

    outcomes = table;

    for name = ["Final", "Mean", "Initial"]
        a = updates.(name + 'Accepted');
        o = updates.Outlier;
        row = table(name, nnz(a & ~o), nnz(a & o), nnz(~a & o), nnz(~a & ~o), ...
            nnz(updates.GateEnabled & updates.(name + 'Fallback')), ...
            'VariableNames', {'Jacobian', 'AcceptedNominal', 'AcceptedOutlier', 'RejectedOutlier', ...
            'RejectedNominal', 'FallbackGatedUpdates'});

        outcomes = [outcomes;row]; %#ok<AGROW>
    end

    writetable(outcomes, fullfile(options.OutputFolder, 'outcomes.csv'));

    result = struct('PerTrial', perRun, 'Updates', updates, 'Outcomes', outcomes, ...
        'BatchFolder', batchFolder, 'Options', options, 'ElapsedSeconds', toc(start));
    save(fullfile(options.OutputFolder, 'analysis.mat'), 'result', '-v7');
    disp(outcomes);
    fprintf('TOTAL: %d trials, %d updates (%d gate enabled), %d changed vs logged, %d changed vs initial.\n', ...
        height(perRun), height(updates), nnz(updates.GateEnabled), nnz(changed), ...
        nnz(updates.InitialAccepted ~= updates.MeanAccepted));
end

function rows = sampleAt(data, times)
    [found, index] = ismember(times, data(:, 1));
    assert(all(found), 'Missing measurement timestamps.');
    rows = data(index, 2:end);
end

function h = observation(state)
    x = state(1);
    y = state(2);
    z = state(3);
    h = [(x^2+y^2+z^2)^.5;atan2(y, x);atan2(z, (x^2+y^2)^.5)];
end

function H = jacobian(state)
    x = state(1);
    y = state(2);
    z = state(3);
    rho = (x^2 + y^2 + z^2)^.5;
    s = (x^2 + y^2)^.5;
    H = [x/rho, y/rho, z/rho, 0, 0, 0; ...
        -y / (x^2 + y^2), x / (x^2 + y^2), 0, 0, 0, 0; ...
        -z * x / (s * rho^2), -z * y / (s * rho^2), s / rho^2, 0, 0, 0];
end

function r = wrapResidual(r)
    r(2:3) = atan2(sin(r(2:3)), cos(r(2:3)));
end
