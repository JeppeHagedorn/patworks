classdef MLR < patworks.regression.internal.LinearRegressor
    %MLR - Ordinary least-squares regression on a few variables
    %   OBJ = patworks.regression.MLR() creates an unfitted multiple linear
    %   regression; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D) for SpectralData D)
    %   solves Y = X*B + b0 by least squares and predict(FITTED,XNEW) returns
    %   predicted responses. Use it when you have fewer variables than samples
    %   and they are not strongly correlated (selected wavelengths, process
    %   variables); use PLS or PCR for full spectra.
    %
    %   Options:
    %       FitIntercept - centre X and Y on the calibration means (true)
    %       Scale        - also divide each variable by its standard
    %                      deviation (false); predictions do not change
    %       NJobs        - parallel workers for predicting many rows ("auto")
    %
    %   Properties (after fit):
    %       Coef, Intercept - q-by-p coefficients and 1-by-q intercept in
    %                         original units
    %       Rank            - numerical rank of the centred calibration X
    %       XMean, XScale, YMean, NumSamples, NumResponses
    %
    %   Methods: predict, diagnostics(X,Y) (predictions, residuals, metrics),
    %   score(X,Y,SampleWeights=W) (R²). fit takes Metadata=M from a pipeline
    %   and ignores it.
    %
    %   Notes:
    %       With more variables than samples (or collinear variables) the
    %       solution is the minimum-norm SVD solution (Golub and Reinsch 1970):
    %       it fits the calibration set exactly and predicts new samples badly.
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       few = d.select(':', round(linspace(1, d.NumVariables, 6)));
    %       model = fit(patworks.regression.MLR(), few.role("calibration"));
    %       patworks.plot.predicted(model, few.role("calibration"), few.role("test"));
    %
    %   See also patworks.regression.PLS, patworks.regression.PCR,
    %   patworks.featureSelection.SPASelector

    methods
        function obj = MLR(options)
            arguments
                options.FitIntercept (1,1) {mustBeA(options.FitIntercept,'logical')} = true
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj@patworks.regression.internal.LinearRegressor( ...
                options.FitIntercept, options.Scale, options.NJobs);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Learn original-unit coefficients from calibration rows
            %   FITTED = FIT(OBJ,X,Y) replaces previous fitted state.
            %   FITTED = FIT(...,Metadata=M) accepts pipeline metadata.
            %
            %   See also predict, diagnostics
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [X, Y] = patworks.internal.unwrapData(X, Y);
            [obj, Z, Yc] = obj.prepareCalibration(X, Y);
            [B, obj.Rank] = patworks.regression.internal.linearSolve(Z, Yc);
            obj = obj.finalizeCalibration(B, obj.NumResponses);
        end
    end
end
