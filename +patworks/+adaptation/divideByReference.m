function Y = divideByReference(X, reference)
    %divideByReference - Divide by nonzero scalar or reference metadata
    %   Y = divideByReference(X,REFERENCE) divides by a scalar, shared row,
    %   per-sample column, or full matrix. Reference values must be nonzero.
    %
    %   See also subtractReference, scaleByFactor
    arguments
        X {mustBeNumeric, mustBeReal}
        reference
    end
    reference = patworks.adaptation.internal.metadataArray(reference, 'reference');
    if any(reference == 0, 'all')
        error('patworks:adaptation:ZeroReference', ...
            'Reference values must be nonzero.');
    end
    Y = double(X) ./ reference;
end
