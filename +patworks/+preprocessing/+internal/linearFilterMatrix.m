function D = linearFilterMatrix(step, p)
    %linearFilterMatrix - Matrix of a stateless linear row-wise filter: transform(X) = X*D
    %   D = linearFilterMatrix(STEP, P) returns the sparse P-by-q matrix D
    %   with transform(fit(STEP, X), X) = X*D for every X with P columns,
    %   or [] when STEP is not a filter this function knows to be linear,
    %   row-wise and free of fitted state. STEP is an unfitted transformer,
    %   a Pipeline of such steps (D is then the product of the step
    %   matrices), or [] (identity).
    %
    %   Recognised steps (every padding mode of each is linear in the
    %   spectrum: the padded values are copies, zeros or linear
    %   extrapolations of the row's own values, and the "interp" ends of
    %   SavGol are a least-squares polynomial fit to the row's first and
    %   last window):
    %       patworks.preprocessing.SavGol             (Dimension = 2)
    %       patworks.preprocessing.MeanFilter
    %       patworks.preprocessing.ModifiedSincFilter (Dimension = 2)
    %       patworks.preprocessing.NorrisWilliamsDerivative
    %   A filter along the samples (Dimension = 1), a filter that the step
    %   itself rejects for P columns, and a filter whose matrix is all zeros
    %   (SavGol with Derivative above PolyOrder) give [].
    %
    %   D is obtained by filtering the identity matrix with the step itself
    %   (row i of the result is row i of D), so no padding rule is
    %   re-implemented here; it costs O(P^2 * window) once. A banded filter
    %   gives about P*window nonzeros. Used by the linear-filter Gram
    %   transform D'*G*D of the batched PLS1 engine B
    %   (patworks.regression.internal.FoldGram, applyLinearFilter).

    D = [];
    if isempty(step)
        D = speye(p);
        return
    end
    if ~isscalar(step) || ~isa(step, 'patworks.Transformer')
        return
    end
    if isa(step, 'patworks.Pipeline')
        D = speye(p);
        for index = 1:numel(step.Steps)
            next = patworks.preprocessing.internal.linearFilterMatrix(step.Steps{index}, size(D, 2));
            if isempty(next)
                D = [];
                return
            end
            D = D * next;
        end
        return
    end
    switch class(step)
        case {'patworks.preprocessing.SavGol', 'patworks.preprocessing.ModifiedSincFilter'}
            rowWise = step.Dimension == 2;
        case {'patworks.preprocessing.MeanFilter', 'patworks.preprocessing.NorrisWilliamsDerivative'}
            rowWise = true;
        otherwise
            return
    end
    if ~rowWise
        return
    end
    try
        response = fitTransform(step, eye(p));
    catch
        return   % e.g. a window longer than the spectrum: the fold fit reports it
    end
    if ~isa(response, 'double') || ~isreal(response) || ~ismatrix(response) || ...
            size(response, 1) ~= p || ~all(isfinite(response), 'all') || ~any(response, 'all')
        return
    end
    D = sparse(response);
end
