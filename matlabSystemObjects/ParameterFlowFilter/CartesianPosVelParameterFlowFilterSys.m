classdef CartesianPosVelParameterFlowFilterSys < matlab.System
    % Linear Cartesian Discrete Parameter Flow filter.
    %
    % The nine-element state and measurement vectors are ordered as
    %
    %   [x; y; z; vx; vy; vz]
    %
    % The filter uses a constant-acceleration state-transition model. A
    % measurement update is performed on every call unless MeasUpdateBool
    % is set to false
    % 
    % Discrete Parameter Flow (DPF) equations are pulled from "Adaptive 
    % Bayesian Ingerence for Space Object Traching" Sec. III

    properties (Nontunable)
        % Sample interval used by the state-transition model.
        TimeStep = 1
        PseudoTimeSteps = 10
        
        % # of steps without outlier rejection, prevents incorrect init.
        OutlierRejectionDelay = 10

        % Outlier Cutoff Chi2 values
        Chi2Bound = 16.266

        % Standard deviations for position and velocity.
        MeasNoiseSD = [1000, 1000, 1000, 150, 150, 150]
        ProcNoiseSD = [0.25, 0.25, 0.25, 1.5, 1.5, 1.5]

        % Initial filter values. Empty covariance properties are derived
        % from the corresponding standard-deviation vectors during setup.
        InitialState = ones(6,1)
        % InitialCovar = [diag([100, 100, 100, 25, 25, 25, ...
        %     1e-2, 1e-2, 1e-2])^2]
        InitialInnovation = ones(6, 1)
        % InitialInnovationCovar = [diag([1000, 1000, 1000, 250, 250, 250, ...
        %     3e-4, 3e-4, 3e-4])^2]

        % Optional covariance overrides. When empty, Q and R are formed as
        % diag(ProcNoiseSD.^2) and diag(MeasNoiseSD.^2), respectively.


        % Optional model overrides. Empty values select the built-in
        % constant-acceleration process model and identity measurement model.
        % ProcModel = eye(9) + diag(ones(6,1),3) %diag(repmat(val, row, col), offset)
        MeasModel = eye(6)
    end

    properties (DiscreteState)
        MeasUpdateBool
        HasInitialMeasurement
        State
        StateCovar
        Innovation
        InnovationCovar
        Gain
        PostFitResidual
        MeasurementCount
    end

    properties (Access = private)
        ProcModel = zeros(6,6)
        ProcessNoiseCovar = zeros(6,6)
        MeasurementNoiseCovar = zeros(6,6)
        
        InitialCovar = zeros(6,6)
        InitialInnovationCovar = zeros(6,6)

        % ProcModel = eye(9) + diag(repmat(1,6,1),3) %diag(repmat(val, row, col), offset)
        % ProcessNoiseCovar = [diag([1000, 1000, 1000, 250, 250, 250, ...
        %     1e-1, 1e-1, 1e-1])^2]
        % MeasurementNoiseCovar = [diag([100, 100, 100, 25, 25, 25, ...
        %     1e-2, 1e-2, 1e-2])^2]
    end

    % methods
    %     function obj = CartesianPosVelKalmanFilterSys(varargin)
    %         % Support construction with property name-value pairs.
    %         setProperties(obj, nargin, varargin{:});obj.ProcModel
    %     end
    % end

    methods (Access = protected)
        function setupImpl(obj, ~)
            
            dt = obj.TimeStep;
            I3 = eye(3);
            Z3 = zeros(3);
        
            obj.ProcModel = [
                I3, dt*I3;
                Z3, I3];
        
            obj.ProcessNoiseCovar = diag(obj.ProcNoiseSD.^2);
            obj.MeasurementNoiseCovar = diag(obj.MeasNoiseSD.^2);

            obj.InitialInnovationCovar = diag(obj.MeasNoiseSD.^2);
            obj.InitialCovar = diag(obj.ProcNoiseSD.^2);
            % % Resolve model and covariance defaults once before filtering.
            % obj.State(:) = obj.InitialState(:);
            % obj.StateCovar(:,:) = obj.InitialCovar;
            % obj.Innovation = obj.InitialInnovation(:);
            % obj.InnovationCovar(:,:) = obj.InitialInnovationCovar;
            % obj.Gain(:,:) = eye(9,9);
            % obj.PostFitResidual(:) = zeros(9,1);
        end

        function statePrior = statePropagation(obj, state, gravAcc)
            dt = obj.TimeStep;
            I3 = eye(3);

            procMat = obj.ProcModel;

            contMat = [ ...
                0.5*dt^2*I3;
                dt*I3];

            statePrior = procMat*state + contMat*gravAcc;

        end

        function [stateEstimate, measUpdateBool, hasInitialMeasurement, ...
                stateCovar, innovation, innovationCovar, gain, ...
                postFitResidual, pseudoTimeStepOut, pseudoState, ...
                pseudoInnovCovarOut, pseudoGainOut, pseudoStateCovar] ...
                = stepImpl(obj, gravAccVec, observation, observeBool)
            obj.MeasUpdateBool = observeBool;
            
            n = obj.PseudoTimeSteps + 1;

            pseudoTimeStepOut = nan(1, n);
            pseudoState = nan(6, n);
            pseudoInnovCovarOut = nan(6, 6, n);
            pseudoGainOut = nan(6, 6, n);
            pseudoStateCovar = nan(6, 6, n);

            % Use the first valid measurement as the initial estimate. This
            % avoids propagating the placeholder InitialState before the
            % filter has received any real measurement data.
            if ~obj.HasInitialMeasurement && obj.MeasUpdateBool
                measurement = observation(:);
                obj.State = measurement;
                obj.StateCovar = obj.MeasurementNoiseCovar;
                obj.Innovation = zeros(6, 1);
                obj.InnovationCovar = obj.MeasurementNoiseCovar;
                obj.Gain = eye(6);
                obj.PostFitResidual = zeros(6, 1);
                obj.HasInitialMeasurement = true;
                obj.MeasurementCount = 1;
            elseif obj.HasInitialMeasurement
                % Predict the state and covariance.
                predictedState = obj.statePropagation(obj.State, gravAccVec);
                predictedCovar = obj.ProcModel * obj.StateCovar * ...
                obj.ProcModel' + obj.ProcessNoiseCovar;
            
                obj.State = predictedState;
                obj.StateCovar = predictedCovar;   
                

                % Initialize Pseudotime variables
                pseudoTimeStepOut = (0:obj.PseudoTimeSteps) / ...
                    obj.PseudoTimeSteps;
    
                if obj.MeasUpdateBool
                    measurement = observation(:);
                    obj.MeasurementCount = obj.MeasurementCount + 1;
    
                    obj.Innovation = measurement - ...
                        obj.MeasModel * obj.State;
                    obj.InnovationCovar = obj.MeasModel * ...
                            obj.StateCovar * obj.MeasModel' + ...
                            obj.MeasurementNoiseCovar;
                    
                    smdPos = obj.Innovation(1:3)' * ...
                        (obj.InnovationCovar(1:3, 1:3) \ obj.Innovation(1:3));
    
                    smdVel = obj.Innovation(4:6)' * ...
                        (obj.InnovationCovar(4:6, 4:6) \ obj.Innovation(4:6));
    
                    if obj.MeasurementCount > obj.OutlierRejectionDelay
                        posOutBool = (smdPos > obj.Chi2Bound);
                        velOutBool = (smdVel > obj.Chi2Bound);
                    else
                        posOutBool = false;
                        velOutBool = false;
                    end
                    
                    % Step 2: Initialize update for PseudoTime=0
                    pseudoTime = 0;
                    
                    % Step 2.1: Calculate Mean, Covariance, Meas Noise
                    pseudoTimeDelta = 1/obj.PseudoTimeSteps;
                    obj.State = predictedState;
                    obj.StateCovar = predictedCovar;
                    
    
                    %% No Outliers
                    if ((~posOutBool) && (~velOutBool))
                        
                        pseudoMeasCovar = obj.MeasurementNoiseCovar / pseudoTimeDelta;
    
                        %Initialize PseudoTime Tracking Variables
                        pseudoState = zeros(6, (obj.PseudoTimeSteps + 1));
                        pseudoInnovCovarOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoGainOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoStateCovar = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        
                        % Step 2.2: Initialize Psuedotime output variables 
                        pseudoTimeStepOut(:, 1) = pseudoTime;
                        pseudoState(:, 1) = obj.State;
                        pseudoInnovCovarOut(:, :, 1) = zeros(6,6);
                        pseudoGainOut(:, :, 1) = zeros(6,6);
                        pseudoStateCovar(:, :, 1) = obj.StateCovar;
        
                        % Step 3: Pseudotime Recursion
                        for i=1:obj.PseudoTimeSteps
                            pseudoTime = i * pseudoTimeDelta;

                            Pxx = obj.StateCovar;
                            H = obj.MeasModel;
                            
                            Pxh = Pxx * H';
                            Phh = H * Pxx * H';
                        
                            % Step 3.1 & 3.2: Calculate Innovation Covar & Calculate Gain
                            % Equation 11b from Adap. Bay. Infr. paper
                            pseudoInnovCovar = Phh + pseudoMeasCovar;
                            pseudoGain = Pxh / pseudoInnovCovar;
                
                            % Step 3.3 & Step 3.4: Calculate Innovation & Posteriori State
                            % Equation 10b from DeMars 2025 Adapt. Bay. Infr. 
                            pseudoInnovation = measurement - H * obj.State;
                            obj.State = obj.State + pseudoGain * pseudoInnovation;
            
                            % Step 3.5: Calculate Posteriori Covariance
                            % Equation 10c from DeMars 2025 Adapt. Bay. Infr.
                            obj.StateCovar = Pxx - pseudoGain * Phh * pseudoGain' ...
                                - pseudoGain * pseudoMeasCovar * pseudoGain';
            
                            obj.StateCovar = (obj.StateCovar + obj.StateCovar') / 2;
        
                            % Step 3.6 Save variables to outputs
        
                            pseudoTimeStepOut(:, i+1) = pseudoTime;
                            pseudoState(:, i+1) = obj.State;
                            pseudoInnovCovarOut(:, :, i+1) = pseudoInnovCovar;
                            pseudoGainOut(:, :, i+1) = pseudoGain;
                            pseudoStateCovar(:, :, i+1) = obj.StateCovar; 
        
                        end
                        % Step 4: Finish Measurement Update
                        % obj.InnovationCovar = pseudoInnovCovar;
                        obj.Gain = pseudoGain;
                        obj.PostFitResidual = measurement - ...
                            obj.MeasModel * obj.State;
    
                    %% Position Outlier
                    
                    elseif ((posOutBool) && (~velOutBool))
                        
                        measurementVel = measurement(4:6);
                        MeasModelVel = obj.MeasModel(4:6, :);
                        MeasurementNoiseCovarVel = obj.MeasurementNoiseCovar(4:6, 4:6);
                        
                        pseudoMeasCovar = MeasurementNoiseCovarVel / pseudoTimeDelta;
                        
                        pseudoState = zeros(6, (obj.PseudoTimeSteps + 1));
                        pseudoInnovCovarOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoGainOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoStateCovar = zeros(6, 6, (obj.PseudoTimeSteps + 1));
    
                        % Step 2.2: Initialize Psuedotime output variables 
                        
                        pseudoTimeStepOut(:, 1) = pseudoTime;
                        pseudoState(:, 1) = obj.State;
                        pseudoInnovCovarOut(:, :, 1) = zeros(6,6);
                        pseudoGainOut(:, :, 1) = zeros(6,6);
                        pseudoStateCovar(:, :, 1) = obj.StateCovar;
        
                        % Step 3: Pseudotime Recursion
                        for i=1:obj.PseudoTimeSteps
                            pseudoTime = i * pseudoTimeDelta;
                        
                            % Step 3.1 & 3.2: Calculate Innovation Covar & Gain
                            % Equation 11b from DeMars 2025 Adapt. Bay. Infr.
                            pseudoInnovCovar = MeasModelVel * obj.StateCovar() *...
                               MeasModelVel' + pseudoMeasCovar;
                            pseudoGain = (obj.StateCovar*MeasModelVel')/pseudoInnovCovar;
                
                            % Step 3.3 & Step 3.4: Calculate Innovation & Posteriori State
                            % Equation 10b from DeMars 2025 Adapt. Bay. Infr. 
                            innovationVel = measurementVel - MeasModelVel*obj.State;
                            obj.State = obj.State + pseudoGain * innovationVel;
            
                            % Step 3.5: Calculate Posteriori Covariance
                            % Equation 10c from DeMars 2025 Adapt. Bay. Infr.
                            obj.StateCovar = obj.StateCovar - (pseudoGain * (MeasModelVel...
                                * obj.StateCovar *  MeasModelVel') * pseudoGain')...
                                - pseudoGain * pseudoMeasCovar * pseudoGain';
            
                            obj.StateCovar = (obj.StateCovar + obj.StateCovar') / 2;
        
                            % Step 3.6 Save variables to outputs
        
                            pseudoTimeStepOut(:, i+1) = pseudoTime;
                            pseudoState(:, i+1) = obj.State;
                            pseudoInnovCovarOut(4:6, 4:6, i+1) = pseudoInnovCovar;
                            pseudoGainOut(:, 4:6, i+1) = pseudoGain;
                            pseudoStateCovar(:, :, i+1) = obj.StateCovar; 
        
                        end
                        % Step 4: Finish Measurement Update
                        obj.Gain = zeros(6,6);
                        obj.Gain(:,4:6) = pseudoGain;
                        
                        PostFitResidualVel = measurementVel - ...
                                MeasModelVel * obj.State;
                        obj.PostFitResidual = zeros(6,1);
                        obj.PostFitResidual(4:6) = PostFitResidualVel;
    
                        %obj.InnovationCovar = pseudoInnovCovar;
                    
    
                    %% Velocity Outlier
                    elseif ((~posOutBool) && (velOutBool))
                        
                        measurementPos = measurement(1:3);
                        MeasModelPos = obj.MeasModel(1:3, :);
                        MeasurementNoiseCovarPos = obj.MeasurementNoiseCovar(1:3, 1:3);
                        
                        pseudoMeasCovar = MeasurementNoiseCovarPos / pseudoTimeDelta;
                        
                        pseudoState = zeros(6, (obj.PseudoTimeSteps + 1));
                        pseudoInnovCovarOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoGainOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoStateCovar = zeros(6, 6, (obj.PseudoTimeSteps + 1));
    
                        % Step 2.2: Initialize Psuedotime output variables 
                        
                        pseudoTimeStepOut(:, 1) = pseudoTime;
                        pseudoState(:, 1) = obj.State;
                        pseudoInnovCovarOut(:, :, 1) = zeros(6,6);
                        pseudoGainOut(:, :, 1) = zeros(6,6);
                        pseudoStateCovar(:, :, 1) = obj.StateCovar;
        
                        % Step 3: Pseudotime Recursion
                        for i=1:obj.PseudoTimeSteps
                            pseudoTime = i * pseudoTimeDelta;
                        
                            % Step 3.1 & 3.2: Calculate Innovation Covar & Gain
                            % Equation 11b from DeMars 2025 Adapt. Bay. Infr.
                            pseudoInnovCovar = MeasModelPos * obj.StateCovar() *...
                               MeasModelPos' + pseudoMeasCovar;
                            pseudoGain = (obj.StateCovar*MeasModelPos')/pseudoInnovCovar;
                
                            % Step 3.3 & Step 3.4: Calculate Innovation & Posteriori State
                            % Equation 10b from DeMars 2025 Adapt. Bay. Infr. 
                            innovationVel = measurementPos - MeasModelPos*obj.State;
                            obj.State = obj.State + pseudoGain * innovationVel;
            
                            % Step 3.5: Calculate Posteriori Covariance
                            % Equation 10c from DeMars 2025 Adapt. Bay. Infr.
                            obj.StateCovar = obj.StateCovar - (pseudoGain * (MeasModelPos...
                                * obj.StateCovar *  MeasModelPos') * pseudoGain')...
                                - pseudoGain * pseudoMeasCovar * pseudoGain';
            
                            obj.StateCovar = (obj.StateCovar + obj.StateCovar') / 2;
        
                            % Step 3.6 Save variables to outputs
        
                            pseudoTimeStepOut(:, i+1) = pseudoTime;
                            pseudoState(:, i+1) = obj.State;
                            pseudoInnovCovarOut(1:3, 1:3, i+1) = pseudoInnovCovar;
                            pseudoGainOut(:, 1:3, i+1) = pseudoGain;
                            pseudoStateCovar(:, :, i+1) = obj.StateCovar; 
        
                        end
                        % Step 4: Finish Measurement Update
                        obj.Gain = zeros(6,6);
                        obj.Gain(:,1:3) = pseudoGain;
                        
                        PostFitResidualVel = measurementPos - ...
                                MeasModelPos * obj.State;
                        obj.PostFitResidual = zeros(6,1);
                        obj.PostFitResidual(1:3) = PostFitResidualVel;
    
                        %obj.InnovationCovar = pseudoInnovCovar;
    
    
                    else
                        obj.State = predictedState;
                        obj.StateCovar = 0.5 * ...
                            (predictedCovar + predictedCovar');
                        %obj.Innovation = zeros(9, 1);
                        %obj.InnovationCovar = zeros(9);
                        obj.Gain = zeros(6,6);
                        obj.PostFitResidual = nan(6, 1);
                        
                        %Initialize PseudoTime Tracking Variables
                        pseudoState = zeros(6, (obj.PseudoTimeSteps + 1));
                        pseudoInnovCovarOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoGainOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoStateCovar = zeros(6, 6, (obj.PseudoTimeSteps + 1));
    
                        pseudoTimeStepOut(:, :) = NaN;
                        pseudoState(:, :) = NaN;
                        pseudoInnovCovarOut(:, :, :) = NaN;
                        pseudoGainOut(:, :, :) = NaN;
                        pseudoStateCovar(:, :, :) = NaN;
                    end
                else
                        %Initialize PseudoTime Tracking Variables
                        pseudoState = zeros(6, (obj.PseudoTimeSteps + 1));
                        pseudoInnovCovarOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoGainOut = zeros(6, 6, (obj.PseudoTimeSteps + 1));
                        pseudoStateCovar = zeros(6, 6, (obj.PseudoTimeSteps + 1));
    
                        pseudoTimeStepOut(:, :) = NaN;
                        pseudoState(:, :) = NaN;
                        pseudoInnovCovarOut(:, :, :) = NaN;
                        pseudoGainOut(:, :, :) = NaN;
                        pseudoStateCovar(:, :, :) = NaN;

                        obj.Gain = zeros(6,6);
                        obj.PostFitResidual = nan(6,1);
                end
            end

            % Publish the state estimate and diagnostic discrete states on
            % separate, fixed-size output ports.
            stateEstimate = reshape(obj.State, size(observation));
            measUpdateBool = obj.MeasUpdateBool;
            hasInitialMeasurement = obj.HasInitialMeasurement;
            stateCovar = obj.StateCovar;
            innovation = obj.Innovation;
            innovationCovar = obj.InnovationCovar;
            gain = obj.Gain;
            postFitResidual = obj.PostFitResidual;
        end

        function resetImpl(obj)
            % Restore every discrete state to its configured initial value.
            obj.State = obj.InitialState;
            obj.StateCovar = obj.InitialCovar;
            obj.Innovation = obj.InitialInnovation;
            obj.InnovationCovar = obj.InitialInnovationCovar;
            obj.Gain = zeros(6,6);
            obj.PostFitResidual = zeros(6,1);
            obj.MeasUpdateBool = true;
            obj.HasInitialMeasurement = false;
            obj.MeasurementCount = 0;
        end
        
        % function validatePropertiesImpl(obj)
        %     % Validate scalar and vector configuration properties.
        %     obj.validateMeasurementUpdateFlag();
        %     validateattributes(obj.TimeStep, {'double'}, ...
        %         {'real', 'finite', 'scalar', 'positive'}, ...
        %         mfilename, 'TimeStep');
        %     validateattributes(obj.MeasNoiseSD, {'double'}, ...
        %         {'real', 'finite', 'vector', 'numel', 9, 'nonnegative'}, ...
        %         mfilename, 'MeasNoiseSD');
        %     validateattributes(obj.ProcNoiseSD, {'double'}, ...
        %         {'real', 'finite', 'vector', 'numel', 9, 'nonnegative'}, ...
        %         mfilename, 'ProcNoiseSD');
        %     validateattributes(obj.InitialState, {'double'}, ...
        %         {'real', 'finite', 'vector', 'numel', 9}, ...
        %         mfilename, 'InitialState');
        %     validateattributes(obj.InitialInnovation, {'double'}, ...
        %         {'real', 'finite', 'vector', 'numel', 9}, ...
        %         mfilename, 'InitialInnovation');
        % 
        %     obj.validateOptionalMatrix(obj.InitialCovar, ...
        %         'InitialCovar', true);
        %     obj.validateOptionalMatrix(obj.InitialInnovationCovar, ...
        %         'InitialInnovationCovar', true);
        %     obj.validateOptionalMatrix(obj.ProcessNoiseCovar, ...
        %         'ProcessNoiseCovar', true);
        %     obj.validateOptionalMatrix(obj.MeasurementNoiseCovar, ...
        %         'MeasurementNoiseCovar', true);
        %     obj.validateOptionalMatrix(obj.ProcModel, ...
        %         'ProcModel', false);
        %     obj.validateOptionalMatrix(obj.MeasModel, ...
        %         'MeasModel', false);
        % end
        % 
        % function validateInputsImpl(~, observation)
        %     % The algorithm accepts one real, finite nine-element vector.
        %     validateattributes(observation, {'double'}, ...
        %         {'real', 'finite', 'vector', 'numel', 9}, ...
        %         mfilename, 'observation');
        % end
        % 
        % function processTunedPropertiesImpl(obj)
        %     obj.validateMeasurementUpdateFlag();
        % end

        function n = getNumInputsImpl(~)
            n = 3;
        end

        function n = getNumOutputsImpl(~)
            n = 13;
        end

        function [sz1, sz2, sz3, sz4, sz5, sz6, sz7, sz8, sz9, sz10, ...
                sz11, sz12, sz13] = getOutputSizeImpl(obj)
            sz1 = propagatedInputSize(obj, 2);
            sz2 = [1 1];
            sz3 = [1 1];
            sz4 = [6 6];
            sz5 = [6 1];
            sz6 = [6 6];
            sz7 = [6 6];
            sz8 = [6 1];
            sz9 = [1 (obj.PseudoTimeSteps + 1)];
            sz10 = [6 (obj.PseudoTimeSteps + 1)];
            sz11 = [6 6 (obj.PseudoTimeSteps + 1)];
            sz12 = [6 6 (obj.PseudoTimeSteps + 1)];
            sz13 = [6 6 (obj.PseudoTimeSteps + 1)];
        end

        function [dt1, dt2, dt3, dt4, dt5, dt6, dt7, dt8, dt9, dt10, ...
                dt11, dt12, dt13] = getOutputDataTypeImpl(~)
            dt1 = 'double';
            dt2 = 'logical';
            dt3 = 'logical';
            dt4 = 'double';
            dt5 = 'double';
            dt6 = 'double';
            dt7 = 'double';
            dt8 = 'double';
            dt9 = 'double';
            dt10 = 'double';
            dt11 = 'double';
            dt12 = 'double';
            dt13 = 'double';
        end

        function [c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, ...
                c12, c13] = isOutputComplexImpl(~)
            c1 = false;
            c2 = false;
            c3 = false;
            c4 = false;
            c5 = false;
            c6 = false;
            c7 = false;
            c8 = false;
            c9 = false;
            c10 = false;
            c11 = false;
            c12 = false;
            c13 = false;
        end

        function [f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, ...
                f13] = isOutputFixedSizeImpl(~)
            f1 = true;
            f2 = true;
            f3 = true;
            f4 = true;
            f5 = true;
            f6 = true;
            f7 = true;
            f8 = true;
            f9 = true;
            f10 = true;
            f11 = true;
            f12 = true;
            f13 = true;
        end

        function flag = supports1DVectorsImpl(~)
            flag = true;
        end

        function icon = getIconImpl(~)
            icon = "Cartesian 6-State Parameter Flow Filter";
        end

        function [name1, name2, name3] = getInputNamesImpl(~)
            name1 = 'J2 determined acceleration';
            name2 = 'measurement';
            name3 = 'observation update (Bool)';
        end

        function [name1, name2, name3, name4, name5, name6, name7, ...
                name8, name9, name10, name11, name12, name13] = getOutputNamesImpl(~)
            name1 = 'stateEstimate';
            name2 = 'MeasUpdateBool';
            name3 = 'HasInitialMeasurement';
            name4 = 'StateCovar';
            name5 = 'Innovation';
            name6 = 'InnovationCovar';
            name7 = 'Gain';
            name8 = 'PostFitResidual';
            name9 = 'pseudoTimeStepOut';
            name10 = 'pseudoState';
            name11 = 'pseudoInnovCovarOut';
            name12 = 'pseudoGainOut';
            name13 = 'pseudoStateCovar';
        end

        function [sz, dt, cp] = getDiscreteStateSpecificationImpl(~,name)
            switch name
                case 'State'
                    sz = [6 1];     
                    dt = 'double';    
                    cp = false;
                case 'StateCovar'
                    sz = [6 6];
                    dt = 'double';
                    cp = false;
                case 'Innovation'
                    sz = [6 1];     
                    dt = 'double';    
                    cp = false;
                case 'InnovationCovar'
                    sz = [6 6];
                    dt = 'double';
                    cp = false;
                case 'Gain'
                    sz = [6 6];
                    dt = 'double';
                    cp = false;
                case 'PostFitResidual'
                    sz = [6 1];     
                    dt = 'double';    
                    cp = false;
                case 'MeasUpdateBool'
                    sz = [1 1];     
                    dt = 'boolean';    
                    cp = false;
                case 'HasInitialMeasurement'
                    sz = [1 1];     
                    dt = 'boolean';    
                    cp = false;
                case 'MeasurementCount'
                    sz = [1 1];
                    dt = 'double';
                    cp = false;
            end
        end
    end

    % methods (Access = private)
    %     function validateMeasurementUpdateFlag(obj)
    %         validateattributes(obj.MeasUpdateBool, ...
    %             {'logical', 'double'}, {'real', 'finite', 'scalar'}, ...
    %             mfilename, 'MeasUpdateBool');
    %         if ~islogical(obj.MeasUpdateBool) && ...
    %                 ~ismember(obj.MeasUpdateBool, [0, 1])
    %             error('CartesianPosVelKalmanFilterSys:InvalidUpdateFlag', ...
    %                 'MeasUpdateBool must be logical or numeric 0 or 1.');
    %         end
    %     end
    % 
    %     function validateOptionalMatrix(~, value, propertyName, ...
    %             requireSymmetry)
    %         if isempty(value)
    %             return;
    %         end
    % 
    %         validateattributes(value, {'double'}, ...
    %             {'real', 'finite', 'size', [9, 9]}, ...
    %             mfilename, propertyName);
    % 
    %         if requireSymmetry
    %             tolerance = 100 * eps(max(1, norm(value, 'fro')));
    %             if norm(value - value', 'fro') > tolerance
    %                 error('CartesianPosVelKalmanFilterSys:NotSymmetric', ...
    %                     '%s must be symmetric.', propertyName);
    %             end
    % 
    %             if min(eig(0.5 * (value + value'))) < -tolerance
    %                 error('CartesianPosVelKalmanFilterSys:NotPSD', ...
    %                     '%s must be positive semidefinite.', propertyName);
    %             end
    %         end
    %     end
    % end
end
