function Y = addOffset(X, offset)
    %addOffset - Add an offset to spectra
    %   Y = patworks.adaptation.addOffset(X,OFFSET) returns X + OFFSET. OFFSET is
    %   a scalar, a row (one value per variable), a column (one value per
    %   spectrum) or a matrix the size of X. Use it as
    %   MetadataFunctionTransformer(Func="addOffset",MetadataFields="offset") to add a
    %   per-call offset inside a pipeline.
    %
    %   Example:
    %       Y = patworks.adaptation.addOffset([1 2 3; 4 5 6], [10; 20])
    %
    %   See also subtractReference, scaleByFactor, MetadataFunctionTransformer
    arguments
        X {mustBeNumeric, mustBeReal}
        offset
    end
    offset = patworks.adaptation.internal.metadataArray(offset, 'offset');
    Y = double(X) + offset;
end
