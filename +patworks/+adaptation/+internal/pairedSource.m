function source = pairedSource(X, metadata, y)
    %pairedSource - Validate paired transfer standards or warn about identity
    %   SOURCE = pairedSource(X, METADATA, Y) returns Metadata.XSource as a
    %   matrix of the size of X. Without XSource it warns and returns [], so
    %   the step acts as identity, unless Y looks like the paired spectra
    %   (a SpectralData, or a matrix of the size of X): then the standards
    %   of the other instrument were passed in the place of the responses,
    %   and an error says how to pass them.
    if nargin < 3
        y = [];
    end
    if ~isfield(metadata, 'XSource') || isempty(metadata.XSource)
        looksPaired = isa(y, 'patworks.SpectralData') || ...
            (isnumeric(y) && ismatrix(y) && size(X, 2) > 1 && isequal(size(y), size(X)));
        if looksPaired
            error('patworks:adaptation:SourceAsResponse', ...
                ['The third input has the size of the spectra: it looks like the transfer standards ' ...
                'of the other instrument, which fit would ignore. Fit on the secondary-instrument ' ...
                'standards and pass the same samples on the primary instrument as metadata: ' ...
                'fit(step, Xsecondary, Metadata=struct(''XSource'', Xprimary)).']);
        end
        warning('patworks:adaptation:MissingSource', ...
            'XSource is absent; the transformer will act as identity.');
        source = [];
        return
    end
    source = patworks.internal.matrix(metadata.XSource);
    if ~isequal(size(source), size(X))
        error('patworks:adaptation:SourceSize', ...
            'X and Metadata.XSource must contain paired matrices of the same size.');
    end
end
