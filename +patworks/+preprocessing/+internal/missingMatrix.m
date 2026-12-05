function X = missingMatrix(X)
    %missingMatrix - Validate a dense real matrix with NaN missing entries
    if ~isnumeric(X) || ~isreal(X) || isempty(X) || ~ismatrix(X) || ...
            issparse(X) || any(isinf(X), 'all')
        error('patworks:preprocessing:InvalidMissingData', ...
            'Supply a nonempty dense real numeric matrix with finite or NaN entries.');
    end
    X = double(X);
end
