function report = analyzeReportStatistics(options)
    %ANALYZEREPORTSTATISTICS Reproduce the gating report from saved MC summaries.
    % No simulations or Statistics and Machine Learning Toolbox are required.
    % Run from this checkout:
    %   report = analyzeReportStatistics;
    %   report = analyzeReportStatistics(NumPermutations=1000,NumBootstraps=500);
    % Defaults pin the report's 300 main seeds and 3,500 DPF comparison seeds.
    % Output differences are residual minus innovation gating. Tests are two-sided,
    % exploratory, and unadjusted for multiple comparisons. Individual measurement
    % attempts are NOT treated as independent replicates. Resampling preserves
    % whole matched trials. The caller's global random stream is not changed.
    %
    % Results: MainSummary, MainPairedDivergence, MainCommonStable, LPFSummary,
    % LPFTests, LPFContingency, PerTrial, SeedManifest, Inputs, and Metadata.
    % Tables, metadata.json and report_statistics.mat are saved in a new folder
    % under comparisons/report_statistics. Existing nonempty output folders are
    % rejected. SaveOutputs=false performs read-only analysis.
    arguments
        options.DataRoot (1, 1) string = string(fileparts(mfilename('fullpath')))
        options.MainSeeds (:, 1) double = (20000:1000:319000)'
        options.LPFSeeds (:, 1) double = (20000:1000:3519000)'
        options.NumPermutations (1, 1) double {mustBeInteger, mustBePositive} = 100000
        options.NumBootstraps (1, 1) double {mustBeInteger, mustBePositive} = 20000
        options.AnalysisSeed (1, 1) double {mustBeInteger, mustBeNonnegative} = 4972026
        options.ConfidenceLevel (1, 1) double = 0.95
        options.DivergencePositionRMSE_m (1, 1) double {mustBePositive, mustBeFinite} = 1e7
        options.SaveOutputs (1, 1) logical = true
        options.OutputFolder (1, 1) string = ""
    end

    assert(isfolder(options.DataRoot), 'ReportStatistics:Root', 'DataRoot does not exist.');
    originalPath = path;
    pathCleanup = onCleanup(@() path(originalPath));
    addpath(fullfile(fileparts(mfilename('fullpath')), 'shared', 'analysis'));
    assert(options.AnalysisSeed <= 2^32 - 2, 'ReportStatistics:Seed', 'AnalysisSeed must be <= 2^32-2.');
    assert(isfinite(options.ConfidenceLevel) && options.ConfidenceLevel>0 && ...
        options.ConfidenceLevel<1, 'ReportStatistics:Confidence', 'ConfidenceLevel must be between 0 and 1.');
    mainSeeds = validateSeeds(options.MainSeeds);
    lpfSeeds = validateSeeds(options.LPFSeeds);
    ids = ["EKF";"LPF";"EKF_PriorMeasEdit";"LPF_PriorMeasEdit";"LPF_PostMeasEdit"];
    data = cell(5, 1);

    inputFiles = string(mfilename('fullpath')) + ".m";

    for k = 1:5
        needed = mainSeeds;

        if k >= 4,
            needed = union(mainSeeds, lpfSeeds);
        end

        [data{k}, files] = loadTrials(options.DataRoot, ids(k), needed);

        inputFiles = [inputFiles;files]; %#ok<AGROW>
    end

    threshold = options.DivergencePositionRMSE_m;
    main = cellfun(@(t) selectSeeds(t, mainSeeds), data, 'UniformOutput', false);
    % Only seeds completed successfully by all five contribute to paired tests.

    jointSuccess = true(numel(mainSeeds), 1);

    for k = 1:5,
        jointSuccess = jointSuccess & main{k}.Success;
    end

    mainSummary = cell(5, 1);

    for k = 1:5
        mainSummary{k} = summarize(main{k}, ids(k), "MainComparison", threshold);
    end

    report.MainSummary = vertcat(mainSummary{:});
    base = report.MainSummary(3, :);
    other = report.MainSummary(4:5, :);
    report.MainDescriptiveComparisons = table(repmat(ids(3), 2, 1), ids(4:5), ...
        repmat(base.Nondivergent, 2, 1), other.Nondivergent, ...
        repmat(base.NondivergentMeanPositionRMSE_km, 2, 1), other.NondivergentMeanPositionRMSE_km, ...
        100 * divide(base.NondivergentMeanPositionRMSE_km - other.NondivergentMeanPositionRMSE_km, ...
        repmat(base.NondivergentMeanPositionRMSE_km, 2, 1)), ...
        'VariableNames', {'FirstFilter', 'SecondFilter', 'FirstNondivergentN', 'SecondNondivergentN', ...
        'FirstNondivergentMeanRMSE_km', 'SecondNondivergentMeanRMSE_km', ...
        'DescriptiveSurvivorMeanReduction_pct'});

    mainTests = cell(2, 1);
    commonTables = cell(2, 1);

    for k = 4:5
        a = main{3}(jointSuccess, :);
        b = main{k}(jointSuccess, :);
        mainTests{k-3} = divergenceTest(a, b, "EKF_PriorMeasEdit", ids(k), threshold);
        keep = a.PositionRMSE_m<threshold & b.PositionRMSE_m<threshold;
        commonTables{k-3} = [summarize(a(keep, :), ids(3), "CommonStable_vs_"+ids(k), threshold); ...
            summarize(b(keep, :), ids(k), "CommonStable_vs_" + ids(k), threshold)];
    end

    report.MainPairedDivergence = vertcat(mainTests{:});
    report.MainCommonStable = vertcat(commonTables{:});

    prior = selectSeeds(data{4}, lpfSeeds);
    post = selectSeeds(data{5}, lpfSeeds);
    pairedSuccess = prior.Success & post.Success;
    a = prior(pairedSuccess, :);
    b = post(pairedSuccess, :);
    assert(~isempty(a), 'ReportStatistics:NoPairs', 'No jointly successful DPF trials.');
    outA = a.FalsePositiveInclusions + a.CorrectExclusions;
    outB = b.FalsePositiveInclusions + b.CorrectExclusions;
    nomA = a.FalseNegativeInclusions + a.CorrectInclusions;
    nomB = b.FalseNegativeInclusions + b.CorrectInclusions;
    assert(isequal(outA, outB) && isequal(nomA, nomB), ...
        'ReportStatistics:UnmatchedInputs', 'Measurement-class totals differ on matched seeds.');
    common = a.PositionRMSE_m<threshold & b.PositionRMSE_m<threshold;
    report.LPFSummary = [summarize(prior, ids(4), "AllRequestedLPF", threshold); ...
        summarize(post, ids(5), "AllRequestedLPF", threshold); ...
        summarize(a, ids(4), "JointlySuccessful", threshold); ...
        summarize(b, ids(5), "JointlySuccessful", threshold); ...
        summarize(a(common, :), ids(4), "CommonNondivergent", threshold); ...
        summarize(b(common, :), ids(5), "CommonNondivergent", threshold)];
    report.LPFContingency = divergenceTest(a, b, ids(4), ids(5), threshold);
    report.LPFTests = pairedInference(a, b, common, options);

    allTrials = vertcat(data{:});
    allTrials.Diverged = allTrials.Success & allTrials.PositionRMSE_m >= threshold;
    report.PerTrial = allTrials;
    report.SeedManifest = table(union(mainSeeds, lpfSeeds), 'VariableNames', {'Seed'});
    report.SeedManifest.MainComparison = ismember(report.SeedManifest.Seed, mainSeeds);
    report.SeedManifest.LPFComparison = ismember(report.SeedManifest.Seed, lpfSeeds);

    inputFiles = unique(inputFiles);
    hashes = strings(numel(inputFiles), 1);

    for k = 1:numel(inputFiles),
        hashes(k) = sha256(inputFiles(k));
    end

    report.Inputs = table(inputFiles, hashes, 'VariableNames', {'Path', 'SHA256'});

    report.Metadata = struct('CreatedUTC', string(datetime('now', 'TimeZone', 'UTC')), ...
        'MATLABVersion', string(version), 'DataRoot', options.DataRoot, ...
        'AnalysisSeed', options.AnalysisSeed, 'Generator', 'mt19937ar', ...
        'PermutationSeed', options.AnalysisSeed, 'BootstrapSeed', options.AnalysisSeed + 1, ...
        'NumPermutations', options.NumPermutations, 'NumBootstraps', options.NumBootstraps, ...
        'ConfidenceLevel', options.ConfidenceLevel, 'BootstrapInterval', 'Percentile', ...
        'DivergencePositionRMSE_m', threshold, 'DivergenceRule', 'PositionRMSE_m >= threshold', ...
        'DifferenceDirection', 'Second minus first; DPF residual minus innovation', ...
        'TestSidedness', 'Two-sided', 'MultiplicityAdjustment', 'None; exploratory', ...
        'SamplingUnit', 'Whole matched trial', ...
        'MainJointSuccessTrials', nnz(jointSuccess), ...
        'MainExcludedFailedPairs', nnz(~jointSuccess), ...
        'LPFJointSuccessTrials', nnz(pairedSuccess), ...
        'LPFExcludedFailedPairs', nnz(~pairedSuccess), ...
        'LPFCommonNondivergentTrials', nnz(common), ...
        'IdenticalPairedPositionRMSE', nnz(a.PositionRMSE_m == b.PositionRMSE_m), ...
        'RateDefinition', 'Pooled counts / attempted observations of that class; zero denominators give NaN', ...
        'PermutationStatistic', 'Sum of paired count differences, or mean paired position RMSE difference', ...
        'PairingLimit', 'Matching seeds and class totals do not establish identical historical source code or inputs', ...
        'HistoricalCounts', 'Prefer summary; otherwise raw trial CSVs; otherwise validated saved per-trial comparison');

    report.OutputFolder = "";

    if options.SaveOutputs
        folder = options.OutputFolder;

        if strlength(folder) == 0
            folder = fullfile(options.DataRoot, 'comparisons', 'report_statistics', ...
                string(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS')));
        end

        contents = dir(fullfile(folder, '*'));
        contents = contents(~ismember({contents.name}, {'.', '..'}));
        assert(~isfolder(folder) || isempty(contents), ...
            'ReportStatistics:OutputExists', 'Choose a new or empty OutputFolder: %s', folder);

        if ~isfolder(folder),
            mkdir(folder);
        end

        report.OutputFolder = folder;
        names = fieldnames(report);

        for k = 1:numel(names)
            if istable(report.(names{k}))
                writetable(report.(names{k}), fullfile(folder, string(names{k}) + '.csv'));
            end
        end

        fid = fopen(fullfile(folder, 'metadata.json'), 'w');
        assert(fid >= 0, 'ReportStatistics:Write', 'Cannot write metadata.json.');
        cleanup = onCleanup(@() fclose(fid));
        fprintf(fid, '%s\n', jsonencode(report.Metadata, PrettyPrint = true));
        clear cleanup
        save(fullfile(folder, 'report_statistics.mat'), 'report');
        fprintf('Saved report statistics to %s\n', folder);
    end

    disp(report.MainSummary);
    disp(report.LPFTests);
end

function seeds = validateSeeds(seeds)
    assert(~isempty(seeds) && all(isfinite(seeds)) && all(seeds >= 0) && ...
        all(seeds == floor(seeds)) && numel(unique(seeds)) == numel(seeds), ...
        'ReportStatistics:Seeds', 'Seed selections must be nonempty, unique nonnegative integers.');
    seeds = sort(seeds(:));
end

function t = selectSeeds(t, seeds)
    [found, idx] = ismember(seeds, t.Seed);
    assert(all(found), 'ReportStatistics:MissingSeed', 'A requested seed is missing.');
    t = t(idx, :);
end

function [trials, files] = loadTrials(root, id, seeds)
    countNames = ["CorrectInclusions", "FalsePositiveInclusions", "CorrectExclusions", "FalseNegativeInclusions"];
    metricNames = ["PositionRMSE_m", "VelocityRMSE_mps", "MaxPositionError_m"];
    required = ["Run", "Seed", "Success", metricNames];
    batches = dir(fullfile(root, 'filters', id, 'results', 'monte_carlo', '*', 'summary.csv'));
    parts = cell(0, 1);
    files = strings(0, 1);
    fallback = table();
    fallbackPath = "";

    for j = 1:numel(batches)
        path = string(fullfile(batches(j).folder, batches(j).name));
        s = readtable(path, TextType = 'string');
        assert(all(ismember(required, string(s.Properties.VariableNames))), ...
            'ReportStatistics:Schema', 'Missing columns in %s', path);
        s = s(ismember(s.Seed, seeds), :);

        if isempty(s),
            continue;
        end

        assert(all(ismember(s.Success, [0 1])), ...
            'ReportStatistics:Success', 'Success must be 0 or 1.');
        metadataPath = fullfile(batches(j).folder, 'metadata.json');
        assert(isfile(metadataPath), 'ReportStatistics:Metadata', 'Missing metadata: %s', metadataPath);
        meta = jsondecode(fileread(metadataPath));
        assert(isfield(meta, 'Filter') && string(meta.Filter) == id, ...
            'ReportStatistics:Filter', 'Incorrect filter identity in %s', metadataPath);

        if isfield(meta, 'StopTimeOverride') && strlength(string(meta.StopTimeOverride))>0
            assert(str2double(string(meta.StopTimeOverride)) == 86400, ...
                'ReportStatistics:Duration', 'Expected 86400-second trials in %s', metadataPath);
        end

        files = [files;path;string(metadataPath)]; %#ok<AGROW>
        hasCounts = all(ismember(countNames, string(s.Properties.VariableNames)));

        counts = nan(height(s), 4);
        sources = repmat("NotAvailableFailedTrial", height(s), 1);

        for k = find(logical(s.Success))'
            assert(all(isfinite(s{k, metricNames})) && all(s{k, metricNames} >= 0), ...
                'ReportStatistics:Metrics', 'Invalid successful-run metrics in %s', path);

            if hasCounts
                counts(k, :) = s{k, countNames};
                sources(k) = "Summary";
            else
                csvPath = fullfile(batches(j).folder, sprintf('run_%04d', s.Run(k)), 'csv');

                if isfolder(csvPath)
                    counts(k, :) = monteCarloDecisionCounts(csvPath);
                    sources(k) = "RawTrialCSVs";
                    files = [files;string(which('monteCarloDecisionCounts'))]; %#ok<AGROW>
                    rawFiles = dir(fullfile(csvPath, '*.csv'));
                    files = [files;string(fullfile({rawFiles.folder}, {rawFiles.name}))']; %#ok<AGROW>
                else
                    if isempty(fallback)
                        fallbackPath = fullfile(root, 'comparisons', ...
                            'LPF_PriorMeasEdit_vs_LPF_PostMeasEdit_300run_per_trial.csv');
                        assert(isfile(fallbackPath), 'ReportStatistics:MissingCounts', ...
                            'No saved counts, raw CSVs, or historical per-trial comparison for %s.', path);
                        fallback = readtable(fallbackPath, TextType = 'string');
                        assert(all(ismember(["Filter", "Seed", "Run", "Success", metricNames, countNames], ...
                            string(fallback.Properties.VariableNames))), ...
                            'ReportStatistics:FallbackSchema', 'Historical comparison is missing columns.');
                    end

                    match = fallback.Filter == id & fallback.Seed == s.Seed(k);
                    assert(nnz(match) == 1, 'ReportStatistics:MissingCounts', ...
                        'Expected one historical count row for %s seed %g.', id, s.Seed(k));
                    row = fallback(match, :);
                    assert(row.Success == 1 && row.Run == s.Run(k) && ...
                        all(abs(row{1, metricNames} - s{k, metricNames}) <= ...
                        max(1e-8, 1e-10 * abs(s{k, metricNames}))), ...
                        'ReportStatistics:FallbackMismatch', 'Historical metrics do not match %s seed %g.', id, s.Seed(k));
                    counts(k, :) = row{1, countNames};
                    sources(k) = "HistoricalComparison";
                    files = [files;fallbackPath]; %#ok<AGROW>
                end
            end

            assert(all(isfinite(counts(k, :))) && all(counts(k, :) >= 0) && ...
                all(counts(k, :) == floor(counts(k, :))), ...
                'ReportStatistics:Counts', 'Invalid decision counts in %s', path);
        end

        t = s(:, cellstr(required));
        t.Success = logical(t.Success);

        for k = 1:4,
            t.(countNames(k)) = counts(:, k);
        end

        t.Filter = repmat(id, height(t), 1);
        t.Batch = repmat(string(batches(j).folder), height(t), 1);
        t.CountSource = sources;
        parts{end+1, 1} = t; %#ok<AGROW>
    end

    assert(~isempty(parts), 'ReportStatistics:MissingTrials', 'No requested trials for %s.', id);
    trials = vertcat(parts{:});
    assert(numel(unique(trials.Seed)) == height(trials), 'ReportStatistics:DuplicateSeed', ...
        'Duplicate requested seeds for %s.', id);
    trials = selectSeeds(trials, seeds);
end

function t = summarize(rows, id, scope, threshold)
    ok = rows(rows.Success, :);
    stable = ok(ok.PositionRMSE_m<threshold, :);
    fp = sum(ok.FalsePositiveInclusions);
    ce = sum(ok.CorrectExclusions);
    fn = sum(ok.FalseNegativeInclusions);
    ci = sum(ok.CorrectInclusions);

    t = table(string(scope), string(id), height(rows), height(ok), height(rows) - height(ok), ...
        height(ok) - height(stable), 100 * divide(height(ok) - height(stable), height(ok)), ...
        height(stable), mean(ok.PositionRMSE_m) / 1000, median(ok.PositionRMSE_m) / 1000, ...
        mean(stable.PositionRMSE_m) / 1000, median(stable.PositionRMSE_m) / 1000, ...
        mean(ok.VelocityRMSE_mps), fp, fn, fp + ce, fn + ci, ...
        100 * divide(fp, fp + ce), 100 * divide(fn, fn + ci), ...
        'VariableNames', {'Scope', 'Filter', 'Requested', 'Successful', 'Failed', 'Diverged', ...
        'Divergence_pct', 'Nondivergent', 'AllMeanPositionRMSE_km', 'AllMedianPositionRMSE_km', ...
        'NondivergentMeanPositionRMSE_km', 'NondivergentMedianPositionRMSE_km', ...
        'MeanVelocityRMSE_mps', 'AcceptedOutliers', 'RejectedNominal', 'AttemptedOutliers', ...
        'AttemptedNominal', 'AcceptedOutlier_pct', 'RejectedNominal_pct'});
end

function t = divergenceTest(a, b, first, second, threshold)
    assert(isequal(a.Seed, b.Seed), 'ReportStatistics:Pairing', 'Unmatched seeds.');
    x = a.PositionRMSE_m >= threshold;
    y = b.PositionRMSE_m >= threshold;
    n10 = nnz(x & ~y);
    n01 = nnz(~x & y);
    n = n10 + n01;

    if isempty(x)
        p = NaN;
    elseif n == 0
        p = 1;
    else
        p = min(1, 2 * betainc(0.5, n - min(n10, n01), min(n10, n01) + 1));
    end

    t = table(string(first), string(second), height(a), nnz(~x & ~y), nnz(x & y), n10, n01, ...
        100 * divide(nnz(x), height(a)), 100 * divide(nnz(y), height(a)), ...
        100 * divide(nnz(y) - nnz(x), height(a)), 100 * divide(nnz(x) - nnz(y), nnz(x)), p, ...
        'VariableNames', {'FirstFilter', 'SecondFilter', 'Pairs', 'NeitherDiverged', 'BothDiverged', ...
        'FirstOnlyDiverged', 'SecondOnlyDiverged', 'FirstDivergence_pct', 'SecondDivergence_pct', ...
        'Difference_pp', 'RelativeReduction_pct', 'ExactMcNemarP'});
end

function tests = pairedInference(a, b, common, o)
    n = height(a);
    threshold = o.DivergencePositionRMSE_m;
    first = [100*mean(a.PositionRMSE_m >= threshold); ...
        100 * divide(sum(a.FalsePositiveInclusions), sum(a.FalsePositiveInclusions + a.CorrectExclusions)); ...
        100 * divide(sum(a.FalseNegativeInclusions), sum(a.FalseNegativeInclusions + a.CorrectInclusions)); ...
        mean(a.PositionRMSE_m) / 1000;mean(a.PositionRMSE_m(common)) / 1000];
    second = [100*mean(b.PositionRMSE_m >= threshold); ...
        100 * divide(sum(b.FalsePositiveInclusions), sum(b.FalsePositiveInclusions + b.CorrectExclusions)); ...
        100 * divide(sum(b.FalseNegativeInclusions), sum(b.FalseNegativeInclusions + b.CorrectInclusions)); ...
        mean(b.PositionRMSE_m) / 1000;mean(b.PositionRMSE_m(common)) / 1000];
    permStream = RandStream('mt19937ar', 'Seed', o.AnalysisSeed);
    bootStream = RandStream('mt19937ar', 'Seed', o.AnalysisSeed + 1);
    v = [double(b.PositionRMSE_m >= threshold)-double(a.PositionRMSE_m >= threshold), ...
        b.FalsePositiveInclusions - a.FalsePositiveInclusions, ...
        b.FalseNegativeInclusions - a.FalseNegativeInclusions, ...
        (b.PositionRMSE_m - a.PositionRMSE_m) / 1000, ...
        a.FalsePositiveInclusions + a.CorrectExclusions, ...
        a.FalseNegativeInclusions + a.CorrectInclusions];
    contingency = divergenceTest(a, b, "LPF_PriorMeasEdit", "LPF_PostMeasEdit", threshold);
    p = nan(5, 1);
    p(1) = contingency.ExactMcNemarP;

    for k = 2:4
        if isfinite(first(k)) && isfinite(second(k))
            p(k) = permutationP(v(:, k), o.NumPermutations, permStream);
        end
    end

    if any(common),
        p(5) = permutationP(v(common, 4), o.NumPermutations, permStream);
    end

    boot = nan(o.NumBootstraps, 5);

    for start = 1:200:o.NumBootstraps
        cols = start:min(start + 199, o.NumBootstraps);

        m = numel(cols);
        idx = randi(bootStream, n, n, m);
        sums = zeros(m, 6);

        for k = 1:6
            col = v(:, k);
            sums(:, k) = sum(reshape(col(idx), size(idx)), 1)';
        end

        boot(cols, 1:4) = [100*sums(:, 1)/n, 100*divide(sums(:, 2), sums(:, 5)), ...
            100 * divide(sums(:, 3), sums(:, 6)), sums(:, 4) / n];

        if any(common)
            d = v(common, 4);
            idx = randi(bootStream, numel(d), numel(d), m);
            boot(cols, 5) = mean(reshape(d(idx), size(idx)), 1)';
        end
    end

    alpha = 1 - o.ConfidenceLevel;
    low = nan(5, 1);
    high = low;
    finiteResamples = zeros(5, 1);

    for k = 1:5
        values = sort(boot(isfinite(boot(:, k)), k));
        finiteResamples(k) = numel(values);
        % Do not silently condition a rate interval on bootstrap samples having
        % a nonzero class denominator: leave the interval undefined if any fail.

        if numel(values) == o.NumBootstraps
            low(k) = percentile(values, alpha / 2);
            high(k) = percentile(values, 1 - alpha / 2);
        end
    end

    metric = ["Divergence";"AcceptedOutlierRate";"RejectedNominalRate"; ...
        "AllTrialMeanPositionRMSE";"CommonNondivergentMeanPositionRMSE"];
    units = ["percentage points";"percentage points";"percentage points";"km";"km"];
    scope = [repmat("JointlySuccessful", 4, 1);"CommonNondivergent"];
    method = ["Exact McNemar";repmat("Paired trial-label permutation", 4, 1)];

    pairs = [repmat(n, 4, 1);nnz(common)];
    mcSE = sqrt(p .* (1 - p) / (o.NumPermutations + 1));
    mcSE(1) = NaN;
    relative = 100 * divide(first - second, first);
    tests = table(metric, scope, pairs, first, second, second - first, relative, units, low, high, p, mcSE, ...
        method, finiteResamples, 'VariableNames', {'Metric', 'Scope', 'Pairs', 'First', 'Second', ...
        'Difference', 'RelativeReduction_pct', 'DifferenceUnits', 'CILow', 'CIHigh', 'PValue', ...
        'PermutationMonteCarloSE', 'Test', 'FiniteBootstrapResamples'});
end

function p = permutationP(d, B, stream)
    d = d(d ~= 0);

    if isempty(d),
        p = 1;
        return;
    end

    observed = abs(sum(d));
    exceed = 0;
    tol = 16 * eps(max(1, sum(abs(d))));

    for start = 1:1000:B
        m = min(1000, B - start + 1);
        signs = 2 * randi(stream, 2, numel(d), m) - 3;
        exceed = exceed + nnz(abs(d' * signs) >= observed - tol);
    end

    p = (exceed + 1) / (B + 1);
end

function q = percentile(sorted, p)
    % Linear interpolation between ordered samples (explicit, toolbox-free).
    r = 1 + (numel(sorted) - 1) * p;
    lo = floor(r);
    hi = ceil(r);
    q = sorted(lo) + (r - lo) * (sorted(hi) - sorted(lo));
end

function r = divide(a, b)
    r = a ./ b;
    r(b == 0) = NaN;
end

function hash = sha256(path)
    fid = fopen(path, 'rb');
    assert(fid >= 0, 'ReportStatistics:Read', 'Cannot read %s', path);
    cleanup = onCleanup(@() fclose(fid));
    bytes = fread(fid, Inf, '*uint8');
    md = java.security.MessageDigest.getInstance('SHA-256');
    md.update(typecast(bytes, 'int8'));
    hash = string(lower(reshape(dec2hex(typecast(md.digest(), 'uint8'), 2)', 1, [])));
end
