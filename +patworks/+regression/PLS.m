classdef PLS < patworks.Transformer
    %PLS - Partial least squares regression of responses on spectra
    %   OBJ = patworks.regression.PLS(NumComponents=A) creates an unfitted
    %   PLS model; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D) for SpectralData D)
    %   finds A latent variables (LVs) that best explain the responses, and
    %   predict(FITTED,XNEW) returns predicted responses. Use it as the default
    %   calibration model for spectra (many correlated variables, few samples).
    %   Use PCR when you want components chosen from X alone, MLR for a few
    %   uncorrelated variables, and RobustPLS or HuberPLS when the calibration
    %   set contains outliers.
    %
    %   Options:
    %       NumComponents - number of LVs (2); choose it by cross-validation
    %       Scale         - false (default): mean-centre only; true:
    %                       autoscale, i.e. centre and divide every variable
    %                       and response by its standard deviation
    %       Algorithm     - 1 or "ikpls1" (default), 2 or "ikpls2" (forms
    %                       X'X; faster when samples far outnumber variables),
    %                       both Improved Kernel PLS (Dayal & MacGregor 1997,
    %                       algorithms 1 and 2), "simpls" (de Jong 1993) or
    %                       "dspls" (Andersson 2009). All four give the same
    %                       predictions for one response; "simpls" differs
    %                       slightly for several responses (it deflates X'Y
    %                       by a projection on the loadings, not by the
    %                       scores). See "Score scale" below.
    %       DType         - "double" (default) or "single" precision
    %       MissingY      - calibration rows with a missing response (NaN):
    %                       "error" (default; MATLAB:validators:mustBeFinite)
    %                       or "omit" (drop every row with a NaN
    %                       in any response before fitting; NumOmittedRows)
    %       StoreCovariance - keep a compact factor of the calibration
    %                       X covariance (CovarianceFactor), needed by
    %                       MissingX="tsr" (false)
    %       MissingX      - calibration spectra with missing values (NaN):
    %                       "error" (default; NaN is an error) or
    %                       "em" (iterative imputation, see below)
    %       MaxIterations - imputation iterations of MissingX="em" (500)
    %       Tolerance     - MissingX="em" stops when the imputed values
    %                       change by less than this, relative (1e-8)
    %
    %   Properties (after fit):
    %       Coef           - q-by-p regression coefficients in original units
    %       Intercept      - 1-by-q intercept, y = X*Coef.' + Intercept, i.e.
    %                        YMean - XMean*Coef.'
    %       XScores        - n-by-A calibration scores (orthogonal; their
    %                        norm depends on Algorithm, see "Score scale")
    %       XLoadings      - p-by-A X loadings
    %       XWeights       - p-by-A unit-norm NIPALS weights, which act on
    %                        the deflated X, for every Algorithm. For one
    %                        response all four algorithms give the same
    %                        values; with several, "simpls" is a different
    %                        model and its weights (from the second LV on)
    %                        differ from the others' (see "Score scale")
    %       YLoadings      - q-by-A response loadings
    %       XRotations     - p-by-A map from scaled X to scores
    %       ExplainedXVarianceRatio, ExplainedYVarianceRatio - 1-by-A share of
    %                        X and response variance explained by each LV
    %       XMean, XStd, YMean, YStd - centring and scaling used (Std is ones
    %                        when Scale=false)
    %       MaxStableComponents - LVs extracted before a stopping rule
    %                        fired (see "Unstable components"); equals
    %                        NumComponents unless the data ran out of rank
    %                        or the responses were already fitted exactly
    %       NumOmittedRows - calibration rows dropped by MissingY="omit"
    %       CovarianceFactor - p-by-r F with F*F' the covariance of the
    %                        centred (and scaled) calibration X, r <=
    %                        min(n-1,p) (StoreCovariance=true or
    %                        MissingX="em"), else []
    %       NumIterations, TerminationReason - imputation iterations and
    %                        why they stopped ("relative-change",
    %                        "maximum-iterations", or "complete-data" when
    %                        the calibration X had no NaN)
    %       Converged      - false when unfitted or when the imputation
    %                        stopped at MaxIterations ("maximum-iterations"),
    %                        else true (derived from TerminationReason)
    %       LastRelativeChange - relative update of the imputed values in
    %                        the last iteration (0 when nothing was imputed)
    %       MaxAbsImputed, MaxAbsObserved - largest |imputed value| and
    %                        largest |observed value| of the variables with
    %                        gaps (0 when nothing was imputed): an imputed
    %                        value far beyond the observed scale marks a
    %                        failed imputation. A model saved by PATworks
    %                        1.1.0 or earlier that imputed gaps reads NaN
    %                        for LastRelativeChange and MaxAbsObserved
    %       NumMissing, MissingFraction - count and share of NaN entries in
    %                        the calibration X used for fitting
    %       MissingIndices, ImputedValues - linear indices of those entries
    %                        in the X given to fit and their imputed values
    %
    %   Methods:
    %       predict(FITTED,X)    - predicted responses with all A LVs
    %       predictAllComponents - A-by-n-by-q predictions with 1..A LVs
    %       transform(FITTED,X)  - scores of new samples
    %       diagnostics(FITTED,X,Y) - scores, predictions, Q residuals, metrics
    %       score(FITTED,X,Y,SampleWeights=W) - R² averaged over responses
    %   All methods take SpectralData or a matrix; Metadata=M passes pipeline
    %   metadata and is otherwise ignored.
    %
    %   Missing predictor values: predict, predictAllComponents, transform
    %   and diagnostics take MissingX=M for new samples with NaN variables:
    %       "error" - (default, unless fitted with MissingX="em") NaN is an
    %                 error
    %       "tsr"   - trimmed score regression (Arteaga & Ferrer 2002;
    %                 recommended; the default for input with NaN when the
    %                 model was fitted with MissingX="em"); needs
    %                 StoreCovariance=true (or MissingX="em") at fit
    %       "pmp"   - projection to the model plane: least-squares fit of the
    %                 observed variables to XLoadings (Nelson et al. 1996)
    %   The responses are predicted from the estimated scores (T*YLoadings').
    %   Rows without NaN give exactly the MissingX="error" result; a row with
    %   every variable missing is an error (patworks:missing:AllVariablesMissing).
    %   diagnostics sums QResiduals over the observed variables only.
    %
    %   Missing calibration values: with MissingX="em", fit accepts NaN in X
    %   and imputes it iteratively (as EM-PCA, Walczak and Massart 2001, with
    %   the PLS X model): gaps start at their column means, then a PLS model
    %   with NumComponents LVs is fitted to the completed data (centring and
    %   scaling re-estimated each time) and the gaps are replaced by its X
    %   reconstruction T*P', until the imputed values change by less than
    %   Tolerance or MaxIterations is reached (warning
    %   patworks:missing:NotConverged, which states the last relative
    %   update and the largest imputed and observed magnitudes). The stored
    %   model is the fit to the last completed matrix, also after that
    %   warning: check Converged (false when TerminationReason is
    %   "maximum-iterations"), LastRelativeChange, MaxAbsImputed against
    %   MaxAbsObserved, and ImputedValues before using it. A non-converged
    %   imputation can diverge, so a higher MaxIterations is no remedy:
    %   validate another way to fill the gaps inside each training fold.
    %   gridSearch and randomSearch count such a fit as a failed candidate
    %   (AllowNonconvergedEM=true to rank it anyway). Responses must be
    %   complete or dropped by
    %   MissingY="omit" (applied first). NumComponents must be below
    %   min(n-1,p) (patworks:missing:TooManyComponents); a variable missing
    %   in every sample (patworks:missing:AllSamplesMissing) or a sample with
    %   every variable missing (patworks:missing:AllVariablesMissing) is an
    %   error. Data without NaN give exactly the MissingX="error" model. The
    %   covariance factor of the completed data is always stored, and the
    %   methods above default to MissingX="tsr" for input with NaN, so such a
    %   model predicts gapped samples in crossValidate and in a Pipeline
    %   (where it must be the first step).
    %
    %   Notes:
    %       Scale defaults to false (mean centring only), the usual choice for
    %       spectra in the same units; autoscaling would give noisy, low-signal
    %       wavelengths the same weight as strong bands. Pass Scale=true when
    %       variables have different units.
    %       Centring is done internally; do not add a centring step before PLS.
    %       As a step of a Pipeline, PLS is fitted with the pipeline's
    %       responses on the training rows and hands its X scores (columns
    %       named plsregression0, plsregression1, ...) to the next step.
    %       Responses must be numeric (patworks:regression:InvalidResponses
    %       otherwise): for class labels use patworks.classification.PLSDA
    %       as the step. Guide: docs/MODELS.md (Compress first).
    %       MissingY="omit" drops rows only from the PLS fit; in a Pipeline
    %       the earlier steps still see every row.
    %       Guide: docs/MODELS.md (PLS, PCR and MLR; Missing values).
    %       XScale is the same as XStd (the name HuberPLS and SVMDA use).
    %
    %   Score scale: "ikpls1" and "ikpls2" return unnormalised scores (T'*T
    %   diagonal, scores in the units of X), "simpls" and "dspls"
    %   orthonormal scores (T'*T = I). XRotations scale like the scores
    %   (T = X*R); XLoadings and YLoadings scale inversely, so Coef,
    %   predictions, Q residuals, Hotelling T2 and VIP do not depend on
    %   it, but score plots, raw XScores, XRotations, XLoadings and PLS-DA
    %   centroid distances compared across algorithms do. XWeights are the
    %   NIPALS weights for every algorithm: for "simpls" they are de Jong's
    %   directions R orthonormalised in order (the R themselves, which act
    %   on the undeflated X, are XRotations up to scale), so XWeights and
    %   VIP agree across the four algorithms for one response. With
    %   several responses "simpls" fits a different model (its weights and
    %   VIP differ from the second LV on; the first weight is the same).
    %
    %   Unstable components: fit warns patworks:regression:UnstableComponents
    %   ("Only k components are numerically stable") when fewer than
    %   NumComponents LVs can be extracted. Component a is refused when the
    %   largest singular value of X'Y of the deflated data is below eps
    %   times S0 = max(||X'Y||_F, 4*sqrt(n)*||X||_F*||mean(Y)./YStd||) of
    %   the centred (scaled) data (about sqrt(eps)*S0 with at least as many
    %   responses as variables), i.e. nothing is left to explain, or when
    %   its score t'*t is below eps times the largest so far, i.e. X has no
    %   rank left (NumComponents above the rank of the centred X, which is
    %   at most n-1). The rule is relative, so rescaling X or Y does not
    %   change it. MaxStableComponents then holds the number extracted;
    %   later scores, loadings and weights are zero, the coefficients (and
    %   predictAllComponents) for more LVs repeat that fit, and predict uses
    %   it. Typical causes: too many LVs for the samples or the rank, a
    %   constant response, or a response that is an exact linear function of
    %   X. Lower NumComponents to MaxStableComponents or below; in a
    %   deliberate component search, warning("off",
    %   "patworks:regression:UnstableComponents") silences it.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = patworks.regression.PLS(NumComponents=4, StoreCovariance=true);
    %       model = fit(model, d.role("calibration"));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %       test = d.role("test");
    %       Xnew = test.X;
    %       Xnew(1, 50:80) = NaN;                     % a gap in one spectrum
    %       yhat = predict(model, Xnew, MissingX="tsr");
    %       cal = d.role("calibration");
    %       Xcal = cal.X;
    %       Xcal(2:4, 30:60) = NaN;                   % gaps in the calibration
    %       em = fit(patworks.regression.PLS(NumComponents=4, MissingX="em"), Xcal, cal.Y);
    %       yhat = predict(em, Xnew);                 % TSR for the gapped row
    %
    %   References:
    %       Dayal, B.S., MacGregor, J.F. (1997). Improved PLS algorithms.
    %       Journal of Chemometrics 11, 73-85. (Algorithm 1 and 2, default.)
    %       de Jong, S. (1993). SIMPLS: an alternative approach to partial
    %       least squares regression. Chemometrics and Intelligent
    %       Laboratory Systems 18, 251-263.
    %       Andersson, M. (2009). A comparison of nine PLS1 algorithms.
    %       Journal of Chemometrics 23, 518-529.
    %       Wold, S., Sjöström, M., Eriksson, L. (2001). PLS-regression: a
    %       basic tool of chemometrics. Chemometrics and Intelligent
    %       Laboratory Systems 58, 109-130.
    %
    %   See also patworks.regression.PCR, patworks.regression.MLR,
    %   patworks.regression.RobustPLS, patworks.classification.PLSDA,
    %   patworks.modelSelection.plsPathSearch

    properties (SetAccess = private)
        NumComponents = 2 % Requested number of latent components
        Scale = false % Whether to scale both centered data blocks
        Algorithm = 1 % Solver: 1, 2, "simpls", or "dspls"
        DType = "double" % Arithmetic precision, double or single
        MissingY = "error" % Calibration rows with missing responses: "error" or "omit"
        StoreCovariance = false % Keep the calibration covariance factor for TSR
        MissingX = "error" % Calibration X with NaN: "error" or "em" (iterative imputation)
        MaxIterations = 500 % Imputation iterations of MissingX="em"
        Tolerance = 1e-8 % Relative change of the imputed values that stops MissingX="em"
    end

    properties (SetAccess = protected)
        XScores = [] % Calibration predictor scores, samples by components
        XWeights = [] % Predictor weights, features by components
        YWeights = [] % Response weights, equal to response loadings
        XLoadings = [] % Predictor loadings, features by components
        YLoadings = [] % Response loadings, targets by components
        XRotations = [] % Predictor rotations, features by components
        Coef = [] % Original-unit coefficients, targets by features
        Intercept = [] % True intercept: y = X*Coef.' + Intercept (YMean - XMean*Coef.')
        XMean = [] % Training predictor means
        YMean = [] % Training response means
        XStd = [] % Training predictor sample deviations or ones
        YStd = [] % Training response sample deviations or ones
        ComponentCoefficients = [] % Scaled coefficients, A by P by Q
        ExplainedXVarianceRatio = [] % Per-component X variance reductions
        ExplainedYVarianceRatio = [] % Per-component Y variance reductions
        MaxStableComponents = 0 % Leading numerically stable components
        NumResponses = 0 % Number of response variables
        NumOmittedRows = 0 % Calibration rows dropped by MissingY="omit"
        CovarianceFactor = [] % p-by-r factor F of the calibration covariance, S = F*F'
        NumIterations = 0 % Imputation iterations (MissingX="em")
        TerminationReason = "unfitted" % Why the imputation stopped
        NumMissing = 0 % NaN entries in the calibration X
        MissingFraction = 0 % Share of NaN entries in the calibration X
        MissingIndices = zeros(0, 1) % Linear indices of the NaN entries of the calibration X
        ImputedValues = zeros(0, 1) % Imputed values of those entries
    end

    properties (SetAccess = protected, Hidden)
        % Set by fit; a model saved by PATworks 1.1.0 or earlier loads
        % with the defaults, and its EM diagnostics then read NaN.
        EMDiagnosticsRecorded = false
        StoredLastRelativeChange = 0
        StoredMaxAbsObserved = 0
    end

    properties (Dependent, SetAccess = private)
        Converged % False when unfitted or the imputation stopped at MaxIterations
        LastRelativeChange % Relative update of the imputed values in the last iteration
        MaxAbsImputed % Largest absolute imputed value (0 without gaps)
        MaxAbsObserved % Largest absolute observed value of the variables with gaps
        YRotations % Response rotations with the NumPy relative-eps cutoff
    end

    methods
        function obj = PLS(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal, ...
                    mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.Algorithm = 1
                options.DType {mustBeTextScalar, ...
                    mustBeMember(options.DType,["double","single"])} = "double"
                options.MissingY {mustBeTextScalar, ...
                    mustBeMember(options.MissingY,["error","omit"])} = "error"
                options.StoreCovariance (1,1) {mustBeA(options.StoreCovariance,'logical')} = false
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","em"])} = "error"
                options.MaxIterations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeInteger,mustBePositive} = 500
                options.Tolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-8
            end
            obj.NumComponents = double(options.NumComponents);
            obj.Scale = options.Scale;
            obj.Algorithm = parsePLSAlgorithm(options.Algorithm);
            obj.DType = string(options.DType);
            obj.MissingY = string(options.MissingY);
            obj.StoreCovariance = options.StoreCovariance;
            obj.MissingX = string(options.MissingX);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
        end

        function rotations = get.YRotations(obj)
            obj.requireFitted();
            rotations = patworks.regression.internal.relativePinv(obj.YLoadings.');
        end

        function [T, U] = transform(obj, X, y, options)
            %TRANSFORM - Project predictors and optional responses to scores
            %   MissingX="tsr" or "pmp" estimates the scores of rows with NaN.
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            if nargout > 1
                [X, y] = patworks.internal.unwrapData(X, y, struct(), obj.NumResponses);
            else
                X = patworks.internal.unwrapData(X); % stored responses only feed U
            end
            method = obj.missingMethod(options, X);
            if method == "error"
                mustBeFinite(X);
                X = obj.validateTransformInput(X);
                T = obj.transformCore(X);
            else
                X = obj.scaledMissingPredictors(X);
                T = obj.missingScoresPath(X, method);
            end
            U = [];
            if ~isempty(y)
                [y, unknown] = obj.scoreResponses(y, size(X, 1));
                U = ((cast(y, obj.DType) - obj.YMean) ./ obj.YStd) * obj.YRotations;
                U(unknown, :) = NaN;
            end
        end

        function [T, obj, U] = fitTransform(obj, X, y, options)
            %fitTransform - Fit and return latent scores and the fitted value
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            if obj.MissingX ~= "em"
                mustBeFinite(X);
            end
            obj = obj.fit(X, y, Metadata=metadata);
            [T, U] = obj.transform(X, y, Metadata=metadata);
        end

        function Y = predict(obj, X, options)
            %PREDICT - Predict responses with the fitted component count
            %   MissingX="tsr" or "pmp" predicts rows with NaN variables.
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            X = patworks.internal.unwrapData(X);
            method = obj.missingMethod(options, X);
            if method == "error"
                Y = obj.predictScaled(obj.scaledPredictors(X), obj.NumComponents);
                return
            end
            X = obj.scaledMissingPredictors(X);
            coefficients = reshape( ...
                obj.ComponentCoefficients(obj.NumComponents, :, :), ...
                obj.NumFeaturesIn, obj.NumResponses);
            incomplete = any(isnan(X), 2);
            filled = X;
            filled(isnan(filled)) = 0;
            Y = filled * coefficients;
            if any(incomplete)
                count = obj.NumComponents;
                T = obj.missingLatent(X(incomplete, :), method, count);
                Y(incomplete, :) = T * obj.YLoadings(:, 1:count).';
            end
            Y = Y .* obj.YStd + obj.YMean;
        end

        function Y = predictAllComponents(obj, X, options)
            %predictAllComponents - Predict using every leading component count
            %   MissingX="tsr" or "pmp" estimates rows with NaN variables
            %   separately for each component count.
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            X = patworks.internal.unwrapData(X);
            method = obj.missingMethod(options, X);
            incomplete = false(0, 1);
            missingRows = [];
            if method == "error"
                X = obj.scaledPredictors(X);
            else
                X = obj.scaledMissingPredictors(X);
                incomplete = any(isnan(X), 2);
                missingRows = X(incomplete, :);
                X(isnan(X)) = 0;
            end
            coefficients = reshape(permute(obj.ComponentCoefficients, [2 3 1]), ...
                obj.NumFeaturesIn, obj.NumResponses * obj.NumComponents);
            Y = permute(reshape(X * coefficients, size(X, 1), ...
                obj.NumResponses, obj.NumComponents), [3 1 2]);
            if any(incomplete)
                for count = 1:obj.NumComponents
                    T = obj.missingLatent(missingRows, method, count);
                    Y(count, incomplete, :) = reshape( ...
                        T * obj.YLoadings(:, 1:count).', 1, [], obj.NumResponses);
                end
            end
            Y = Y .* reshape(obj.YStd, 1, 1, []) + reshape(obj.YMean, 1, 1, []);
        end

        function [X, Y] = inverseTransform(obj, T, U)
            %inverseTransform - Reconstruct data from latent score matrices
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                T {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                U {mustBeNumeric,mustBeReal,mustBeFinite} = []
            end
            obj.requireFitted();
            T = obj.scoreMatrix(T);
            X = (T * obj.XLoadings(:, 1:size(T, 2)).') .* obj.XStd + obj.XMean;
            Y = [];
            if ~isempty(U)
                U = obj.scoreMatrix(U);
                Y = (U * obj.YLoadings(:, 1:size(U, 2)).') .* obj.YStd + obj.YMean;
            end
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Return scores, predictions, residuals, and regression metrics
            %   MissingX="tsr" or "pmp" accepts rows with NaN variables; their
            %   QResiduals sum over the observed variables only.
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            [X, y] = patworks.internal.unwrapData(X, y, struct(), obj.NumResponses);
            method = obj.missingMethod(options, X);
            if method == "error"
                mustBeFinite(X);
                obj.requireFitted();
                X = obj.validateTransformInput(X);
                T = obj.transformCore(X);
                prediction = obj.predict(X);
                rebuilt = obj.inverseTransform(T);
                residualQ = sum((X - rebuilt).^2, 2);
            else
                obj.requireFitted();
                X = patworks.preprocessing.internal.missingMatrix(X);
                T = obj.transform(X, MissingX=method);
                prediction = obj.predict(X, MissingX=method);
                rebuilt = obj.inverseTransform(T);
                residualQ = sum((X - rebuilt).^2, 2);
                incomplete = any(isnan(X), 2);
                residualQ(incomplete) = sum( ...
                    (X(incomplete, :) - rebuilt(incomplete, :)).^2, 2, 'omitnan');
            end
            data = struct('Scores', T, 'Predictions', {prediction}, ...
                'Reconstruction', rebuilt, 'QResiduals', residualQ, ...
                'Residuals', [], 'Metrics', []);
            if ~isempty(y)
                y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), obj.NumResponses);
                data.Residuals = y - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(y, prediction);
            end
        end

        function value = score(obj, X, y, options)
            %SCORE - Calculate uniformly averaged response R squared
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.SampleWeights = []
            end
            [X, y] = patworks.internal.unwrapData(X, y, struct(), obj.NumResponses);
            if obj.MissingX ~= "em"
                mustBeFinite(X);
            end
            if isempty(y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            prediction = obj.predict(X);
            y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), obj.NumResponses);
            weights = patworks.regression.internal.sampleWeights(options.SampleWeights, size(y, 1));
            if size(y, 1) < 2
                warning('patworks:regression:UndefinedR2', ...
                    'R squared is undefined with fewer than two samples.');
                value = NaN;
                return
            end
            if nnz(weights) == 1
                value = mean(y(weights > 0, :) == double(prediction(weights > 0, :)));
            else
                value = patworks.metrics.r2(y, prediction, ...
                    SampleWeights=weights, VectorAsSamples=false);
            end
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return names of the latent output features
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = "plsregression" + string(0:obj.NumComponents-1);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace spectral axes with component labels
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                metadata (1,1) {mustBeA(metadata,'struct')}
            end
            obj.requireFitted();
            if isfield(metadata, 'XAxis')
                metadata = rmfield(metadata, 'XAxis');
            end
            metadata.FeatureNames = obj.getFeatureNamesOut();
        end
    end

    methods (Hidden)
        function tf = acceptsMissingX(obj)
            %acceptsMissingX - True when fit imputes NaN (MissingX="em")
            tf = obj.MissingX == "em";
        end

        function predictions = predictComponentCounts(obj, X, counts)
            %predictComponentCounts - predict of the models with COUNTS LVs, from one fit
            %   P = predictComponentCounts(FITTED, X, COUNTS) returns a cell
            %   with one prediction per entry of COUNTS (each at most
            %   NumComponents). P{k} is computed by the same code as predict
            %   (predictScaled on the centred, scaled complete rows) with the
            %   COUNTS(k)-component coefficients. Those coefficients are
            %   built by the same recurrence steps whatever the fitted
            %   NumComponents, so P{k} equals predict of PLS fitted with
            %   NumComponents=COUNTS(k) for Algorithm 1 or 2. Used by the
            %   shared component paths of crossValidate candidates
            %   (gridSearch, patworks.app.Model). Only for a
            %   patworks.regression.PLS itself (not PLSDA or another
            %   subclass) with MissingX="error".
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                counts {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive}
            end
            if ~strcmp(class(obj), 'patworks.regression.PLS') || obj.MissingX ~= "error"
                error('patworks:regression:ComponentCountsUnsupported', ...
                    'predictComponentCounts is for a PLS regression with MissingX="error".');
            end
            if any(counts(:) > obj.NumComponents)
                error('patworks:regression:TooManyComponents', ...
                    'Counts must not exceed the fitted NumComponents (%d).', obj.NumComponents);
            end
            X = obj.scaledPredictors(patworks.internal.unwrapData(X));
            predictions = cell(1, numel(counts));
            for index = 1:numel(counts)
                predictions{index} = obj.predictScaled(X, counts(index));
            end
        end

        function obj = withoutEMDiagnostics(obj)
            %withoutEMDiagnostics - The model as loaded from PATworks 1.1.0 or earlier
            %   Resets the stored EM diagnostics to their defaults, as load
            %   does for a model saved before they existed (for tests).
            obj.EMDiagnosticsRecorded = false;
            obj.StoredLastRelativeChange = 0;
            obj.StoredMaxAbsObserved = 0;
        end
    end

    methods
        function value = get.Converged(obj)
            value = ~any(string(obj.TerminationReason) == ["unfitted", "maximum-iterations"]);
        end

        function value = get.LastRelativeChange(obj)
            value = patworks.internal.emStoredDiagnostic(obj.TerminationReason, ...
                obj.EMDiagnosticsRecorded, obj.StoredLastRelativeChange);
        end

        function value = get.MaxAbsImputed(obj)
            value = 0;
            if ~isempty(obj.ImputedValues)
                value = max(abs(double(obj.ImputedValues)));
            end
        end

        function value = get.MaxAbsObserved(obj)
            value = patworks.internal.emStoredDiagnostic(obj.TerminationReason, ...
                obj.EMDiagnosticsRecorded, obj.StoredMaxAbsObserved);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, ~)
            obj.NumOmittedRows = 0;
            obj.NumIterations = 0;
            obj.TerminationReason = "complete-data";
            obj.NumMissing = 0;
            obj.MissingFraction = 0;
            obj.MissingIndices = zeros(0, 1);
            obj.ImputedValues = zeros(0, 1);
            obj.EMDiagnosticsRecorded = true;
            obj.StoredLastRelativeChange = 0;
            obj.StoredMaxAbsObserved = 0;
            rowsGiven = size(X, 1);
            kept = (1:rowsGiven).';
            if obj.MissingY == "omit"
                [X, y, obj.NumOmittedRows, kept] = omitMissingResponses(X, y);
            end
            if size(X, 1) < 2
                error('patworks:regression:TooFewSamples', ...
                    'PLS regression requires at least two calibration samples.');
            end
            if isempty(y)
                error('patworks:regression:MissingResponses', ...
                    'PLS regression fitting requires responses.');
            end
            if ~isnumeric(y)
                error('patworks:regression:InvalidResponses', ...
                    ['PLS regression needs numeric responses; it received %s. For class ' ...
                     'labels use patworks.classification.PLSDA, which also serves as the ' ...
                     'supervised compression step of a Pipeline.'], class(y));
            end
            y = patworks.regression.internal.responseMatrix(y, size(X, 1));
            if obj.NumComponents > min(size(X))
                error('patworks:regression:TooManyComponents', ...
                    'NumComponents must not exceed min(samples,features).');
            end
            if obj.MissingX == "em"
                gaps = isnan(X);
                if any(gaps, 'all')
                    observed = double(X(:, any(gaps, 1)));
                    observed = observed(~isnan(observed));
                    [X, iterations, reason, change] = obj.imputeCalibration(X, y);
                    [rows, columns] = find(gaps);
                    obj.NumIterations = iterations;
                    obj.TerminationReason = reason;
                    obj.NumMissing = nnz(gaps);
                    obj.MissingFraction = nnz(gaps) / numel(gaps);
                    obj.MissingIndices = sub2ind([rowsGiven, size(X, 2)], kept(rows), columns);
                    obj.ImputedValues = X(gaps);
                    obj.StoredLastRelativeChange = double(change);
                    obj.StoredMaxAbsObserved = max([0; abs(observed)]);
                    if ~obj.Converged
                        warning('patworks:missing:NotConverged', ...
                            patworks.internal.emNotConvergedMessage( ...
                            patworks.internal.emConvergenceReport(obj), ""));
                    end
                end
            end
            state = obj.fitState(X, y);
            obj.XMean = state.XMean;
            obj.YMean = state.YMean;
            obj.XStd = state.XStd;
            obj.YStd = state.YStd;
            obj.XScores = state.XScores;
            obj.XWeights = state.XWeights;
            obj.YWeights = state.YWeights;
            obj.XLoadings = state.XLoadings;
            obj.YLoadings = state.YLoadings;
            obj.XRotations = state.XRotations;
            obj.ComponentCoefficients = state.ComponentCoefficients;
            obj.Coef = state.Coef;
            obj.Intercept = state.Intercept;
            obj.MaxStableComponents = state.MaxStableComponents;
            obj.NumResponses = state.NumTargets;
            obj.ExplainedXVarianceRatio = state.ExplainedXVarianceRatio;
            obj.ExplainedYVarianceRatio = state.ExplainedYVarianceRatio;
            obj.NumFeaturesOut = obj.NumComponents;
            obj.CovarianceFactor = [];
            if obj.StoreCovariance || obj.MissingX == "em"
                scaled = (double(X) - double(state.XMean)) ./ double(state.XStd);
                obj.CovarianceFactor = patworks.internal.covarianceFactor(scaled);
            end
        end

        function T = transformCore(obj, X)
            T = obj.scaledPredictorsCore(X) * obj.XRotations;
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Fit the model and retain its returned value first.');
            end
        end

        function method = missingMethod(obj, options, X)
            % MissingX of the prediction methods: as given, else "tsr" for
            % input with NaN and a model fitted with MissingX="em", else
            % "error". X is a matrix or a SpectralData.
            if isfield(options, 'MissingX')
                method = string(options.MissingX);
                return
            end
            method = "error";
            if obj.MissingX == "em"
                if isa(X, 'patworks.SpectralData')
                    X = X.X;
                end
                if isnumeric(X) && any(isnan(X), 'all')
                    method = "tsr";
                end
            end
        end
    end

    methods (Access = private)
        function Y = predictScaled(obj, X, count)
            % Predictions of centred, scaled complete rows X with COUNT
            % components: the arithmetic of predict, shared with
            % predictComponentCounts so the two cannot drift apart.
            coefficients = reshape(obj.ComponentCoefficients(count, :, :), ...
                obj.NumFeaturesIn, obj.NumResponses);
            Y = (X * coefficients) .* obj.YStd + obj.YMean;
        end

        function state = fitState(obj, X, y)
            if isnumeric(obj.Algorithm)
                state = patworks.regression.internal.fitIKPLS( ...
                    X, y, obj.NumComponents, obj.Scale, obj.Algorithm, obj.DType);
            else
                state = patworks.regression.internal.fitSIMPLS( ...
                    X, y, obj.NumComponents, obj.Scale, obj.Algorithm, obj.DType);
            end
        end

        function [filled, iterations, reason, change] = imputeCalibration(obj, X, y)
            % Iterative imputation with the PLS X model: alternate a fit of
            % the completed data and replacing the gaps by T*P' (in the
            % original units), until the imputed values stop changing.
            [n, p] = size(X);
            if obj.NumComponents >= min(n - 1, p)
                error('patworks:missing:TooManyComponents', ...
                    ['MissingX="em" needs fewer than min(samples-1, variables) = %d ' ...
                     'components; with %d the model reproduces the mean-filled ' ...
                     'data and cannot impute.'], min(n - 1, p), obj.NumComponents);
            end
            [filled, gaps] = patworks.internal.missingStart(X);
            previous = filled(gaps);
            reason = "maximum-iterations";
            iterations = 0;
            change = 0;
            for iteration = 1:obj.MaxIterations
                state = obj.fitState(filled, y);
                rebuilt = double(state.XScores * state.XLoadings.') .* double(state.XStd) ...
                    + double(state.XMean);
                current = rebuilt(gaps);
                change = norm(current - previous) / max(norm(current), realmin);
                filled(gaps) = current;
                previous = current;
                iterations = iteration;
                if change <= obj.Tolerance
                    reason = "relative-change";
                    break
                end
            end
        end

        function X = scaledPredictors(obj, X)
            X = obj.scaledPredictorsCore(obj.validateTransformInput(X));
        end

        function X = scaledPredictorsCore(obj, X)
            X = (cast(X, obj.DType) - obj.XMean) ./ obj.XStd;
        end

        function X = scaledMissingPredictors(obj, X)
            % Centre and scale predictors that may contain NaN (kept as NaN)
            X = patworks.preprocessing.internal.missingMatrix(X);
            obj.requireFitted();
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Expected %d variables, received %d.', obj.NumFeaturesIn, size(X, 2));
            end
            X = obj.scaledPredictorsCore(X);
        end

        function T = missingScoresPath(obj, X, method)
            % Scores of scaled rows; complete rows use the ordinary product
            % on a same-size zero-filled matrix, so they match exactly.
            incomplete = any(isnan(X), 2);
            filled = X;
            filled(isnan(filled)) = 0;
            T = filled * obj.XRotations;
            if any(incomplete)
                T(incomplete, :) = obj.missingLatent(X(incomplete, :), method, obj.NumComponents);
            end
        end

        function T = missingLatent(obj, X, method, count)
            % Scores of the COUNT-component submodel for scaled rows with NaN.
            % Components beyond MaxStableComponents have zero loadings and
            % get zero scores, as in the complete-data coefficient path.
            T = zeros(size(X, 1), count, 'like', X);
            stable = min(count, obj.MaxStableComponents);
            if stable < 1
                return
            end
            estimate = patworks.internal.missingScores(double(X), method, ...
                double(obj.XLoadings(:, 1:stable)), double(obj.XRotations(:, 1:stable)), ...
                obj.CovarianceFactor);
            T(:, 1:stable) = cast(estimate, 'like', X);
        end

        function [y, unknown] = scoreResponses(obj, y, rows)
            % Responses for Y scores; with MissingY="omit" NaN rows give NaN.
            unknown = false(rows, 1);
            if obj.MissingY == "omit" && isnumeric(y) && any(isnan(y), 'all')
                if isvector(y) && numel(y) == rows
                    y = y(:);
                end
                if size(y, 1) == rows
                    unknown = any(isnan(y), 2);
                    y(unknown, :) = 0;
                end
            end
            y = patworks.regression.internal.responseMatrix(y, rows, obj.NumResponses);
        end

        function scores = scoreMatrix(obj, scores)
            scores = patworks.internal.matrix(scores);
            if size(scores, 2) > obj.NumComponents
                error('patworks:regression:ScoreSize', ...
                    'A score matrix cannot exceed the fitted component count.');
            end
            scores = cast(scores, obj.DType);
        end
    end

    properties (Dependent)
        XScale
    end

    methods
        function value = get.XScale(obj)
            value = obj.XStd;
        end
    end
end

function [X, y, omitted, kept] = omitMissingResponses(X, y)
    % Drop calibration rows with a NaN in any response (MissingY="omit");
    % KEPT lists the rows of the input that remain.
    omitted = 0;
    kept = (1:size(X, 1)).';
    if isempty(y) || ~isnumeric(y)
        return
    end
    rows = size(X, 1);
    if isvector(y) && numel(y) == rows
        y = y(:);
    end
    if ~ismatrix(y) || size(y, 1) ~= rows
        return   % responseMatrix reports the size error
    end
    unknown = any(isnan(y), 2);
    omitted = nnz(unknown);
    if omitted == rows
        error('patworks:regression:TooFewSamples', ...
            'Every calibration row has a missing response (MissingY="omit").');
    end
    X = X(~unknown, :);
    y = y(~unknown, :);
    kept = find(~unknown);
end

function alg = parsePLSAlgorithm(value)
    if isnumeric(value) && isscalar(value) && isreal(value) && any(value == [1 2])
        alg = double(value);
        return
    end
    if (ischar(value) && isrow(value)) || (isstring(value) && isscalar(value))
        txt = lower(string(value));
        switch txt
            case "ikpls1"
                alg = 1;
                return
            case "ikpls2"
                alg = 2;
                return
            case {"simpls", "dspls"}
                alg = txt;
                return
        end
    end
    error('patworks:regression:InvalidAlgorithm', ...
        'Algorithm must be 1 ("ikpls1"), 2 ("ikpls2"), "simpls", or "dspls".');
end
