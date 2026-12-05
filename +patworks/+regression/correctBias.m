function [model, statistics] = correctBias(estimator, X, Y, options)
    %correctBias - Estimate a slope and offset correction for a prediction model
    %   [MODEL,STATISTICS] = correctBias(ESTIMATOR,X,Y) wraps a fitted value
    %   ESTIMATOR and learns an output correction from separate reference rows.
    %
    %   See also BiasCorrectedRegressor, patworks.metrics.limitOfDetection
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
