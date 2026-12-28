function result = confirmRuns(models, setting, y, options)
    %confirmRuns - Compare new runs at one setting with what the model predicts
    %   RESULT = patworks.doe.confirmRuns(MODELS, SETTING, Y) compares the
    %   average of new runs at SETTING with the range in which the fitted model
    %   expects that average. Use it after findBestSetting, before you rely on
    %   the setting. The runs must be new: not among those of the fit.
    %
    %   Inputs:
    %       MODELS  - ResponseSurfaceModel or GaussianProcessModel with one or
    %                 more responses, or a cell array of such models with the
    %                 same factors
    %       SETTING - table with one row of physical settings, such as the
    %                 Setting of findBestSetting. Give the setting that was
    %                 really run
    %       Y       - the new results, one row per run and one column per
    %                 response in the order of MODELS; NaN where a run has no
    %                 value
    %
    %   Options:
    %       Confidence    - level of the ranges (default 0.95)
    %       ResponseNames - one name per response (default "Y1", "Y2", ...)
    %
    %   Result: table with one row per response
    %       Response     - its name
    %       NumRuns      - number of values in Y that are not NaN
    %       Mean         - their average
    %       Predicted    - prediction of the model at SETTING
    %       Lower, Upper - the range for the average of NumRuns new runs. It
    %                      allows for the scatter of the new runs and for the
    %                      uncertainty of the fitted model
    %       Inside       - is Mean from Lower to Upper?
    %   Without values for a response, or when the model has no runs left to
    %   estimate its scatter, the range is NaN and Inside is false: the
    %   response is not confirmed. So it is for a GaussianProcessModel when all
    %   its results were the same.
    %
    %   Notes:
    %       What it does not promise. Inside=true means that the new runs do not
    %       contradict the model at this setting. It says nothing about other
    %       settings, and it is weak evidence when the range is wide: compare
    %       the range with your limits too. Inside=false means that the model is
    %       off at this setting, or that something changed since the experiment.
    %       A model that is right still fails for one response in twenty at
    %       Confidence=0.95.
    %       Each range is for one response by itself. With several responses the
    %       chance that at least one falls outside is larger.
    %       The range of an average is narrower than that of a single run, so
    %       more runs make a sharper check. The new runs count as independent
    %       repeats of the whole run: samples taken from one run do not count as
    %       several.
    %       With whole plots or random blocks, and with the blocks of a
    %       GaussianProcessModel, all new runs are taken to share one new whole
    %       plot and one new block. With fixed blocks the range is
    %       for an average block and does not allow for a shift between the days
    %       or batches of the experiment and those of the new runs.
    %
    %   Errors: patworks:doe:NewRuns when SETTING is no table with one row,
    %   patworks:doe:ResponseSize when Y or ResponseNames does not fit the
    %   responses.
    %
    %   References:
    %       Hahn, G.J. and Meeker, W.Q. (1991). Statistical Intervals: A Guide
    %         for Practitioners. Wiley (interval for the mean of m new values).
    %       Myers, R.H., Montgomery, D.C. and Anderson-Cook, C.M. (2016).
    %         Response Surface Methodology, 4th ed. Wiley.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       yield = 60 + 0.3*runs.Temperature - 2*runs.pH + 0.3*sin(3*(1:height(runs)).');
    %       model = patworks.doe.fitResponseSurface(factors, runs, yield);
    %       best = patworks.doe.findBestSetting(model, Goals="maximize");
    %       check = patworks.doe.confirmRuns(model, best.Setting, [76.1; 75.8; 76.0], ...
    %           ResponseNames="Yield")
    %
    %   See also findBestSetting, designSpaceMC, patworks.doe.ResponseSurfaceModel,
    %   patworks.doe.GaussianProcessModel
    arguments
        models
        setting
        y {mustBeNumeric, mustBeReal}
        options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.ResponseNames {mustBeText} = strings(1, 0)
    end
    fitted = patworks.doe.internal.responseModels(models, options.Confidence);
    number = fitted.NumResponses;
    if ~istable(setting) || height(setting) ~= 1
        error('patworks:doe:NewRuns', ...
            'SETTING must be a table with one row: the setting at which the new runs were made.');
    end
    if number == 1 && isvector(y), y = y(:); end
    if ~ismatrix(y) || size(y, 2) ~= number || any(isinf(y), 'all')
        error('patworks:doe:ResponseSize', ...
            ['Y needs one column per response (%d) and one row per new run, with NaN where a ' ...
            'value is missing.'], number);
    end
    names = reshape(string(options.ResponseNames), 1, []);
    if isempty(names), names = "Y" + (1:number); end
    if numel(names) ~= number || any(ismissing(names))
        error('patworks:doe:ResponseSize', 'ResponseNames needs one name per response (%d).', number);
    end

    y = double(y);
    numRuns = sum(~isnan(y), 1);
    average = mean(y, 1, 'omitnan');              % NaN without values
    [predicted, lower, upper] = deal(NaN(1, number));
    last = 0;
    for part = fitted.Parts
        for k = 1:part.NumResponses
            % Each response has its own number of runs, and so its own range.
            response = last + k;
            [middle, low, high] = part.Model.predict(setting, Interval="prediction", ...
                Confidence=fitted.Confidence, NumNewRuns=max(numRuns(response), 1));
            predicted(response) = middle(k);
            if numRuns(response) > 0
                lower(response) = low(k);
                upper(response) = high(k);
            end
        end
        last = last + part.NumResponses;
    end
    inside = average >= lower & average <= upper;
    result = table(names.', numRuns.', average.', predicted.', lower.', upper.', inside.', ...
        VariableNames=["Response", "NumRuns", "Mean", "Predicted", "Lower", "Upper", "Inside"]);
    result.Properties.Description = sprintf( ...
        ['Average of new runs against the %g %% range that the fitted model gives for it, for ' ...
        'each response by itself. Inside does not prove the model; it is not contradicted.'], ...
        100*fitted.Confidence);
end
