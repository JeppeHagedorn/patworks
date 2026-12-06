function [model, statistics] = correctBias(estimator, X, Y, options)
    %correctBias - Fit a slope and bias correction to a fitted model in one call
    %   [MODEL,STATS] = patworks.regression.correctBias(ESTIMATOR,X,Y) wraps
    %   the fitted ESTIMATOR in a BiasCorrectedRegressor and fits the
    %   correction on the reference samples X, Y (ESTIMATOR is not refitted).
    %   MODEL predicts corrected responses; STATS is MODEL.Statistics. Use it
    %   when a few new reference samples show that predictions are offset
    %   (new instrument, raw-material lot); see BiasCorrectedRegressor.
    %
    %   Options:
    %       UseSlope      - fit slope and bias (true); false fits bias only
    %       Method        - "least-squares" (default) or "robust" (bisquare)
    %       MinSamples    - warn when the slope rests on fewer samples (3)
    %       MaxIterations - robust reweighting iterations (100)
    %       Tolerance     - robust convergence tolerance (1e-10)
    %       Input         - "predictors" (default; X are spectra) or
    %                       "predictions" (X are ESTIMATOR predictions)
    %       Metadata      - metadata struct passed to ESTIMATOR (struct())
    %
    %   Result (STATS):
    %       Intercept, Slope    - prediction = Intercept + Slope*reference
    %       CalibrationRMSEBefore, CalibrationRMSEAfter - on X, Y (optimistic)
    %       Weights, Residuals, UsedSlope, Iterations, Converged
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       pls = fit(patworks.regression.PLS(NumComponents=5, Scale=false), d.role("calibration"));
    %       [model, stats] = patworks.regression.correctBias(pls, d.role("transfer").where("Instrument", 2), []);
    %       disp([stats.CalibrationRMSEBefore, stats.CalibrationRMSEAfter])
    %
    %   See also patworks.regression.BiasCorrectedRegressor,
    %   patworks.regression.DomainInvariantPLS
    arguments
        estimator
        X
        Y
        options.UseSlope (1,1) {mustBeA(options.UseSlope,'logical')} = true
        options.Method {mustBeTextScalar,mustBeMember(options.Method,["least-squares","robust"])} = "least-squares"
        options.MinSamples (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 3
        options.MaxIterations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 100
        options.Tolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-10
        options.Input {mustBeTextScalar,mustBeMember(options.Input,["predictors","predictions"])} = "predictors"
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
    end
    model = patworks.regression.BiasCorrectedRegressor(estimator, ...
        UseSlope=options.UseSlope, ...
        Method=options.Method, ...
        MinSamples=options.MinSamples, ...
        MaxIterations=options.MaxIterations, ...
        Tolerance=options.Tolerance);
    model = model.fit(X, Y, Input=options.Input, Metadata=options.Metadata);
    statistics = model.Statistics;
end
