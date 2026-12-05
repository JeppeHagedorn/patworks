function estimators = allEstimators(typeFilter)
    %allEstimators - List native counterparts of public Python estimators
    %   E = allEstimators returns a sorted N-by-2 cell array of class names
    %   and constructor handles. Discovery does not instantiate the classes.
    %
    %   E = allEstimators(TYPE) filters by classifier, regressor, cluster,
    %   transformer, selector, or outlier. A string vector or cell array of
    %   character vectors matches any requested type. Empty means no filter.
    %   Native companions such as PCA and Pipeline are not source estimators
    %   and are excluded. Type memberships follow the pinned Python mixins.
    %
    %   See also allDisplays, allFunctions
    arguments
        typeFilter = []
    end
    estimators = patworks.utils.internal.discover('estimators',typeFilter);
end
