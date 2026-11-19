function [tleDataTableOut] = TleTxtToCsv(txtFileAddressIn, oneLine, verbose)

    arguments (Input)
        % No dimensions or numeric class are declared, so scalars and arrays
        % of any numeric type retain the type supplied by the caller.
        txtFileAddressIn {mustBeFile, mustBeNonempty}
        oneLine {mustBeNumericOrLogical}
        verbose {mustBeNumericOrLogical}

        % Declaring logical permits MATLAB to convert compatible values to a
        % logical scalar. Pass true or false for the clearest call site.
        options.Verbose (1,1) logical = verbose
    end

    

end

function output = localFunction(input, scale, offset)
%APPLYAFFINETRANSFORM Local implementation helper.
%   Local helpers reduce the size of the primary function and make named
%   subtasks easier to understand. They have their own workspaces and cannot
%   be called directly from another .m file.

    output = scale .* input + offset;
end
