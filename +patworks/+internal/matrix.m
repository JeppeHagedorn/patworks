function X = matrix(X)
    %MATRIX - Validate and convert a spectral matrix to double precision
    arguments
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
    end
    if ~ismatrix(X) || issparse(X)
        error('patworks:arguments:InvalidMatrix', ...
            'Spectra must be a full, two-dimensional numeric matrix.');
    end
    X = double(X);
end
