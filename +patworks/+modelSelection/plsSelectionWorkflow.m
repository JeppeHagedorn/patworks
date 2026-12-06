function selector = plsSelectionWorkflow(options)
    %plsSelectionWorkflow - PLS variable selector that selectionStability runs fast
    %   SELECTOR = patworks.modelSelection.plsSelectionWorkflow(Method=M, NumComponents=A, TopK=K)
    %   returns a function @(X, Y) that fits PLS(NumComponents=A, Scale=SCALE)
    %   on X and Y, scores every variable with that model (VIP, selectivity
    %   ratio or scaled regression coefficient) and keeps the variables
    %   above Threshold or the TopK best: the selection of
    %   patworks.featureSelection.FoldPLSSelector. Pass it to
    %   selectionStability: it recognises this selector and fits the PLS
    %   models of all subsamples in one computation instead of one fit per
    %   subsample, which is faster and gives the same selections as
    %   fitting them one by one. For any other selection (an interval
    %   search, CARS, a pipeline with preprocessing) write the selector
    %   yourself as @(X, Y, CONTEXT).
    %
    %   Options:
    %       Method        - "vip" (default), "sr" (selectivity ratio of the
    %                       centred data, Rajalahti et al. 2009) or
    %                       "coefficient" (|coefficient| times predictor SD
    %                       over response SD)
    %       NumComponents - number of LVs of the supporting PLS (2)
    %       Scale         - autoscale inside the PLS (false), as PLS(Scale=true)
    %       Threshold     - keep scores strictly above it (default 1 for
    %                       "vip" when TopK is empty; "sr" and "coefficient"
    %                       have no standard cut-off and need Threshold or
    %                       TopK); give Threshold or TopK, not both
    %       TopK          - keep the K best variables (default [])
    %
    %   Result:
    %       SELECTOR(X, Y) returns a struct with SupportMask (1-by-p logical),
    %       SelectedIndices, FeatureScores (1-by-p) and Method. X is a matrix
    %       or a SpectralData (Y optional). A third input (the CONTEXT of
    %       selectionStability) is accepted and ignored.
    %
    %   Notes:
    %       selectionStability takes the fast route only for this selector
    %       called directly (not wrapped in another function), one numeric
    %       response and double data, and while the fast PLS computations
    %       are switched on (the default; patworks.internal.fastPLS1("off")
    %       switches them off). Otherwise it calls SELECTOR once per
    %       subsample as any other selector. A subsample that is rank
    %       deficient or numerically delicate is fitted on its own, as
    %       without the fast route. Subsamples, Groups, Resamples and Seed
    %       work as usual. Guide: docs/MODEL_SELECTION.md; mechanics and
    %       measured timings: docs/PERFORMANCE.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       selector = patworks.modelSelection.plsSelectionWorkflow(NumComponents=3, TopK=40);
    %       chosen = selector(cal.X, cal.Y);              % an ordinary selection
    %       result = patworks.modelSelection.selectionStability(selector, cal.X, cal.Y, ...
    %           NumResamples=30, NJobs=1);
    %       fprintf("%d variables kept on all rows; %d kept in at least 80 %% of the subsamples\n", ...
    %           nnz(chosen.SupportMask), numel(result.StableIndices));
    %
    %   See also selectionStability, plsCVWorkflow,
    %       patworks.featureSelection.FoldPLSSelector, patworks.regression.PLS

    arguments
        options.Method {mustBeTextScalar, mustBeMember(options.Method, ["vip", "sr", "coefficient"])} = "vip"
        options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
        options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = false
        options.Threshold {mustBeNumeric, mustBeReal, mustBeNonnegative} = []
        options.TopK {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
    end
    count = double(options.NumComponents);
    scale = options.Scale;
    selectorOptions = {'Method', string(options.Method), ...
        'ModelFactory', @() patworks.regression.PLS(NumComponents=count, Scale=scale)};
    if ~isempty(options.Threshold)
        selectorOptions = [selectorOptions, {'Threshold', options.Threshold}];
    end
    if ~isempty(options.TopK)
        selectorOptions = [selectorOptions, {'TopK', double(options.TopK)}];
    end
    % FoldPLSSelector checks the combination (one Threshold or one TopK; a
    % cut-off for "sr" and "coefficient") and is the exact selection.
    template = patworks.featureSelection.FoldPLSSelector(selectorOptions{:});
    spec = struct( ...
        'Kind', "patworks.modelSelection.plsSelectionWorkflow", ...
        'Method', template.Method, ...
        'NumComponents', count, ...
        'Scale', scale, ...
        'Threshold', template.Threshold, ...
        'TopK', template.TopK, ...
        'Selector', template);
    selector = @(X, varargin) patworks.modelSelection.internal.evaluatePLSSelectionWorkflow( ...
        spec, X, varargin{:});
end
