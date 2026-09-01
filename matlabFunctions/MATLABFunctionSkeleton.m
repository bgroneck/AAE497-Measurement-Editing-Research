function [result, info] = MATLABFunctionSkeleton(data, options)
%MATLABFUNCTIONSKELETON Documented template for a MATLAB function file.
%   RESULT = MATLABFUNCTIONSKELETON(DATA) applies the example calculation
%   RESULT = DATA using the default scale and offset.
%
%   RESULT = MATLABFUNCTIONSKELETON(DATA, Scale=S, Offset=B) returns
%   S .* DATA + B. Name-value arguments are optional and can be supplied in
%   any order.
%
%   [RESULT, INFO] = MATLABFUNCTIONSKELETON(...) also returns a structure
%   describing the calculation.
%
%   INPUTS
%     DATA       Required, nonempty numeric scalar, vector, matrix, or array.
%
%   NAME-VALUE ARGUMENTS
%     Scale      Finite numeric scalar multiplying DATA. Default: 1
%     Offset     Finite numeric scalar added to DATA. Default: 0
%     Verbose    Logical scalar controlling command-window output. Default:
%                false
%
%   OUTPUTS
%     RESULT     Transformed numeric data.
%     INFO       Scalar structure containing input and option metadata.
%
%   EXAMPLES
%     y = MATLABFunctionSkeleton([1 2 3]);
%     [y, details] = MATLABFunctionSkeleton([1 2 3], ...
%         Scale=2, Offset=1, Verbose=true);
%
%   HOW TO CALL THIS FUNCTION FROM ANOTHER .M FILE
%     Create a script or function in the same folder, for example runDemo.m:
%
%       inputData = [1 2 3];
%       [outputData, details] = MATLABFunctionSkeleton(inputData, ...
%           Scale=2, Offset=1);
%       disp(outputData)
%
%     MATLAB must be able to find MATLABFunctionSkeleton.m. This works when
%     the caller is in the same folder, this folder is the Current Folder,
%     or this folder has been added to the MATLAB search path with addpath.
%     Use which MATLABFunctionSkeleton to see which file MATLAB will call.
%
%     Older name-value syntax is also supported:
%       y = MATLABFunctionSkeleton(inputData, 'Scale', 2, 'Offset', 1);
%
%   FILE AND FUNCTION FORMATTING
%     * The primary function name should exactly match the filename. This
%       file is therefore named MATLABFunctionSkeleton.m.
%     * The function declaration lists outputs before = and inputs inside
%       parentheses. Omit [brackets] for one output and omit = for no output.
%     * Put required positional inputs first, optional positional inputs next,
%       and name-value arguments last.
%     * Put this help block directly below the function declaration. Users can
%       display it with help MATLABFunctionSkeleton.
%     * Indent each nested control-flow level consistently and use end to make
%       function and control-flow boundaries obvious.
%     * Additional functions below the primary function are local functions.
%       They can be called only by functions in this file.
%
%   ARGUMENT OPTIONS AND WHEN TO USE THEM
%     requiredInput      Put ordinary required inputs directly in the function
%                        signature. Prefer descriptive names over x, y, or a.
%     optionalInput      Give an argument a default value in the arguments
%                        block when its position is natural and unambiguous.
%     options.Name       Use name-value arguments for optional settings,
%                        especially when there are several Boolean/numeric
%                        choices or callers often skip some settings.
%     varargin           Cell array of a variable number of inputs. Use for
%                        legacy/flexible APIs that cannot be expressed cleanly
%                        with an arguments block; it requires manual parsing.
%     varargout          Cell array of a variable number of outputs. Use only
%                        when the number of outputs genuinely varies.
%     nargin/nargout     Report how many positional inputs/outputs the caller
%                        requested. Useful in legacy functions, but explicit
%                        defaults and fixed outputs are usually easier to read.
%     ~                  Placeholder for an intentionally unused input/output.
%
%   COMMON MATLAB DATA TYPES
%     double      Default numeric type; use for most analysis and prototypes.
%     single      Reduced memory and precision; common in embedded/GPU work.
%     int*/uint*  Exact-width integer counts or hardware data. Be aware of
%                 overflow, saturation, and mixed-type arithmetic.
%     logical     true/false flags and masks.
%     string      User-facing text and labels; char is common in older APIs.
%     struct      Small collections of named, possibly different data types.
%     table       Column-oriented data with named variables and mixed types.
%     cell        Heterogeneous or irregular collections; avoid when a numeric
%                 array, string array, structure, or table is clearer.
%
%     A declaration such as input (1,:) double requires/converts to a double
%     vector. A validator such as {mustBeNumeric,mustBeVector} checks an input
%     without converting its class. Use class declarations when conversion is
%     intended; use validators when preserving the caller's type matters.
%
%   COMMON BEST PRACTICES
%     * Validate public-facing inputs early with an arguments block.
%     * Keep each function focused on one clear responsibility.
%     * Pass required data explicitly instead of relying on global variables
%       or variables in the base workspace.
%     * Return values instead of changing the caller's workspace.
%     * Avoid clear, clear all, clc, close all, cd, and addpath inside reusable
%       functions; those create surprising side effects for callers.
%     * Use .*, ./, and .^ for element-wise array operations. Use *, /, and ^
%       only when linear-algebra matrix operations are intended.
%     * Preallocate arrays before large loops. Prefer clear vectorized code,
%       but do not sacrifice readability merely to eliminate every loop.
%     * Use error for an invalid condition that prevents a result and warning
%       for a recoverable condition the caller should know about.
%     * Add units to names or documentation, for example timeSeconds or km.
%     * Write tests for nominal inputs, boundary values, bad inputs, array
%       shapes, and the numeric types the function promises to support.
%
%   See also ARGUMENTS, VALIDATEATTRIBUTES, NARGIN, NARGOUT, WHICH.

    % ARGUMENTS blocks must appear before the first executable statement.
    % Syntax: name (dimensions) class {validators} = defaultValue
    % Dimensions and class are optional. A default makes an argument optional.
    arguments (Input)
        % No dimensions or numeric class are declared, so scalars and arrays
        % of any numeric type retain the type supplied by the caller.
        data {mustBeNumeric, mustBeNonempty}

        % options.Field declares optional name-value arguments. Validators
        % reject invalid values without converting numeric classes.
        options.Scale (1,1) {mustBeNumeric, mustBeFinite} = 1
        options.Offset (1,1) {mustBeNumeric, mustBeFinite} = 0

        % Declaring logical permits MATLAB to convert compatible values to a
        % logical scalar. Pass true or false for the clearest call site.
        options.Verbose (1,1) logical = false
    end

    % Keep the main function body short and readable. This local helper is
    % used only to demonstrate how a larger calculation can be separated.
    result = applyAffineTransform(data, options.Scale, options.Offset);

    % A structure is convenient for returning related metadata without
    % adding many positional outputs. Use fixed outputs for essential results.
    info = struct( ...
        'InputSize', size(data), ...
        'InputClass', class(data), ...
        'Scale', options.Scale, ...
        'Offset', options.Offset);

    % Keep printing, plotting, file writing, and other side effects optional
    % unless they are the function's explicit purpose.
    if options.Verbose
        fprintf('Processed %d element(s) of class %s.\n', ...
            numel(data), class(data));
    end
end

function output = applyAffineTransform(input, scale, offset)
%APPLYAFFINETRANSFORM Local implementation helper.
%   Local helpers reduce the size of the primary function and make named
%   subtasks easier to understand. They have their own workspaces and cannot
%   be called directly from another .m file.

    output = scale .* input + offset;
end
