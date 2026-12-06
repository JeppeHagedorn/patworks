function result = evaluatePLSSelectionWorkflow(spec, X, y, ~)
    %evaluatePLSSelectionWorkflow - Run a plsSelectionWorkflow: one FoldPLSSelector fit
    %   RESULT = evaluatePLSSelectionWorkflow(SPEC, X, Y) is the exact
    %   selection of patworks.modelSelection.plsSelectionWorkflow: SPEC.Selector
    %   (a patworks.featureSelection.FoldPLSSelector) fitted on X and Y.
    %   selectionStability reproduces it for all subsamples with the batched
    %   PLS1 engine (batchedPLSSelection). A fourth input (the CONTEXT of
    %   selectionStability) is ignored.

    if nargin < 3
        y = [];
    end
    fitted = fit(spec.Selector, X, y);
    result = struct( ...
        'SupportMask', fitted.SupportMask, ...
        'SelectedIndices', find(fitted.SupportMask), ...
        'FeatureScores', fitted.FeatureScores, ...
        'Method', spec.Method);
end
