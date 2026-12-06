function workflow = plsCVWorkflow(options)
    %plsCVWorkflow - Cross-validated PLS workflow that permutationTest can run fast
    %   WORKFLOW = patworks.modelSelection.plsCVWorkflow(NumComponents=A, Splits=S)
    %   returns a function @(X, Y) that cross-validates PLS(NumComponents=A,
    %   Scale=SCALE) on the fixed folds S and returns the crossValidate result
    %   (Score is the pooled RMSECV by default). Pass it to permutationTest:
    %   it recognises this workflow and computes the statistic of all
    %   shuffled responses together instead of cross-validating each one
    %   again (the folds are prepared once, because shuffling the response
    %   leaves X unchanged). That is several times faster and gives the
    %   same statistics as the refits to round-off. Use it to test a plain
    %   PLS model with a fixed number of LVs; for a pipeline with
    %   preprocessing or a search, write the workflow yourself
    %   (crossValidate or nestedValidate inside an anonymous function).
    %
    %   Options:
    %       NumComponents - number of LVs (2)
    %       Splits        - the CV design, e.g. makeSplits output; give
    %                       Splits or FoldIDs, not both
    %       FoldIDs       - one fold label per row instead of Splits
    %       Scale         - autoscale inside every training fold (false), as
    %                       PLS(Scale=true)
    %       Scoring       - "rmse" (default), "mse" or "r2"
    %       Aggregation   - "pooled" (default: one score over all held-out
    %                       rows, the classical RMSECV) or "mean-fold"
    %
    %   Result:
    %       WORKFLOW(X, Y) is crossValidate(PLS(NumComponents=A, Scale=SCALE),
    %       X, Y, Splits=S, Scoring=..., Aggregation=..., NJobs=1): a struct
    %       with Score, Scoring, FoldScores, OutOfFoldPredictions, ...
    %
    %   Notes:
    %       permutationTest takes the fast path only for this workflow called
    %       directly (not wrapped in another function), one numeric response,
    %       double data, and while the fast PLS computations are switched
    %       on (the default; patworks.internal.fastPLS1("off") switches them
    %       off); otherwise it calls WORKFLOW as any other workflow.
    %       ExchangeabilityBlocks, Groups and Permutations work as usual:
    %       only the shuffled responses change. Guide: docs/UNCERTAINTY.md
    %       ("A fast permutation test for a plain PLS"); mechanics and
    %       measured timings: docs/PERFORMANCE.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=3, FoldIDs=folds);
    %       cv = workflow(cal.X, cal.Y);                  % an ordinary RMSECV
    %       result = patworks.modelSelection.permutationTest(workflow, cal, ...
    %           NumPermutations=99, NJobs=1);
    %       fprintf("RMSECV %.3f, permutation p = %.3f\n", cv.Score, result.PValue);
    %
    %   See also permutationTest, crossValidate, makeSplits,
    %       patworks.regression.PLS

    arguments
        options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
        options.Splits = []
        options.FoldIDs = []
        options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = false
        options.Scoring {mustBeTextScalar, mustBeMember(options.Scoring, ["rmse", "mse", "r2"])} = "rmse"
        options.Aggregation {mustBeTextScalar, mustBeMember(options.Aggregation, ["pooled", "mean-fold"])} = "pooled"
    end
    if isempty(options.Splits) == isempty(options.FoldIDs)
        error('patworks:modelSelection:WorkflowSplits', ...
            'Give the cross-validation design as Splits or as FoldIDs (one of them).');
    end
    if ~isempty(options.Splits) && (~isstruct(options.Splits) || ...
            ~all(isfield(options.Splits, {'TrainIndices', 'TestIndices'})))
        error('patworks:modelSelection:WorkflowSplits', ...
            'Splits must be a struct array with TrainIndices and TestIndices (makeSplits).');
    end
    if ~isempty(options.FoldIDs) && ~isvector(options.FoldIDs)
        error('patworks:modelSelection:WorkflowSplits', 'FoldIDs must be a vector with one label per row.');
    end
    spec = struct( ...
        'Kind', "patworks.modelSelection.plsCVWorkflow", ...
        'NumComponents', double(options.NumComponents), ...
        'Splits', {options.Splits}, ...
        'FoldIDs', {options.FoldIDs}, ...   % a cell keeps cellstr labels in one scalar struct
        'Scale', options.Scale, ...
        'Scoring', string(options.Scoring), ...
        'Aggregation', string(options.Aggregation));
    workflow = @(X, y) patworks.modelSelection.internal.evaluatePLSCVWorkflow(spec, X, y);
end
