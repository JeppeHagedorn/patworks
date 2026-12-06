function [X, sizes, raw, gaps, filled, average] = missingTensor(X, sampleMode, center)
    %missingTensor - Starting point of a multiway fit with missing cells
    %   [X,SIZES,RAW,GAPS,FILLED,AVERAGE] = missingTensor(X,MODE,CENTER)
    %   checks an array with NaN cells (MissingX="em" in PARAFAC and
    %   Tucker), unfolds it along the sample mode (RAW, samples by
    %   variables, NaN kept), marks the gaps and fills them with the mean of
    %   their variable over the samples (patworks.internal.missingStart;
    %   variables missing in every sample start at the mean of all observed
    %   cells). AVERAGE is the mean sample of FILLED when CENTER is true and
    %   zeros otherwise.
    %
    %   See also patworks.multiway.PARAFAC, patworks.multiway.Tucker,
    %   patworks.internal.missingStart
    if ~isnumeric(X) || ~isreal(X) || isempty(X) || issparse(X) || any(isinf(X), 'all')
        error('patworks:multiway:TensorShape', ...
            'Use a nonempty real dense numeric tensor with finite or NaN (missing) entries.');
    end
    if ismatrix(X) || sampleMode > ndims(X)
        error('patworks:multiway:TensorShape', 'Fit a tensor with at least three explicit modes.');
    end
    X = double(X);
    sizes = size(X);
    raw = patworks.multiway.internal.TensorOps.unfold(X, sampleMode, numel(sizes));
    [filled, gaps] = patworks.internal.missingStart(raw, true);
    average = zeros(1, size(raw, 2));
    if center
        if size(raw, 1) < 2
            error('patworks:multiway:TensorShape', 'Centered fitting needs two training samples.');
        end
        average = mean(filled, 1);
    end
    if ~any(raw(~gaps))
        error('patworks:multiway:DegenerateTensor', 'The fitting tensor has no remaining variation.');
    end
end
