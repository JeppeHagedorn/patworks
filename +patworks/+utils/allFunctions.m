function functions = allFunctions()
    %allFunctions - List supported public native function counterparts
    %   F = allFunctions returns a sorted N-by-2 cell array of function names
    %   and unexecuted handles for public plotting and adaptation functions.
    %
    %   Python discovery also returns incidental implementation helpers.
    %   Native discovery excludes those helpers, discovery functions, and
    %   datasets. Dataset exclusion follows the source discovery behavior.
    %
    %   See also allEstimators, allDisplays
    functions = patworks.utils.internal.discover('functions');
end
