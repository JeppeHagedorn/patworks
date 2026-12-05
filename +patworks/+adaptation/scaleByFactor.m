function Y = scaleByFactor(X, factor)
    %scaleByFactor - Multiply by scalar or array-valued factor metadata
    %   Y = scaleByFactor(X,FACTOR) multiplies by a scalar, shared row,
    %   per-sample column, or full matrix using array expansion.
    %
    %   See also divideByReference, addOffset
    arguments
        X {mustBeNumeric, mustBeReal}
        factor
    end
    factor = patworks.adaptation.internal.metadataArray(factor, 'factor');
    Y = double(X) .* factor;
end
