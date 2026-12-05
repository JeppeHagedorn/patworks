function mustBeDataInput(X)
    %mustBeDataInput - Validate a numeric matrix or a scalar SpectralData
    %   Used in arguments blocks of fit, transform, predict and score.
    %
    %   See also patworks.SpectralData, patworks.internal.unwrapData
    if isa(X, 'patworks.SpectralData')
        if ~isscalar(X)
            error('patworks:data:Scalar','Supply one SpectralData object.');
        end
        return
    end
    mustBeNumeric(X);
    mustBeReal(X);
    mustBeNonempty(X);
end
