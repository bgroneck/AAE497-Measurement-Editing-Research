function [summary, simOutputs, summaryFile, aggregateSummary, ...
        aggregateSummaryFile] = runLinearizedParameterFlowMonteCarlo(numberOfRuns, options)
%RUNLINEARIZEDPARAMETERFLOWMONTECARLO Run repeated linearized parameter-flow filter Simulink simulations.
%
%   SUMMARY = RUNLINEARIZEDPARAMETERFLOWMONTECARLO(N) runs the
%   selected linearized parameter-flow model N times. Every run receives a
%   distinct set of seeds for the Gaussian noise blocks and one shared seed for
%   the three uniform outlier triggers, so they fire at the same times.
%   The model StopFcn is disabled only for these simulations, preventing
%   parallel runs from overwriting the standard single-run CSV files.
%
%   [SUMMARY, SIMOUTPUTS, SUMMARYFILE, AGGREGATESUMMARY,
%   AGGREGATESUMMARYFILE] = RUNLINEARIZEDPARAMETERFLOWMONTECARLO(...) also returns the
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
%       LPFVariant          PriorInnovation (default) or PostResidual.
%       PairedEKF            Run both filters with shared seeds. Default: false.
%       DivergencePosition_m Position error threshold. Default: 1e7 m.
%       SaveSummary           Write the summary CSV. Default: true
%       ResultsFolder         Summary output folder. Default: results
%       MaxMeasurementFalseRejections
%                             Maximum false measurement rejections included
%                             in the filtered aggregate row. Default: 10
%
%       PseudoTimeSteps      Optional LPF override. Default: 10.
%
%   Example:
%       summary = runLinearizedParameterFlowMonteCarlo(100);
%
%   Short test run:
%       summary = runLinearizedParameterFlowMonteCarlo(3, StopTime="3600", ...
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
        options.LPFVariant (1,1) string {mustBeMember(options.LPFVariant, ...
            ["PriorInnovation","PostResidual"])} = "PriorInnovation"
        options.PairedEKF (1,1) logical = false
        options.DivergencePosition_m (1,1) double {mustBePositive, mustBeFinite} = 1e7
        options.SaveSummary (1,1) logical = true
        options.ResultsFolder (1,1) string = ""
        options.MaxMeasurementFalseRejections (1,1) double ...
            {mustBeInteger, mustBeNonnegative} = 10
        options.PseudoTimeSteps (1,1) double {mustBeInteger, mustBePositive} = 10
    end

    repositoryFolder = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    addpath(repositoryFolder);
    setupFilteringPaths();
    lpf = linearizedParameterFlowRun(options.LPFVariant);
    [summary, simOutputs, summaryFile, aggregateSummary, ...
        aggregateSummaryFile] = runOrbitalFilterMonteCarlo( ...
        numberOfRuns, options, lpf.Prefix, ...
        fileparts(lpf.Folder), 5, options.PseudoTimeSteps);
end
