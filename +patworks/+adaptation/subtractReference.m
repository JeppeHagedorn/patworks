function Y = subtractReference(X, reference)
    %subtractReference - Subtract a reference spectrum or value from spectra
    %   Y = patworks.adaptation.subtractReference(X,REFERENCE) returns X - REFERENCE.
    %   REFERENCE is a scalar, a row (one reference spectrum), a column (one
    %   value per spectrum) or a matrix the size of X. Use it, for example, to
    %   remove a blank or background spectrum measured with each batch, as
    %   MetadataFunctionTransformer(Func="subtractReference",MetadataFields="reference").
    %
    %   Example:
    %       X = [1 2 3; 4 5 6];
    %       Y = patworks.adaptation.subtractReference(X, [1 1 1])
    %
    %   See also divideByReference, addOffset, MetadataFunctionTransformer
    arguments
        X {mustBeNumeric, mustBeReal}
        reference
    end
    reference = patworks.adaptation.internal.metadataArray(reference, 'reference');
    Y = double(X) - reference;
end
