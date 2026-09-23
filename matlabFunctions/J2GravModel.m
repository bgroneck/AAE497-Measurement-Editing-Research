function [result, info] = J2GravModel(data, options)

    arguments (Input)

        data {mustBeNumeric, mustBeNonempty}

        options.Scale (1,1) {mustBeNumeric, mustBeFinite} = 1
        options.Offset (1,1) {mustBeNumeric, mustBeFinite} = 0

        options.Verbose (1,1) logical = false
    end

    result = applyJ2Model(data, options.Scale, options.Offset);

    info = struct( ...
        'InputSize', size(data), ...
        'InputClass', class(data), ...
        'Scale', options.Scale, ...
        'Offset', options.Offset);

    if options.Verbose
        fprintf('Processed %d element(s) of class %s.\n', ...
            numel(data), class(data));
    end
end

function output = applyJ2Model(position, ~, ~)

    x = position(1);
    y = position(2);
    z = position(3);
    
    J2 = 1.08262668E-3;
    mu = 3.986004418E14;
    earthRadius = 6378.137E3;
    rSquared = x^2 + y^2 + z^2;
    rMagnitude = sqrt(rSquared);
    zRatio = z^2 / rSquared;
    
    centralAcceleration = ...
        -mu / rMagnitude^3 * position;
    
    j2Factor = ...
        1.5 * J2 * mu * earthRadius^2 / rMagnitude^5;
    
    j2Acceleration = j2Factor * [
        x * (5*zRatio - 1)
        y * (5*zRatio - 1)
        z * (5*zRatio - 3)
    ];
    
    acceleration = centralAcceleration + j2Acceleration;

    output = acceleration;

end
