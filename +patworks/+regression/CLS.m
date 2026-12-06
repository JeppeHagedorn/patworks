classdef CLS
    %CLS - Mixture concentrations from pure-component spectra (classical least squares)
    %   OBJ = CLS(PureSpectra=S) treats the K-by-P rows of S as fixed pure
    %   spectra; FIT(OBJ,X) retains the library and [C,DETAIL] = PREDICT(OBJ,X)
    %   estimates the concentrations C in X = C*S + E. Without PureSpectra,
    %   FIT(OBJ,X,C) first estimates S from calibration spectra and known
    %   concentrations (indirect CLS). Use it when mixtures follow
    %   Beer-Lambert additivity and you know (or can calibrate) every
    %   component; use PACLS for unmodelled interferents and PLS otherwise.
    %
    %   Algorithm="iot" is iterative optimization technology (IOT): fractions
    %   that are nonnegative and sum to one, imposed during the fit. With
    %   PureSpectra it is calibration-free (direct IOT); fitted on a few blends
    %   of known composition it is the minimum-calibration (indirect) variant.
    %
    %   Options:
    %       Algorithm      - "cnnls" (default; nonnegative concentrations), "ls"
    %                        (unconstrained), "snnls" (nonnegative estimated
    %                        spectra), "nnls" (both), "stepwise", "stepwisennls"
    %                        (drop components that do not improve the fit), "iot"
    %       PureSpectra    - K-by-P fixed library ([] = estimate in fit)
    %       NonnegativeComponents - logical K-vector choosing which concentrations
    %                        are nonnegative (constrained algorithms only)
    %       EstimateScale  - "iot" only: also fit one multiplicative factor per
    %                        spectrum (pathlength, density, total intensity);
    %                        fractions are then b/sum(b) for the nonnegative
    %                        fit b of X = b*S (false)
    %       ConditionTolerance - "iot" only: smallest accepted ratio of smallest to
    %                        largest singular value of the closure-augmented
    %                        library (1e-10)
    %       StepwiseConfidence - F-test confidence for stepwise selection (0.95)
    %       Tolerance, MaxIterations - active-set solver tolerance (1e-10) and
    %                        iteration limit (500)
    %       NJobs          - parallel workers for many spectra ("auto")
    %
    %   Properties (after fit):
    %       Spectra        - K-by-P library used for prediction
    %       NumComponents  - K
    %       ConditionRatio - "iot": singular-value ratio checked against
    %                        ConditionTolerance (NaN otherwise)
    %       CalibrationConcentrations, Execution, IsFitted, NumFeaturesIn
    %
    %   Result of DIAGNOSTICS(OBJ,X,CREF) and the second output of PREDICT:
    %       Concentrations - N-by-K estimates (fractions for "iot")
    %       Scale          - N-by-1 fitted factor (ones unless EstimateScale)
    %       Reconstruction, Residuals, QResiduals - fitted spectra and residuals
    %       SelectedComponents, Execution, ConcentrationResiduals, Metrics
    %
    %   Notes:
    %       IOT closure does not remove a common multiplicative factor: a blend
    %       measured at 1.2 times the pathlength of the library gives biased
    %       fractions unless EstimateScale is true.
    %       Closure returns fractions even when a component is missing from the
    %       library; inspect QResiduals. A pseudo-component (a premix of fixed
    %       composition measured as one spectrum) is entered as one row.
    %       NNLS uses a native Lawson-Hanson (1974) / Bro-De Jong (1997) solver.
    %       Guide: docs/MODELS.md (calibration-free and minimal-calibration methods).
    %
    %   References:
    %       Muteki, K. et al. (2013). Mixture component prediction using
    %       iterative optimization technology (calibration-free/minimum
    %       approach). Industrial & Engineering Chemistry Research, 52(35),
    %       12258-12268.
    %
    %   Example:
    %       x = linspace(1000, 1600, 301);
    %       S = [exp(-((x-1150)/60).^2); exp(-((x-1300)/80).^2); exp(-((x-1450)/70).^2)];
    %       C = [0.2 0.5 0.3; 0.6 0.1 0.3];
    %       model = patworks.regression.CLS(Algorithm="iot", PureSpectra=S);
    %       model = model.fit(S);
    %       [fractions, detail] = model.predict(1.1*(C*S) + 1e-3*randn(2, 301));
    %       scaled = patworks.regression.CLS(Algorithm="iot", PureSpectra=S, EstimateScale=true);
    %       scaled = scaled.fit(S);
    %       [fixed, detailScaled] = scaled.predict(1.1*(C*S));
    %       disp([fractions; fixed]), disp(detailScaled.Scale.')
    %
    %   See also patworks.regression.PACLS, patworks.regression.bayesianCLS,
    %   patworks.decomposition.MCR, patworks.regression.MLR

    properties (SetAccess = private)
        Algorithm = "cnnls"
        PureSpectra = []
        NonnegativeComponents = []
        StepwiseConfidence = 0.95
        Tolerance = 1e-10
        MaxIterations = 500
        EstimateScale = false
        ConditionTolerance = 1e-10
        ConditionRatio = NaN
        NJobs = "auto"
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumComponents = 0
        Spectra = []
        Projection = []
        CalibrationConcentrations = []
        Execution = struct()
        FeatureSchema = []
    end

    methods
        function obj = CLS(options)
            arguments
                options.Algorithm {mustBeTextScalar,mustBeMember(options.Algorithm,["ls","snnls","cnnls","nnls","stepwise","stepwisennls","iot"])} = "cnnls"
                options.PureSpectra {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.NonnegativeComponents {mustBeA(options.NonnegativeComponents,'logical')} = false(0,1)
                options.StepwiseConfidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.StepwiseConfidence,0),mustBeLessThan(options.StepwiseConfidence,1)} = 0.95
                options.Tolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-10
                options.MaxIterations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 500
                options.EstimateScale (1,1) logical = false
                options.ConditionTolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative,mustBeLessThan(options.ConditionTolerance,1)} = 1e-10
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            if options.EstimateScale && string(options.Algorithm) ~= "iot"
                error('patworks:regression:ScaleNeedsClosure', ...
                    'EstimateScale applies to Algorithm="iot" only.');
            end
            obj.Algorithm = string(options.Algorithm);
            obj.PureSpectra = options.PureSpectra;
            obj.NonnegativeComponents = options.NonnegativeComponents;
            obj.StepwiseConfidence = double(options.StepwiseConfidence);
            obj.Tolerance = double(options.Tolerance);
            obj.MaxIterations = double(options.MaxIterations);
            obj.EstimateScale = options.EstimateScale;
            obj.ConditionTolerance = double(options.ConditionTolerance);
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, C, options)
            %FIT - Calibrate pure spectra or retain a fixed supplied library
            %   FITTED = FIT(OBJ,X,C) estimates spectra from concentrations.
            %   FITTED = FIT(OBJ,X) requires the PureSpectra constructor value.
            %   Metadata - struct with XAxis/XAxisUnits (checked again at predict for "iot").
            %
            %   See also predict, diagnostics
            arguments
                obj
                X
                C = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            if isempty(obj.PureSpectra)
                [X, C, options.Metadata] = patworks.internal.unwrapData(X, C, options.Metadata);
            else
                % A fixed library ignores responses stored in a SpectralData.
                [X, ~, options.Metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            end
            X = patworks.internal.matrix(X);
            obj.IsFitted = false;
            constrainedS = ismember(obj.Algorithm, ["snnls", "nnls"]);
            isIOT = obj.Algorithm == "iot";

            obj.FeatureSchema = [];
            if isIOT && patworks.internal.hasExplicitAxis(options.Metadata)
                obj.FeatureSchema = fit(patworks.io.FeatureSchema(), X, Metadata=options.Metadata);
            end

            if isempty(obj.PureSpectra)
                C = patworks.regression.internal.responseMatrix(C, size(X, 1), []);
                if isIOT && (any(C < 0, 'all') || any(abs(sum(C, 2) - 1) > 1e-8))
                    error('patworks:regression:MixtureFractions', ...
                        'Indirect IOT needs nonnegative component fractions summing to one on every row.');
                end
                if rank(C) < size(C, 2)
                    error('patworks:regression:RankDeficientConcentrations', ...
                        'Calibration concentrations must identify all component spectra.');
                end
                [S, spectralExecution] = patworks.regression.internal.mixtureBlock( ...
                    C, X, repmat(constrainedS, size(C, 2), 1), [], [], ...
                    obj.NJobs, obj.Tolerance, obj.MaxIterations);
            else
                if ~isempty(C)
                    error('patworks:regression:ConflictingCalibration', ...
                        'Use PureSpectra or calibration concentrations, not both.');
                end
                S = patworks.internal.matrix(obj.PureSpectra);
                if size(S, 2) ~= size(X, 2)
                    error('patworks:estimator:FeatureMismatch', ...
                        'Pure spectra must match the measured variable width.');
                end
                if constrainedS && any(S < 0, 'all')
                    error('patworks:regression:NegativeFixedSpectra', ...
                        'Fixed pure spectra violate requested spectrum nonnegativity.');
                end
                spectralExecution = struct('Method', "fixed", 'Backend', "supplied-spectra", 'Concurrency', 1);
            end

            obj.Spectra = S;
            obj.NumComponents = size(S, 1);
            if isIOT
                contrasts = S(2:end, :) - S(1, :);
                if ~isempty(contrasts) && rank(contrasts) < size(contrasts, 1)
                    error('patworks:regression:IndistinguishableMixtures', ...
                        'The spectral contrasts cannot distinguish all closed mixture fractions.');
                end
                obj.ConditionRatio = iotConditionRatio(S, obj.EstimateScale);
                if ~(obj.ConditionRatio > obj.ConditionTolerance)
                    error('patworks:regression:IndistinguishableMixtures', ...
                        ['The pure spectra are (nearly) dependent (singular-value ratio %.3g, ' ...
                        'limit %.3g); fractions are not identifiable. Merge or remove components.'], ...
                        obj.ConditionRatio, obj.ConditionTolerance);
                end
                obj.Projection = [];
            else
                [left, diagonal, right] = svd(S, 'econ');
                singular = diag(diagonal);
                numericalRank = nnz(singular > max(size(S)) * eps(max(singular)));
                if numericalRank < obj.NumComponents
                    error('patworks:regression:RankDeficientSpectra', ...
                        'Pure spectra must have independent component rows.');
                end
                k = obj.NumComponents;
                obj.Projection = (right(:, 1:k) ./ singular(1:k).') * left(:, 1:k).';
            end

            concentrationMask(obj);
            obj.NumFeaturesIn = size(X, 2);
            obj.NumFeaturesOut = obj.NumComponents;
            obj.IsFitted = true;

            data = obj.diagnostics(X, Metadata=options.Metadata);
            obj.CalibrationConcentrations = data.Concentrations;
            obj.Execution = struct('Spectra', spectralExecution, 'Concentrations', data.Execution);
        end

        function tf = usesResponses(obj)
            %usesResponses - True when fit needs concentrations (no fixed library)
            %   A Pipeline or crossValidate does not forward responses to a
            %   CLS with fixed PureSpectra.
            tf = isempty(obj.PureSpectra);
        end

        function [C, details] = predict(obj, X, options)
            %PREDICT - Estimate held-out concentrations with reference spectra
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, ~, metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            details = obj.diagnostics(X, Metadata=metadata);
            C = details.Concentrations;
        end

        function data = diagnostics(obj, X, C_ref, options)
            %DIAGNOSTICS - Return predicted concentrations, residual spectra, and optional metrics
            arguments
                obj
                X
                C_ref = []
                options.Metadata (1,1) struct = struct()
            end
            [X, C_ref, options.Metadata] = patworks.internal.unwrapData(X, C_ref, options.Metadata, obj.NumComponents);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the CLS model first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Spectral width must match calibration.');
            end
            if ~isempty(obj.FeatureSchema)
                X = obj.FeatureSchema.transform(X, Metadata=options.Metadata);
            end

            mask = concentrationMask(obj);
            scale = ones(size(X, 1), 1);
            if obj.Algorithm == "iot" && obj.EstimateScale
                % Nonnegative b in X = b*S, then closure by the common factor sum(b).
                [B, execution] = patworks.regression.internal.mixtureBlock( ...
                    obj.Spectra.', X.', mask, [], [], ...
                    obj.NJobs, obj.Tolerance, obj.MaxIterations);
                B = B.';
                scale = sum(B, 2);
                C = B ./ scale;
                unscaled = ~(scale > 0);
                C(unscaled, :) = NaN;
                if any(unscaled)
                    warning('patworks:regression:ZeroScale', ...
                        ['%d spectra have no positive fit to the library (fitted ' ...
                         'scale 0); their fractions are NaN.'], nnz(unscaled));
                end
                selected = B > 0;
            elseif obj.Algorithm == "iot"
                origin = obj.Spectra(1, :);
                [fractions, execution] = patworks.regression.internal.mixtureBlock( ...
                    (obj.Spectra - origin).', (X - origin).', mask, [], 1, ...
                    obj.NJobs, obj.Tolerance, obj.MaxIterations);
                C = fractions.';
                selected = C > 0;
            elseif ismember(obj.Algorithm, ["stepwise", "stepwisennls"])
                [C, selected, execution] = patworks.regression.internal.mixtureStepwise( ...
                    obj.Spectra, X, mask, obj.StepwiseConfidence, ...
                    obj.NJobs, obj.Tolerance, obj.MaxIterations);
            elseif ~any(mask)
                C = X * obj.Projection;
                selected = true(size(C));
                execution = patworks.internal.parallelPlan(1, NJobs=1, ...
                    TaskName="CLS projection with fitted factors");
                execution.NJobsRequested = obj.NJobs;
                execution.Backend = "cached-svd-blas";
                execution.Reason = "calibrated-spectral-projector";
            else
                [C, execution] = patworks.regression.internal.mixtureBlock( ...
                    obj.Spectra.', X.', mask, [], [], ...
                    obj.NJobs, obj.Tolerance, obj.MaxIterations);
                C = C.';
                selected = true(size(C));
            end

            if obj.EstimateScale
                reconstruction = B * obj.Spectra;
            else
                reconstruction = C * obj.Spectra;
            end
            residual = X - reconstruction;
            data = struct('Concentrations', C, 'Scale', scale, 'Reconstruction', reconstruction, ...
                'Residuals', residual, 'QResiduals', sum(residual.^2, 2), ...
                'SelectedComponents', selected, 'Execution', execution, ...
                'Algorithm', obj.Algorithm, 'ConcentrationResiduals', [], 'Metrics', []);
            if ~isempty(C_ref)
                C_ref = patworks.regression.internal.responseMatrix(C_ref, size(C, 1), size(C, 2));
                data.ConcentrationResiduals = C_ref - C;
                valid = all(isfinite(C), 2);   % zero-scale rows have NaN fractions
                if any(valid)
                    data.Metrics = patworks.regression.internal.predictionMetrics( ...
                        C_ref(valid, :), C(valid, :));
                end
            end
        end

        function Xhat = reconstruct(obj, X, options)
            %RECONSTRUCT - Reconstruct samples with the fixed spectral library
            arguments
                obj
                X
                options.Metadata (1,1) struct = struct()
            end
            data = obj.diagnostics(X, Metadata=options.Metadata);
            Xhat = data.Reconstruction;
        end

        function value = score(obj, X, C, options)
            %SCORE - Calculate predictive concentration R-squared
            %   SampleWeights - optional per-sample weights.
            arguments
                obj
                X
                C = []
                options.SampleWeights = []
                options.Metadata (1,1) struct = struct()
            end
            [X, C, metadata] = patworks.internal.unwrapData(X, C, options.Metadata, obj.NumComponents);
            if isempty(C)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            value = patworks.metrics.r2(C, obj.predict(X, Metadata=metadata), ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
        end
    end
end

function mask = concentrationMask(obj)
    enabled = ismember(obj.Algorithm, ["cnnls", "nnls", "stepwisennls", "iot"]);
    mask = repmat(enabled, obj.NumComponents, 1);
    if ~isempty(obj.NonnegativeComponents)
        supplied = obj.NonnegativeComponents;
        if ~isvector(supplied) || numel(supplied) ~= obj.NumComponents
            error('patworks:regression:ConstraintSize', ...
                'NonnegativeComponents must match component count.');
        end
        if ~enabled
            error('patworks:regression:InactiveConstraint', ...
                'Component masks require a concentration-constrained algorithm.');
        end
        if obj.Algorithm == "iot" && ~all(supplied)
            error('patworks:regression:MixtureFractions', ...
                'IOT requires nonnegativity for every component.');
        end
        mask = supplied(:);
    end
end

function ratio = iotConditionRatio(S, estimateScale)
    % Closed fractions are identifiable when the rows of S are affinely
    % independent, i.e. when [S, sqrt(lambda)*1] has full row rank (a
    % combination with zero sum and zero spectrum would be invisible).
    % lambda = trace(S*S')/K keeps both blocks in the same units. With a
    % free scale the rows themselves must be linearly independent.
    k = size(S, 1);
    A = S;
    if ~estimateScale
        A = [S, sqrt(sum(S.^2, 'all') / k) * ones(k, 1)];
    end
    singular = svd(A);
    ratio = 0;
    if numel(singular) == k && singular(1) > 0
        ratio = singular(end) / singular(1);
    end
end
