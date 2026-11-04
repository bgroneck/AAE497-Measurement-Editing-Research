function [result, info] = Cart2Bearing(data, options)

    arguments (Input)

        data {mustBeNumeric, mustBeNonempty}

        options.Scale (1,1) {mustBeNumeric, mustBeFinite} = 1
        options.Offset (1,1) {mustBeNumeric, mustBeFinite} = 0

        options.Verbose (1,1) logical = false
    end

    result = applyCart2BearingCoversion(data, options.Scale, options.Offset);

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

function output = applyCart2BearingCoversion(position, ~, ~)

    x = position(1);
    y = position(2);
    z = position(3);
    
    rho = (x^2 + y^2 + z^2)^0.5;
    theta = atan2(y,x);
    epsilon = atan2(z, (x^2 + y^2)^0.5);

    measVec = [rho; theta; epsilon];

    output = measVec;

end
