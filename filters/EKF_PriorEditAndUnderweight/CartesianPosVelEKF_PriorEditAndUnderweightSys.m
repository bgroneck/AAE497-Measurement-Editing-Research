classdef CartesianPosVelEKF_PriorEditAndUnderweightSys < matlab.System
    % Six-state extended Kalman filter with range/angle measurements.
    %
    % The six-element state vector is ordered as
    %
    %   [x; y; z; vx; vy; vz]
    %
    % Measurements are [range; azimuth; elevation] in metres and radians.
    % Measurement correction is enabled by the observeBool input.

    properties
        % Enable or disable the measurement-correction portion of the step.
        
    end

    properties (Nontunable)
        % Sample interval used by the state-transition model.
        TimeStep = 1
        
        % # of steps without outlier rejection, prevents incorrect init.
        OutlierRejectionDelay = 10

        %Measurement Underweightinghting Factor, 0 < p < 1
        UnderWeightFactor = 5/6
        
        % Outlier Cutoff Chi2 values
        Chi2Bound = 16.266

        % Standard deviations for range, azimuth, and elevation.
        MeasNoiseSD = [1000, 0.00014286, 0.00014286]
        % Standard deviations for position and velocity.
        ProcNoiseSD = [0.5, 0.5, 0.5, 3, 3, 3]

        % Initial filter values.
        InitialState = ones(6, 1)
        % InitialCovar = [diag([100, 100, 100, 25, 25, 25, ...
        %     1e-2, 1e-2, 1e-2])^2]
        InitialInnovation = ones(3, 1)
        % InitialInnovationCovar = [diag([1000, 1000, 1000, 250, 250, 250, ...
        %     3e-4, 3e-4, 3e-4])^2]



        % MeasModel = eye(6)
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
        ProcessNoiseCovar = zeros(6,6)
        MeasurementNoiseCovar = zeros(3,3)
        
        InitialCovar = zeros(6,6)
        InitialInnovationCovar = zeros(3,3)

        
        % ProcessNoiseCovar = [diag([1000, 1000, 1000, 250, 250, 250, ...
        %     1e-1, 1e-1, 1e-1])^2]
        % MeasurementNoiseCovar = [diag([100, 100, 100, 25, 25, 25, ...
        %     1e-2, 1e-2, 1e-2])^2]
    end

    % methods
    %
    %
    % end

    methods (Access = protected)
        function setupImpl(obj, ~)
        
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
        
        function stateInMeasSpace = state2Meas(~, state)
            % z = h(x)
            
            x = state(1);
            y = state(2);
            z = state(3);
            rho = (x^2 + y^2 + z^2)^0.5;
            
            zVec = zeros(3,1);
            zVec(1) = rho;
            zVec(2) = atan2(y,x);
            zVec(3) = atan2(z,(x^2 + y^2)^0.5);

            stateInMeasSpace = zVec;

        end

        function statePrior = statePropagation(obj, state)
            % x_pre(k) = f(x_post(k-1)) 
            
            dt = obj.TimeStep;
            mu = 3.986004418E14;
            rho = (state(1)^2 + state(2)^2 + state(3)^2)^0.5;

            x = state(1);
            y = state(2);
            z = state(3);
            
            stateDelta = zeros(6,1);
            stateDelta(1) = state(4);
            stateDelta(2) = state(5);
            stateDelta(3) = state(6);
            stateDelta(4) = -(mu*x/(rho^3));
            stateDelta(5) = -(mu*y/(rho^3));
            stateDelta(6) = -(mu*z/(rho^3));

            statePrior = state + stateDelta*dt; 

        end
        
        function phiMatOut = phiJacobian(~, state)
            I3 = eye(3);
            Z3 = zeros(3);
            mu = 3.986004418E14;
            
            x = state(1);
            y = state(2);
            z = state(3);

            rho = (x^2 + y^2 + z^2)^0.5;
            multConst = mu / (rho^5);

            A = zeros(3,3);
            A(1,1) = -rho^2 + 3*(x^2);
            A(2,2) = -rho^2 + 3*(y^2);
            A(3,3) = -rho^2 + 3*(z^2);

            A(2,1) = 3*x*y;
            A(1,2) = A(2,1);
            A(3,1) = 3*x*z;
            A(1,3) = A(3,1);
            A(3,2) = 3*y*z;
            A(2,3) = A(3,2);

            phiMat = zeros(6,6);
            phiMat(1:3,1:3) = Z3;
            phiMat(1:3,4:6) = I3; 
            phiMat(4:6,1:3) = multConst*A;
            phiMat(4:6,4:6) = Z3;
            
            phiMatOut = phiMat;

        end

        function MeasMatOut = measJacobian(~, state)
            Z3 = zeros(3);
            
            x = state(1);
            y = state(2);
            z = state(3);

            rho = (x^2 + y^2 + z^2)^0.5;

            B = zeros(3,3);
            B(1,1) = x/rho;
            B(1,2) = y/rho;
            B(1,3) = z/rho;
            B(2,1) = -y/(x^2+y^2);
            B(2,2) = x/(x^2+y^2);
            B(2,3) = 0;
            B(3,1) = (-z*x)/( (x^2+y^2)^0.5 * rho^2 );
            B(3,2) = (-z*y)/( (x^2+y^2)^0.5 * rho^2 );
            B(3,3) = (x^2 + y^2)^0.5 / rho^2;
            
            measMat = zeros(3,6);
            measMat(1:3,1:3) = B;
            measMat(1:3,4:6) = Z3; 
            
            MeasMatOut = measMat;

        end

        function [stateEstimate, measUpdateBool, hasInitialMeasurement, ...
                stateCovar, innovation, innovationCovar, gain, ...
                postFitResidual] = stepImpl( ...
                obj, truthState, observation, observeBool)
            obj.MeasUpdateBool = observeBool;



            % Use the first valid measurement as the initial estimate. This
            % avoids propagating the placeholder InitialState before the
            % filter has received any real measurement data.
            if ~obj.HasInitialMeasurement && obj.MeasUpdateBool
                initialSD = [1000, 1000, 1000, 10, 10, 10];
                obj.State = truthState(:) + initialSD'.*randn(6,1);
                obj.StateCovar = diag(initialSD.^2);
                obj.Innovation = zeros(3, 1);
                obj.InnovationCovar = obj.MeasurementNoiseCovar;
                obj.Gain = zeros(6,3);
                obj.PostFitResidual = zeros(3, 1);
                obj.HasInitialMeasurement = true;
                obj.MeasurementCount = 1;

            elseif obj.HasInitialMeasurement
                % Predict the state and covariance.
                predictedState = obj.statePropagation(obj.State);
                discretePropMat = eye(6) + obj.phiJacobian(obj.State)*obj.TimeStep;
                predictedCovar = discretePropMat * obj.StateCovar * ...
                    discretePropMat' + obj.ProcessNoiseCovar;
    
                if obj.MeasUpdateBool
                    measurement = observation(:);
                    obj.MeasurementCount = obj.MeasurementCount + 1;
                    % Compute the innovation and optimal Kalman gain. Matrix
                    % right-division avoids explicitly inverting the innovation
                    % covariance.
                    obj.Innovation = measurement - ...
                        obj.state2Meas(predictedState);
                    obj.InnovationCovar = obj.measJacobian(predictedState) * ...
                        predictedCovar * obj.measJacobian(predictedState)' + ...
                        obj.MeasurementNoiseCovar;
                    
                    obj.Innovation(2:3) = atan2(sin(obj.Innovation(2:3)), ...
                              cos(obj.Innovation(2:3)));
                    
                    mahalanobisDist = obj.Innovation' * ...
                        (obj.InnovationCovar \ obj.Innovation);
    
                    if obj.MeasurementCount > obj.OutlierRejectionDelay
                        OutlierBool = (mahalanobisDist > obj.Chi2Bound);
    
                    else
                        OutlierBool = false;
    
                    end
    
                    %% No Outliers
                    if (~OutlierBool)
                      
                        H = obj.measJacobian(predictedState);
                        projectedCovar = H * predictedCovar * H';
                        p = obj.UnderWeightFactor;
                        % Apply underweighting only when projected state
                        % uncertainty exceeds the activation threshold.
                        % Matrix norms use the spectral (2-norm) convention.
                        if p < 1 && norm(projectedCovar, 2) > ...
                                (p / (1 - p)) * norm(obj.MeasurementNoiseCovar, 2)
                            obj.Gain = (p * (predictedCovar * H')) / ...
                                (projectedCovar + p * obj.MeasurementNoiseCovar);
                        else
                            obj.Gain = (predictedCovar * H') / ...
                                obj.InnovationCovar;
                        end
    
                        % Correct the state and use the Joseph covariance update to
                        % preserve symmetry and positive semidefiniteness.
                        obj.State = predictedState + obj.Gain * obj.Innovation;
                        correction = eye(6) - ...
                            obj.Gain * obj.measJacobian(predictedState);
                        obj.StateCovar = correction * predictedCovar * ...
                            correction' + obj.Gain * ...
                            obj.MeasurementNoiseCovar * obj.Gain';
                        obj.StateCovar = 0.5 * ...
                            (obj.StateCovar + obj.StateCovar');
                        obj.PostFitResidual = measurement - ...
                            obj.state2Meas(obj.State);
                        obj.PostFitResidual(2:3) = atan2( ...
                            sin(obj.PostFitResidual(2:3)), ...
                            cos(obj.PostFitResidual(2:3)));
                                            
                    % %% Position Outlier
                    % elseif ((posOutBool) && (~velOutBool))
                    % 
                    %     measurementVel = measurement(4:6);
                    %     MeasModelVel = obj.MeasModel(4:6, :);
                    %     MeasurementNoiseCovarVel = obj.MeasurementNoiseCovar(4:6, 4:6);
                    % 
                    %     InnovationVel = measurementVel - ...
                    %         MeasModelVel * predictedState;
                    %     InnovationCovarVel = MeasModelVel * ...
                    %         predictedCovar * MeasModelVel' + ...
                    %         MeasurementNoiseCovarVel;
                    % 
                    %     GainVel = (predictedCovar * MeasModelVel') / ...
                    %     InnovationCovarVel;
                    % 
                    %     % Correct the state and use the Joseph covariance update to
                    %     % preserve symmetry and positive semidefiniteness.
                    %     obj.State = predictedState + GainVel * InnovationVel;
                    %     correction = eye(6) - ...
                    %         GainVel * MeasModelVel;
                    %     obj.StateCovar = correction * predictedCovar * ...
                    %         correction' + GainVel * ...
                    %         MeasurementNoiseCovarVel * GainVel';
                    %     obj.StateCovar = 0.5 * ...
                    %         (obj.StateCovar + obj.StateCovar');
                    %     PostFitResidualVel = measurementVel - ...
                    %         MeasModelVel * obj.State;
                    % 
                    %     % Removed to avoid overwriting innovation used to
                    %     % reject measurements
                    %     % obj.Innovation = zeros(6,1);
                    %     % obj.Innovation(4:6) = InnovationVel;
                    %     % 
                    %     % obj.InnovationCovar = zeros(6,6);
                    %     % obj.InnovationCovar(4:6,4:6) = InnovationCovarVel;
                    % 
                    %     obj.Gain = zeros(6,6);
                    %     obj.Gain(:,4:6) = GainVel;
                    % 
                    %     obj.PostFitResidual = zeros(6,1);
                    %     obj.PostFitResidual(4:6) = PostFitResidualVel;
                    % 
                    % %% Velocity Outlier
                    % elseif ((~posOutBool) && (velOutBool))
                    % 
                    %     measurementPos = measurement(1:3);
                    %     MeasModelPos = obj.MeasModel(1:3, :);
                    %     MeasurementNoiseCovarPos = obj.MeasurementNoiseCovar(1:3, 1:3);
                    % 
                    %     InnovationPos = measurementPos - ...
                    %         MeasModelPos * predictedState;
                    %     InnovationCovarPos = MeasModelPos * ...
                    %         predictedCovar * MeasModelPos' + ...
                    %         MeasurementNoiseCovarPos;
                    % 
                    %     GainPos = (predictedCovar * MeasModelPos') / ...
                    %     InnovationCovarPos;
                    % 
                    %     % Correct the state and use the Joseph covariance update to
                    %     % preserve symmetry and positive semidefiniteness.
                    %     obj.State = predictedState + GainPos * InnovationPos;
                    %     correction = eye(6) - ...
                    %         GainPos * MeasModelPos;
                    %     obj.StateCovar = correction * predictedCovar * ...
                    %         correction' + GainPos * ...
                    %         MeasurementNoiseCovarPos * GainPos';
                    %     obj.StateCovar = 0.5 * ...
                    %         (obj.StateCovar + obj.StateCovar');
                    %     PostFitResidualPos = measurementPos - ...
                    %         MeasModelPos * obj.State;
                    % 
                    %     % Removed to avoid overwriting innovation used to
                    %     % reject measurements
                    %     % obj.Innovation = zeros(6,1);
                    %     % obj.Innovation(1:3) = InnovationPos;
                    %     % 
                    %     % obj.InnovationCovar = zeros(6,6);
                    %     % obj.InnovationCovar(1:3,1:3) = InnovationCovarPos;
                    % 
                    %     obj.Gain = zeros(6,6);
                    %     obj.Gain(:,1:3) = GainPos;
                    % 
                    %     obj.PostFitResidual = zeros(6,1);
                    %     obj.PostFitResidual(1:3) = PostFitResidualPos;
                    else
                        obj.State = predictedState;
                        obj.StateCovar = 0.5 * ...
                            (predictedCovar + predictedCovar');
                        % Innovation that results in rejected Pos and Vel
                        % is kept for documentation
                        % obj.Innovation = zeros(6, 1);
                        % obj.InnovationCovar = zeros(6);
                        obj.Gain = zeros(6,3);
                        obj.PostFitResidual = zeros(3, 1);
                    end
                else
                    obj.State = predictedState;
                    obj.StateCovar = 0.5 * ...
                        (predictedCovar + predictedCovar');
                    obj.Innovation = zeros(3, 1);
                    obj.InnovationCovar = zeros(3);
                    obj.Gain = zeros(6,3);
                    obj.PostFitResidual = zeros(3, 1);
                end
            end

            % Publish the state estimate and diagnostic discrete states on
            % separate, fixed-size output ports.
            stateEstimate = obj.State;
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
            obj.Gain = zeros(6, 3);
            obj.PostFitResidual = zeros(3,1);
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
            n = 8;
        end

        % [stateEstimate, measUpdateBool, hasInitialMeasurement, ...
        %         stateCovar, innovation, innovationCovar, gain, ...
        %         postFitResidual]

        function [sz1, sz2, sz3, sz4, sz5, sz6, sz7, sz8] = getOutputSizeImpl(obj)
            sz1 = [6 1];
            sz2 = [1 1];
            sz3 = [1 1];
            sz4 = [6 6];
            sz5 = [3 1];
            sz6 = [3 3];
            sz7 = [6 3];
            sz8 = [3 1];
        end

        function [dt1, dt2, dt3, dt4, dt5, dt6, dt7, dt8] = getOutputDataTypeImpl(~)
            dt1 = 'double';
            dt2 = 'logical';
            dt3 = 'logical';
            dt4 = 'double';
            dt5 = 'double';
            dt6 = 'double';
            dt7 = 'double';
            dt8 = 'double';
        end

        function [c1, c2, c3, c4, c5, c6, c7, c8] = isOutputComplexImpl(~)
            c1 = false;
            c2 = false;
            c3 = false;
            c4 = false;
            c5 = false;
            c6 = false;
            c7 = false;
            c8 = false;
        end

        function [f1, f2, f3, f4, f5, f6, f7, f8] = isOutputFixedSizeImpl(~)
            f1 = true;
            f2 = true;
            f3 = true;
            f4 = true;
            f5 = true;
            f6 = true;
            f7 = true;
            f8 = true;
        end

        function flag = supports1DVectorsImpl(~)
            flag = true;
        end

        function icon = getIconImpl(~)
            icon = "Cartesian 6-State Extended Kalman Filter";
        end

        function [name1, name2, name3] = getInputNamesImpl(~)
            name1 = 'truth state';
            name2 = 'measurement';
            name3 = 'observation update (Bool)';
        end

        function [name1, name2, name3, name4, name5, name6, name7, name8] = getOutputNamesImpl(~)
            name1 = 'stateEstimate';
            name2 = 'MeasUpdateBool';
            name3 = 'HasInitialMeasurement';
            name4 = 'StateCovar';
            name5 = 'Innovation';
            name6 = 'InnovationCovar';
            name7 = 'Gain';
            name8 = 'PostFitResidual';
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
                    sz = [3 1];
                    dt = 'double';    
                    cp = false;
                case 'InnovationCovar'
                    sz = [3 3];
                    dt = 'double';
                    cp = false;
                case 'Gain'
                    sz = [6 3];
                    dt = 'double';
                    cp = false;
                case 'PostFitResidual'
                    sz = [3 1];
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
