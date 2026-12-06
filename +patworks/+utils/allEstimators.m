function estimators = allEstimators(typeFilter)
    %allEstimators - List the estimator classes ported from chemotools, by type
    %   E = patworks.utils.allEstimators() returns an N-by-2 cell array, sorted
    %   by name: the class name and a handle to its constructor, for every
    %   PATworks estimator that corresponds to a public estimator of the
    %   chemotools Python package. No class is instantiated. Use it to check
    %   which chemotools estimators have a PATworks counterpart, or to loop over
    %   them in tests; the Contents listing (help patworks) covers the whole
    %   toolbox.
    %
    %   Inputs:
    %       TYPE - optional filter: "classifier", "regressor", "cluster",
    %              "transformer", "selector" or "outlier", or several of them
    %              (any match); [] (default) lists all
    %
    %   Notes:
    %       PATworks-only classes (PCA, Pipeline, SpectralData, ...) are not
    %       listed. Types follow the chemotools classes.
    %
    %   Example:
    %       selectors = patworks.utils.allEstimators("selector");
    %       selectors(:, 1)
    %       make = selectors{1, 2};   % constructor handle
    %
    %   See also allFunctions, allDisplays
    arguments
        typeFilter = []
    end
    estimators = patworks.utils.internal.discover('estimators',typeFilter);
end
