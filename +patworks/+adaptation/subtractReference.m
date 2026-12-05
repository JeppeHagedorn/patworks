function Y = subtractReference(X, reference)
    %subtractReference - Subtract scalar or array-valued reference metadata
    %   Y = subtractReference(X,REFERENCE) subtracts a scalar, shared row,
    %   per-sample column, or full reference matrix using array expansion.
    %
    %   See also divideByReference, addOffset
    arguments
        X {mustBeNumeric, mustBeReal}
        reference
    end
    reference = patworks.adaptation.internal.metadataArray(reference, 'reference');
    Y = double(X) - reference;
end
