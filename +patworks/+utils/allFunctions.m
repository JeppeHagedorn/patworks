function functions = allFunctions()
    %allFunctions - List the functions ported from chemotools
    %   F = patworks.utils.allFunctions() returns an N-by-2 cell array, sorted by
    %   name: the function name and a handle to it (not called), for the public
    %   plotting and adaptation functions that correspond to chemotools
    %   functions (addOffset, subtractReference, annotatePoints, ...). Use it to
    %   check what has a PATworks counterpart; the Contents listing (help
    %   patworks) covers the whole toolbox.
    %
    %   Notes:
    %       Internal helpers, the discovery functions themselves and dataset
    %       loaders are not listed.
    %
    %   Example:
    %       f = patworks.utils.allFunctions();
    %       f(:, 1)
    %
    %   See also allEstimators, allDisplays
    functions = patworks.utils.internal.discover('functions');
end
