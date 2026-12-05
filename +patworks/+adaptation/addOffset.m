function Y = addOffset(X, offset)
    %addOffset - Add scalar or array-valued offset metadata
    %   Y = addOffset(X,OFFSET) adds a scalar, shared row, per-sample column,
    %   or full matrix using array expansion.
    %
    %   See also subtractReference, scaleByFactor
    arguments
        X {mustBeNumeric, mustBeReal}
        offset
    end
    offset = patworks.adaptation.internal.metadataArray(offset, 'offset');
    Y = double(X) + offset;
end
