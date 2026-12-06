function Y = scaleByFactor(X, factor)
    %scaleByFactor - Multiply spectra by a factor
    %   Y = patworks.adaptation.scaleByFactor(X,FACTOR) returns X .* FACTOR.
    %   FACTOR is a scalar, a row (one value per variable), a column (one value
    %   per spectrum) or a matrix the size of X. Use it, for example, for a
    %   dilution or path-length factor known for each spectrum, as
    %   MetadataFunctionTransformer(Func="scaleByFactor",MetadataFields="factor").
    %
    %   Example:
    %       Y = patworks.adaptation.scaleByFactor([1 2 3; 4 5 6], [2; 0.5])
    %
    %   See also divideByReference, addOffset, MetadataFunctionTransformer
    arguments
        X {mustBeNumeric, mustBeReal}
        factor
    end
    factor = patworks.adaptation.internal.metadataArray(factor, 'factor');
    Y = double(X) .* factor;
end
