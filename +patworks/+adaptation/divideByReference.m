function Y = divideByReference(X, reference)
    %divideByReference - Divide spectra by a reference spectrum or value
    %   Y = patworks.adaptation.divideByReference(X,REFERENCE) returns
    %   X ./ REFERENCE. REFERENCE is a scalar, a row (one reference spectrum), a
    %   column (one value per spectrum) or a matrix the size of X, with no
    %   zeros (patworks:adaptation:ZeroReference). Use it, for example, to turn
    %   single-beam intensities into transmittance with a measured reference, as
    %   MetadataFunctionTransformer(Func="divideByReference",MetadataFields="reference").
    %
    %   Example:
    %       X = [2 4 6; 3 6 9];
    %       T = patworks.adaptation.divideByReference(X, [2 4 6])
    %
    %   See also subtractReference, scaleByFactor, MetadataFunctionTransformer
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
