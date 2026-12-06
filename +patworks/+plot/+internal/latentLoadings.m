function P = latentLoadings(estimator, kind)
    %latentLoadings - p-by-A loadings (or weights) of a fitted latent model
    %   P = latentLoadings(ESTIMATOR,KIND) returns the X loadings
    %   (KIND="loadings": PLS XLoadings, PCA Components') or the PLS X
    %   weights (KIND="weights") as a p-by-A double matrix, p =
    %   NumFeaturesIn. Raises patworks:plot:NotFitted, NoWeights or
    %   NoLoadings.
    arguments
        estimator
        kind (1,1) string = "loadings"
    end
    if ~isprop(estimator, 'IsFitted') || ~estimator.IsFitted
        error('patworks:plot:NotFitted', 'Fit the model first and keep the returned value.');
    end
    p = estimator.NumFeaturesIn;
    if kind == "weights"
        if ~isprop(estimator, 'XWeights') || isempty(estimator.XWeights)
            error('patworks:plot:NoWeights', ...
                'Weights exist for PLS-type models only; use Kind="loadings".');
        end
        P = double(estimator.XWeights);
    elseif isprop(estimator, 'XLoadings')
        P = double(estimator.XLoadings);
    elseif isprop(estimator, 'Components')
        P = double(estimator.Components).';
    else
        error('patworks:plot:NoLoadings', ...
            'The model (or the last pipeline step) must be a fitted PCA or PLS-type model.');
    end
    if size(P, 1) ~= p && size(P, 2) == p
        P = P.';
    end
    if size(P, 1) ~= p
        error('patworks:plot:NoLoadings', 'The loadings do not match the %d model variables.', p);
    end
end
