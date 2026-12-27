function result = predictionError(plan, options)
    %predictionError - How precisely a plan predicts, over the whole region
    %   RESULT = patworks.doe.predictionError(PLAN) returns the standard error
    %   of the predicted mean against the share of the region in which it is not
    %   exceeded (the fraction of design space). Use it before the experiment
    %   to compare plans: a lower and flatter curve is better. The average and
    %   the largest error alone do not show how much of the region is good.
    %
    %   Inputs:
    %       PLAN - struct from patworks.doe.design
    %
    %   Options:
    %       ResidualSD     - standard deviation of the response between
    %                        repeated runs at the same settings, in response
    %                        units (default 1). With the default, the errors
    %                        are in units of this standard deviation
    %       PredictionRuns - table of physical settings that replaces the
    %                        region (default none: the feasible region of the
    %                        plan, or the PredictionRuns it was made with)
    %
    %   Result (struct):
    %       Share         - 0, 0.01, ..., 1 (column)
    %       StandardError - the standard error of the predicted mean that is
    %                       not exceeded in that share of the region (column)
    %       AverageError  - square root of the average prediction variance,
    %                       times ResidualSD
    %       LargestError  - the largest standard error that was found, also
    %                       the last value of StandardError
    %       NumPoints     - number of settings behind the curve
    %       Source        - where they come from: "sampled" (points drawn from
    %                       the region), "prediction-runs", or, when a region
    %                       cannot be sampled, "candidate-grid", "candidates"
    %                       or "plan-runs" (see diagnostics)
    %       ResidualSD    - as given
    %       A plan that cannot estimate its model has NaN for every error.
    %
    %   Notes:
    %       This is the error of the predicted mean. A single new run scatters
    %       by ResidualSD on top of it.
    %
    %       The curve uses up to 20000 points, the same on every call. The
    %       average is exact where diagnostics has the exact value: without a
    %       constraint and without bounds on mixture parts. The largest value
    %       is searched over the points, a grid with three settings per factor
    %       and the runs of the plan, as in diagnostics.
    %
    %       For a plan with whole plots or block effects ResidualSD is the
    %       scatter between runs of one whole plot (or one block), and the
    %       curve depends on the variance ratios that the plan assumes.
    %
    %   References:
    %       Zahran, A., Anderson-Cook, C.M. and Myers, R.H. (2003). Fraction of
    %         design space to assess prediction capability of response surface
    %         designs. J. Quality Technology 35, 377-386.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Family="i-optimal", Model="quadratic", ...
    %           NumRuns=12, AvoidDuplicates=false);
    %       precision = patworks.doe.predictionError(plan, ResidualSD=0.4);
    %       plot(100*precision.Share, precision.StandardError)
    %       xlabel("Share of the region (%)")
    %       ylabel("Standard error of the prediction")
    %
    %   See also design, diagnostics, designPower, suggestDesign
    arguments
        plan (1,1) struct
        options.ResidualSD (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1
        options.PredictionRuns {mustBeA(options.PredictionRuns,'table')} = table()
    end
    % plan.Region holds options of predictionRegion, see diagnostics.
    definition = struct('PredictionRuns', options.PredictionRuns);
    if isfield(plan, 'Region')
        definition = plan.Region;
        if ~isempty(options.PredictionRuns)
            definition.PredictionRuns = options.PredictionRuns;
        end
    end
    settings = namedargs2cell(definition);
    [matrix, modelInfo] = patworks.doe.modelMatrix(plan.Schema, plan.PhysicalRuns, ...
        Model=plan.Model, Terms=plan.Terms);
    region = patworks.doe.internal.predictionRegion(plan.Schema, modelInfo, settings{:});
    info = patworks.doe.internal.planDiagnostics(plan, region);
    if region.Source == "analytic"           % exact moments, but no points
        region = patworks.doe.internal.predictionRegion(plan.Schema, modelInfo, ...
            settings{:}, Sample=true);
    end
    rows = region.Rows;
    if region.Source == "plan-runs", rows = matrix; end

    share = (0:100).'/100; numPoints = size(rows, 1);
    curve = NaN(101, 1); average = NaN;
    if info.IsFullRank
        [~, errors] = patworks.doe.internal.planErrors(plan);
        if ~isempty(errors), matrix = errors.Factor*matrix; end
        [~, r] = qr(matrix, 0);
        variance = sort(sum((rows/r).^2, 2));
        curve = variance(max(1, ceil((0:100).'*numPoints/100)));
        curve(end) = max(curve(end), info.MaxPredictionVariance);
        average = info.AveragePredictionVariance;
    end
    sd = double(options.ResidualSD);
    curve = sd*sqrt(curve);
    result = struct('Share', share, 'StandardError', curve, ...
        'AverageError', sd*sqrt(average), 'LargestError', curve(end), ...
        'NumPoints', numPoints, 'Source', region.Source, 'ResidualSD', sd);
end
