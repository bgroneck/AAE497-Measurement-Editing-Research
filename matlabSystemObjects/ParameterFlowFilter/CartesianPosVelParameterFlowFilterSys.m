classdef CartesianPosVelParameterFlowFilterSys < matlab.System
    % Linear Cartesian Discrete Parameter Flow filter.
    %
    % The nine-element state and measurement vectors are ordered as
    %
    %   [x; y; z; vx; vy; vz; ax; ay; az]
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

        % Standard deviations for position, velocity, and acceleration.
        MeasNoiseSD = [100, 100, 100, 25, 25, 25, ...
            1e-1, 1e-1, 1e-1]
        ProcNoiseSD = [ .5, .5, .5, .05, .05, .05, ...
            0.003, 0.003, 0.003]

        % Initial filter values. Empty covariance properties are derived
        % from the corresponding standard-deviation vectors during setup.
        InitialState = ones(9,1)
        % InitialCovar = [diag([100, 100, 100, 25, 25, 25, ...
        %     1e-2, 1e-2, 1e-2])^2]
        InitialInnovation = ones(9, 1)
        % InitialInnovationCovar = [diag([1000, 1000, 1000, 250, 250, 250, ...
        %     3e-4, 3e-4, 3e-4])^2]

        % Optional covariance overrides. When empty, Q and R are formed as
        % diag(ProcNoiseSD.^2) and diag(MeasNoiseSD.^2), respectively.


        % Optional model overrides. Empty values select the built-in
        % constant-acceleration process model and identity measurement model.
        % ProcModel = eye(9) + diag(ones(6,1),3) %diag(repmat(val, row, col), offset)
        MeasModel = eye(9)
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
    end

    properties (Access = private)
        ProcModel = zeros(9,9)
        ProcessNoiseCovar = zeros(9,9)
        MeasurementNoiseCovar = zeros(9,9)
        
        InitialCovar = zeros(9,9)
        InitialInnovationCovar = zeros(9,9)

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
        
            obj.ProcModel = [ ...
                I3, dt*I3, 0.5*dt^2*I3;
                Z3, I3,    dt*I3;
                Z3, Z3,    I3];
        
            obj.ProcessNoiseCovar = diag(obj.ProcNoiseSD.^2);
            obj.MeasurementNoiseCovar = diag(obj.MeasNoiseSD.^2);

            obj.InitialInnovationCovar = diag(obj.ProcNoiseSD.^2);
            obj.InitialCovar = diag(obj.MeasNoiseSD.^2);
            % % Resolve model and covariance defaults once before filtering.
            % obj.State(:) = obj.InitialState(:);
            % obj.StateCovar(:,:) = obj.InitialCovar;
            % obj.Innovation = obj.InitialInnovation(:);
            % obj.InnovationCovar(:,:) = obj.InitialInnovationCovar;
            % obj.Gain(:,:) = eye(9,9);
            % obj.PostFitResidual(:) = zeros(9,1);
        end

        function y = stepImpl(obj, observation, observeBool)
            obj.MeasUpdateBool = observeBool;

            % Use the first valid measurement as the initial estimate. This
            % avoids propagating the placeholder InitialState before the
            % filter has received any real measurement data.
            if ~obj.HasInitialMeasurement && obj.MeasUpdateBool
                measurement = observation(:);
                obj.State = measurement;
                obj.StateCovar = obj.MeasurementNoiseCovar;
                obj.Innovation = zeros(9, 1);
                obj.InnovationCovar = obj.MeasurementNoiseCovar;
                obj.Gain = eye(9);
                obj.PostFitResidual = zeros(9, 1);
                obj.HasInitialMeasurement = true;

                y = reshape(obj.State, size(observation));
                return
            end

            % Step 1: Refresh acceleration at the beginning of the interval,
            % apply the existing transition, then make the acceleration
            % component consistent with the propagated position.
            propagationState = obj.State;
            propagationState(7:9) = ...
                J2GravModel(propagationState(1:3));
            predictedState = obj.ProcModel * propagationState;
            predictedState(7:9) = ...
                J2GravModel(predictedState(1:3));
            predictedCovar = obj.ProcModel * obj.StateCovar * ...
                obj.ProcModel' + obj.ProcessNoiseCovar;

            if obj.MeasUpdateBool
                measurement = observation(:);
                obj.Innovation = measurement - obj.State;
                % Step 2: Initialize update for PseudoTime=0
                pseudoTime = 0;

                % Step 2.1: Calculate Mean, Covariance, Meas Noise
                pseudoTimeDelta = 1/obj.PseudoTimeSteps;
                obj.State = predictedState;
                obj.StateCovar = predictedCovar;
                pseudoMeasCovar = obj.MeasurementNoiseCovar / pseudoTimeDelta;
                
                % Step 3: Pseudotime Recursion
                for i=1:obj.PseudoTimeSteps
                    pseudoTime = pseudoTime + pseudoTimeDelta;
                
                    % Step 3.1: Calculate Innovation Covar
                    pseudoInnovationCovar = obj.StateCovar + pseudoMeasCovar;
    
                    % Step 3.2: Calculate Gain
                    pseudoGain = obj.StateCovar/pseudoInnovationCovar;
        
                    % Step 3.3: Calculate Innovation
                    obj.Innovation = measurement - obj.State;
    
                    % Step 3.4: Calculate Posteriori State
                    obj.State = obj.State + pseudoGain * obj.Innovation;
    
                    % Step 3.5: Calculate Posteriori Covariance
                    obj.StateCovar = obj.StateCovar - pseudoGain * ...
                        obj.StateCovar * pseudoGain' - pseudoGain * ...
                        pseudoMeasCovar * pseudoGain';
    
                    obj.StateCovar = (obj.StateCovar + obj.StateCovar') / 2;

                end
                % Step 4: Finish Measurement Update
                obj.PostFitResidual = measurement - ...
                    obj.MeasModel * obj.State;

            else
                obj.State = predictedState;
                obj.StateCovar = 0.5 * ...
                    (predictedCovar + predictedCovar');
                %obj.Innovation = zeros(9, 1);
                %obj.InnovationCovar = zeros(9);
                %obj.Gain = zeros(9);
                %obj.PostFitResidual = zeros(9, 1);
            end

            % Preserve the input vector orientation at the output.
            y = reshape(obj.State, size(observation));
        end

        function resetImpl(obj)
            % Restore every discrete state to its configured initial value.
            obj.State = obj.InitialState;
            obj.StateCovar = obj.InitialCovar;
            obj.Innovation = obj.InitialInnovation;
            obj.InnovationCovar = obj.InitialInnovationCovar;
            obj.Gain = zeros(9,9);
            obj.PostFitResidual = zeros(9,1);
            obj.MeasUpdateBool = true;
            obj.HasInitialMeasurement = false;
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
            n = 2;
        end

        function n = getNumOutputsImpl(~)
            n = 1;
        end

        function sz = getOutputSizeImpl(obj)
            sz = propagatedInputSize(obj, 1);
        end

        function dt = getOutputDataTypeImpl(~)
            dt = 'double';
        end

        function c = isOutputComplexImpl(~)
            c = false;
        end

        function f = isOutputFixedSizeImpl(~)
            f = true;
        end

        function flag = supports1DVectorsImpl(~)
            flag = true;
        end

        function icon = getIconImpl(~)
            icon = "Cartesian 9-State Parameter Flow Filter";
        end

        function [name1, name2] = getInputNamesImpl(~)
            name1 = 'measurement';
            name2 = 'observation update (Bool)';
        end

        function name = getOutputNamesImpl(~)
            name = 'stateEstimate';
        end

        function [sz, dt, cp] = getDiscreteStateSpecificationImpl(~,name)
            switch name
                case 'State'
                    sz = [9 1];     
                    dt = 'double';    
                    cp = false;
                case 'StateCovar'
                    sz = [9 9];
                    dt = 'double';
                    cp = false;
                case 'Innovation'
                    sz = [9 1];     
                    dt = 'double';    
                    cp = false;
                case 'InnovationCovar'
                    sz = [9 9];
                    dt = 'double';
                    cp = false;
                case 'Gain'
                    sz = [9 9];
                    dt = 'double';
                    cp = false;
                case 'PostFitResidual'
                    sz = [9 1];     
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
