function [summary, simOutputs, summaryFile, aggregateSummary, ...
        aggregateSummaryFile] = runEKFMonteCarlo(numberOfRuns, options)
%RUNEKFMONTECARLO Run repeated extended Kalman-filter Simulink simulations.
%
%   SUMMARY = RUNEKFMONTECARLO(N) runs the
%   cartesianOrbitalExtendedKalmanFilterSystem model N times. Every run receives a
%   distinct set of seeds for the Gaussian noise blocks and one shared seed for
%   the three uniform outlier triggers, so they fire at the same times.
%   The model StopFcn is disabled only for these simulations, preventing
%   parallel runs from overwriting the standard single-run CSV files.
%
%   [SUMMARY, SIMOUTPUTS, SUMMARYFILE, AGGREGATESUMMARY,
%   AGGREGATESUMMARYFILE] = RUNEKFMONTECARLO(...) also returns the
%   reduced SimulationOutput objects, the per-run CSV path, a two-row table
%   of averages, and its CSV path. Full yout histories are removed before
%   the reduced SimulationOutput objects are returned to the caller.
%
%   Name-value options:
%       BaseSeed              First run seed. Default: 10000
%       StopTime              Temporary model stop time. An empty value
%                             uses the stop time stored in the model.
%       UseFastRestart        Request parsim fast restart. Default: false.
%                             The reduced PostSimFcn workflow currently
%                             disables it to preserve yout on every run.
%       ShowSimulationManager Open Simulation Manager. Default: true
%       PseudoTimeSteps      LPF substeps for paired runs. Default: 10.
%       LPFVariant          PriorInnovation (default) or PostResidual.
%       PairedEKF            Run both filters with shared seeds. Default: false.
%       DivergencePosition_m Position error threshold. Default: 1e7 m.
%       SaveSummary           Write the summary CSV. Default: true
%       ResultsFolder         Summary output folder. Default: results
%       MaxMeasurementFalseRejections
%                             Maximum false measurement rejections included
%                             in the filtered aggregate row. Default: 10
%
%   Example:
%       summary = runEKFMonteCarlo(100);
%
%   Short test run:
%       summary = runEKFMonteCarlo(3, StopTime="3600", ...
%           ShowSimulationManager=false);
%
%   Define posVec and velVec in the base workspace as for a normal model run.
%   State-error columns match runKalmanMonteCarlo. Innovation magnitudes
%   use range (m), azimuth (rad), and elevation (rad). Detection statistics
%   describe the joint measurement gate after its initialization delay.
%   MeanNEES and MeanNIS are unnormalized consistency statistics.
%   Aggregate rows contain arithmetic means across successful runs, then
%   across successful runs meeting MaxMeasurementFalseRejections.

    arguments
        numberOfRuns (1,1) double {mustBeInteger, mustBePositive}
        options.BaseSeed (1,1) double {mustBeInteger, mustBeNonnegative} = 10000
        options.StopTime (1,1) string = ""
        options.UseFastRestart (1,1) logical = false
        options.ShowSimulationManager (1,1) logical = true
        options.PseudoTimeSteps (1,1) double {mustBeInteger, mustBePositive} = 10
        options.LPFVariant (1,1) string {mustBeMember(options.LPFVariant, ...
            ["PriorInnovation","PostResidual"])} = "PriorInnovation"
        options.PairedEKF (1,1) logical = false
        options.DivergencePosition_m (1,1) double {mustBePositive, mustBeFinite} = 1e7
        options.SaveSummary (1,1) logical = true
        options.ResultsFolder (1,1) string = ""
        options.MaxMeasurementFalseRejections (1,1) double ...
            {mustBeInteger, mustBeNonnegative} = 10
    end

    repositoryFolder = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    addpath(repositoryFolder);
    setupFilteringPaths();
    [summary, simOutputs, summaryFile, aggregateSummary, ...
        aggregateSummaryFile] = runOrbitalFilterMonteCarlo( ...
        numberOfRuns, options, "cartesianOrbitalExtendedKalmanFilterSystem", ...
        fullfile(repositoryFolder, "matlabSystemObjects", "ExtendedKalmanFilter"), 0, []);
end
