function [X, metadata, fitted] = applyStatelessPrefix(prefix, X, y, metadata)
    %applyStatelessPrefix - Apply row-wise stateless steps once to all rows
    %   [XT, META, FITTED] = applyStatelessPrefix(PREFIX, X, Y, META) fits
    %   and applies the steps in the cell PREFIX (accepted by
    %   fastPLS1Template) in order and returns the transformed rows, the
    %   metadata after the steps and the fitted steps (to transform other
    %   rows, e.g. query spectra). Row-wise stateless steps give every row
    %   the result it would get inside any resample, so the batched engines
    %   may resample the transformed rows instead of refitting the steps.

    if nargin < 4
        metadata = struct();
    end
    fitted = prefix;
    for index = 1:numel(prefix)
        [X, fitted{index}] = prefix{index}.fitTransform(X, y, Metadata=metadata);
        metadata = fitted{index}.transformMetadata(metadata);
    end
    X = double(X);
end
