classdef PCR < patworks.regression.internal.LinearRegressor
    %PCR - Principal component regression of responses on spectra
    %   OBJ = patworks.regression.PCR(NumComponents=A) creates an unfitted
    %   model; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D) for SpectralData D) finds
    %   the A principal components of the calibration spectra and regresses
    %   the responses on their scores; predict(FITTED,XNEW) returns predicted
    %   responses. Use it when you want components that describe X
    %   regardless of the response (for example to compare with a PCA you
    %   already trust); PLS usually needs fewer components for the same error.
    %   Use MLR when there are only a few, uncorrelated variables.
    %
    %   Options:
    %       NumComponents - number of principal components (2); at most the
    %                       rank of the centred calibration spectra
    %       FitIntercept  - centre X and Y on the calibration means (true)
    %       Scale         - also divide each variable by its standard
    %                       deviation (false: centring only)
    %       NJobs         - parallel workers for predicting many rows ("auto")
    %
    %   Properties (after fit):
    %       Coef, Intercept        - q-by-p coefficients and 1-by-q intercept
    %                                in original units
    %       XScores, XLoadings     - n-by-A scores and p-by-A loadings
    %       ExplainedVarianceRatio - A-by-1 share of X variance per component
    %       ExplainedVariance      - A-by-1 score variances
    %       ScoreCoefficients      - A-by-q regression of Y on the scores
    %       Rank, XMean, XScale, YMean, NumComponentsFitted
    %
    %   Methods: predict, transform (scores of new samples), diagnostics(X,Y)
    %   (predictions, residuals, metrics), score(X,Y,SampleWeights=W) (R²).
    %   fit and transform take Metadata=M from a pipeline and ignore it.
    %
    %   Notes:
    %       Components are ranked by X variance, not by relevance to Y, so a
    %       small but predictive component can come late.
    %       Guide: docs/MODELS.md (PLS, PCR and MLR).
    %
    %   References:
    %       Massy, W.F. (1965). Principal components regression in exploratory
    %         statistical research. J. Am. Stat. Assoc. 60, 234-256.
    %       Jolliffe, I.T. (1982). A note on the use of principal components in
    %         regression. Appl. Stat. 31, 300-303.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PCR(NumComponents=6), d.role("calibration"));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.regression.PLS, patworks.regression.MLR,
    %   patworks.decomposition.PCA, patworks.Pipeline

    properties (SetAccess = private)
        NumComponents = 2
        NumComponentsFitted = 0
        XLoadings = []
        XScores = []
        ExplainedVariance = []
        ExplainedVarianceRatio = []
        ScoreCoefficients = []
    end

    methods
        function obj = PCR(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.FitIntercept (1,1) {mustBeA(options.FitIntercept,'logical')} = true
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj@patworks.regression.internal.LinearRegressor( ...
                options.FitIntercept, options.Scale, options.NJobs);
            obj.NumComponents = double(options.NumComponents);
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
            [U, S, V] = svd(Z, 'econ');
            singular = diag(S);
            obj.Rank = nnz(singular > max(size(Z)) * eps(max(singular)));
            if obj.NumComponents > obj.Rank
                error('patworks:regression:TooManyComponents', ...
                    'NumComponents exceeds numerical predictor rank.');
            end

            a = obj.NumComponents;
            sRetained = singular(1:a);
            obj.NumComponentsFitted = a;
            obj.XLoadings = V(:, 1:a);
            obj.XScores = U(:, 1:a) .* sRetained.';
            obj.ScoreCoefficients = (U(:, 1:a).' * Yc) ./ sRetained;
            obj.ExplainedVariance = sRetained.^2 / (obj.NumSamples - 1);
            obj.ExplainedVarianceRatio = sRetained.^2 / sum(singular.^2);

            B = obj.XLoadings * obj.ScoreCoefficients;
            obj = obj.finalizeCalibration(B, a);
        end

        function T = transform(obj, X, options)
            %TRANSFORM - Project samples on calibration components
            %   T = TRANSFORM(OBJ,X) applies fitted centering and scaling.
            %
            %   See also fit, predict
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = obj.validatePredictors(X);
            T = ((X - obj.XMean) ./ obj.XScale) * obj.XLoadings;
        end

        function [T, obj] = fitTransform(obj, X, Y, options)
            %fitTransform - Fit a value model and return calibration scores
            %   [T,FITTED] = fitTransform(OBJ,X,Y) also returns fitted state.
            %
            %   See also fit, transform
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, Y, metadata] = patworks.internal.unwrapData(X, Y, options.Metadata);
            obj = obj.fit(X, Y, Metadata=metadata);
            T = obj.XScores;
        end
    end
end
