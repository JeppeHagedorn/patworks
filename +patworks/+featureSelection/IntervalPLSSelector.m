classdef IntervalPLSSelector < patworks.featureSelection.internal.Selector
    %IntervalPLSSelector - Keep the spectral windows that interval PLS picks on the fitting data
    %   OBJ = patworks.featureSelection.IntervalPLSSelector(Strategy=S, Width=W)
    %   runs interval PLS on the data it is fitted on, with its own inner
    %   cross-validation folds, and keeps the variables of the chosen windows:
    %   one window (Strategy="single", iPLS), or windows added one at a time
    %   ("forward") or removed one at a time ("backward"). Put it in a
    %   Pipeline or a screenPLS stage: in crossValidate and the searches it is
    %   refitted on every training fold, so the windows are never chosen with
    %   the held-out samples. Use intervalPLSSearch or multiIntervalPLSSearch
    %   to choose windows once on all calibration data.
    %
    %   Options:
    %       Strategy     - "forward" (default), "backward" or "single"
    %       Width        - window width in variables (default 50)
    %       Step         - start-to-start distance (default [] = Width: windows
    %                      do not overlap)
    %       MinIntervals - fewest windows kept by "forward"/"backward" (default 1)
    %       MaxIntervals - most windows kept by "forward"/"backward" (default []:
    %                      min(3, number of windows)); capped at the number of
    %                      windows
    %       Components   - LV counts tried in the inner search (default 1:5)
    %       NumFolds     - inner venetian folds (default 5; at most the number
    %                      of rows)
    %       ModelOptions - struct of PLS options of the inner search (default
    %                      struct(): Scale=false)
    %
    %   Properties:
    %       SelectedIntervals - windows chosen on the last fit's data
    %       BestNumComponents - LV count of the inner search's best model
    %       SupportMask       - kept variables; getSupport(FITTED) returns it
    %
    %   Notes:
    %       Every fit runs a complete inner search, so in a screen it costs one
    %       search per training fold and preprocessing prefix: keep the other
    %       stages small, or put the selector early. The inner folds are
    %       venetian blinds in row order; the selection does not see Groups.
    %       Guide: docs/MODEL_SELECTION.md.
    %
    %   References:
    %       Norgaard, L., Saudland, A., Wagner, J., Nielsen, J.P., Munck, L. and
    %         Engelsen, S.B. (2000). Interval partial least-squares regression
    %         (iPLS): a comparative chemometric study with an example from
    %         near-infrared spectroscopy. Appl. Spectrosc. 54, 413-419.
    %       Leardi, R. and Norgaard, L. (2004). Sequential application of
    %         backward interval partial least squares and genetic algorithms for
    %         the selection of relevant spectral regions. J. Chemometrics 18,
    %         486-497 (backward iPLS).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       selector = patworks.featureSelection.IntervalPLSSelector(Strategy="forward", ...
    %           Width=100, MaxIntervals=2, Components=1:4);
    %       template = patworks.Pipeline({selector, patworks.regression.PLS(NumComponents=3)});
    %       splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
    %       cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, NJobs=1);
    %       fprintf("RMSECV with fold-local forward iPLS: %.3f\n", cv.Score);
    %       model = fit(template, cal);
    %       patworks.plot.regions(model, cal);
    %
    %   See also patworks.modelSelection.intervalPLSSearch,
    %   patworks.modelSelection.multiIntervalPLSSearch, FoldPLSSelector,
    %   patworks.modelSelection.screenPLS

    properties (SetAccess = private)
        Strategy = "forward"
        Width = 50
        Step = []
        MinIntervals = 1
        MaxIntervals = []
        Components = 1:5
        NumFolds = 5
        ModelOptions = struct()
        SelectedIntervals = zeros(1, 0)
        BestNumComponents = NaN
    end

    methods
        function obj = IntervalPLSSelector(options)
            arguments
                options.Strategy {mustBeTextScalar, ...
                    mustBeMember(options.Strategy, ["forward", "backward", "single"])} = "forward"
                options.Width (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 50
                options.Step double {mustBeScalarOrEmpty, mustBeInteger, mustBePositive, mustBeFinite} = []
                options.MinIntervals (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 1
                options.MaxIntervals double {mustBeScalarOrEmpty, mustBeInteger, mustBePositive, mustBeFinite} = []
                options.Components {mustBeNumeric, mustBeVector, mustBeInteger, mustBePositive, mustBeFinite} = 1:5
                options.NumFolds (1,1) double {mustBeInteger, mustBeFinite, ...
                    mustBeGreaterThanOrEqual(options.NumFolds, 2)} = 5
                options.ModelOptions (1,1) struct = struct()
            end
            if ~isempty(options.MaxIntervals) && options.MaxIntervals < options.MinIntervals
                error('patworks:featureSelection:IntervalCount', ...
                    'MaxIntervals must be at least MinIntervals.');
            end
            if any(strcmpi(fieldnames(options.ModelOptions), 'NumComponents'))
                error('patworks:featureSelection:InvalidModelOptions', ...
                    'Give the LV counts in Components, not ModelOptions.');
            end
            obj.Strategy = string(options.Strategy);
            obj.Width = double(options.Width);
            obj.Step = double(options.Step);
            obj.MinIntervals = double(options.MinIntervals);
            obj.MaxIntervals = double(options.MaxIntervals);
            obj.Components = reshape(double(unique(options.Components)), 1, []);
            obj.NumFolds = double(options.NumFolds);
            obj.ModelOptions = options.ModelOptions;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, ~)
            if isempty(y)
                error('patworks:featureSelection:MissingResponse', ...
                    'Supply training responses to fit.');
            end
            [n, p] = size(X);
            numFolds = min(obj.NumFolds, n);
            if numFolds < 2
                error('patworks:featureSelection:TooFewSamples', ...
                    'Interval selection needs at least two rows for its inner folds.');
            end
            step = obj.Step;
            if isempty(step)
                step = obj.Width;
            end
            splits = patworks.modelSelection.makeSplits(n, Method="venetian", NumFolds=numFolds);
            common = {'Width', min(obj.Width, p), 'Step', step, 'Components', obj.Components, ...
                'Splits', splits, 'ModelOptions', obj.ModelOptions, 'Refit', false, 'NJobs', 1};
            if obj.Strategy == "single"
                search = patworks.modelSelection.intervalPLSSearch(X, y, common{:});
                obj.SelectedIntervals = double(search.BestIntervalIndex);
            else
                windows = patworks.modelSelection.internal.intervalWindows( ...
                    p, min(obj.Width, p), step, [], struct(), [], []);
                nWindows = nnz(~cellfun(@isempty, windows));
                maximum = obj.MaxIntervals;
                if isempty(maximum)
                    maximum = min(3, nWindows);
                end
                maximum = min(maximum, nWindows);
                minimum = min(obj.MinIntervals, maximum);
                search = patworks.modelSelection.multiIntervalPLSSearch(X, y, common{:}, ...
                    Strategy=obj.Strategy, MinIntervals=minimum, MaxIntervals=maximum);
                obj.SelectedIntervals = reshape(double(search.SelectedIntervalIndices), 1, []);
            end
            obj.BestNumComponents = double(search.BestNumComponents);
            obj = obj.setMask(search.SupportMask);
        end
    end
end
