classdef PACLS
    %PACLS - Classical least squares that also fits interferent and drift shapes
    %   OBJ = PACLS(Augmentation=P) is classical least squares (CLS) whose
    %   pure-component spectra are augmented, at prediction, with extra
    %   spectral shapes P (rows): interferents, drift, instrument changes.
    %   Those shapes get their own coefficients, so variation the
    %   calibration did not model does not bias the analyte estimates
    %   (prediction-augmented CLS). FITTED = FIT(OBJ,X,C) estimates the pure
    %   spectra K = C\X from calibration spectra X and concentrations C;
    %   with PureSpectra=K the library is fixed. [C,DETAIL] = PREDICT(FITTED,X)
    %   returns the analyte concentrations. Use it when a CLS model meets an
    %   interferent, drift or new instrument whose spectral shape you can
    %   measure or estimate; use CLS(Algorithm="iot") for closed fractions and PLS when
    %   reference values cover the variation.
    %
    %   Options:
    %       Augmentation      - M-by-P interferent/drift shapes added at
    %                           prediction ([] = none). For repeat scans R of one
    %                           sample over time, pass R - mean(R,1).
    %       NumAugmentationComponents - keep only the leading right singular
    %                           vectors of Augmentation ([] = use its rows as given)
    %       NumResidualComponents - add the leading right singular vectors of
    %                           the calibration residual spectra (0). Residuals
    %                           are X - C*K with known C, otherwise the part of X
    %                           outside the span of K and Augmentation. Without C
    %                           these shapes are orthogonal to K, so they cannot
    %                           remove the part of an interferent that overlaps
    %                           the pure spectra (it is confounded with them);
    %                           give C, or supply the interferent in Augmentation.
    %                           Without C the concentrations equal CLS (fit warns
    %                           ResidualShapesNoEffect): the option then only
    %                           changes AugmentationScores and Residuals.
    %       PureSpectra       - fixed K-by-P library ([] = estimate from X and C)
    %       ConditionTolerance - smallest accepted ratio of the smallest to the
    %                           largest singular value of the augmented library (1e-8)
    %
    %   PREDICT and DIAGNOSTICS also take Augmentation=Q: shapes known only at
    %   prediction time, appended to the fitted ones for that call.
    %
    %   Properties (after fit):
    %       Spectra             - K-by-P pure-component spectra
    %       SuppliedAugmentation - shapes from Augmentation (after reduction)
    %       ResidualShapes      - shapes from the calibration residuals
    %       AugmentationSpectra - all added shapes, [SuppliedAugmentation; ResidualShapes]
    %       Projection          - P-by-(K+M) least-squares projector
    %       ResidualSingularValues - singular values of the calibration residuals
    %       ConditionRatio      - singular-value ratio of the augmented library
    %       NumComponents, IsFitted, NumFeaturesIn, NumFeaturesOut
    %
    %   Result of DIAGNOSTICS(FITTED,X,CREF):
    %       Concentrations      - N-by-K analyte estimates
    %       AugmentationScores  - N-by-M coefficients of the added shapes
    %       Reconstruction, Residuals, QResiduals - fit of the augmented model
    %       ConcentrationResiduals, Metrics - when CREF is given
    %
    %   Method. With K (K-by-P) the pure spectra and A (M-by-P) the added
    %   shapes, every spectrum x is fitted as x = [c a]*[K; A] + e by least
    %   squares, [c a] = x*pinv([K; A]), computed from the SVD of [K; A]; c
    %   is reported, a is the interferent/drift part. With no added shapes
    %   the result is exactly CLS(Algorithm="ls"). The calibration-residual
    %   shapes are a PATworks convenience for estimating unknown shapes; when
    %   residual structure is correlated with the analytes it can absorb
    %   analyte signal, so check it on independent test samples.
    %
    %   Notes:
    %       Each added shape must be distinguishable from the pure spectra; an
    %       interferent shaped like an analyte raises IllConditionedSpectra.
    %       Fit residual shapes inside each calibration fold.
    %       Guide: docs/MODELS.md (calibration-free and minimal-calibration methods).
    %
    %   Reference:
    %       Haaland, D. M. and Melgaard, D. K. (2000). New prediction-augmented
    %       classical least-squares (PACLS) methods: application to unmodeled
    %       interferents. Applied Spectroscopy, 54(9), 1303-1312.
    %
    %   Example:
    %       x = linspace(1000, 1600, 301);
    %       K = [exp(-((x-1150)/60).^2); exp(-((x-1400)/80).^2)];
    %       q = exp(-((x-1250)/50).^2);
    %       C = [0.3 0.7; 0.6 0.4; 0.5 0.5];
    %       X = C*K + [0.2; 0.5; 0.1]*q;
    %       cls = patworks.regression.PACLS(PureSpectra=K);
    %       cls = cls.fit();
    %       pacls = patworks.regression.PACLS(PureSpectra=K, Augmentation=q);
    %       pacls = pacls.fit();
    %       disp([cls.predict(X) pacls.predict(X)])   % CLS is biased; PACLS returns C
    %
    %   See also patworks.regression.CLS, patworks.regression.bayesianCLS,
    %   patworks.detection.fitNetAnalyteSignal

    properties (SetAccess = private)
        PureSpectra = []
        Augmentation = []
        NumAugmentationComponents = []
        NumResidualComponents = 0
        ConditionTolerance = 1e-8
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumComponents = 0
        Spectra = []
        SuppliedAugmentation = []
        ResidualShapes = []
        AugmentationSpectra = []
        Projection = []
        ResidualSingularValues = []
        ConditionRatio = NaN
    end

    methods
        function obj = PACLS(options)
            arguments
                options.PureSpectra {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Augmentation {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.NumAugmentationComponents {mustBeNumeric, mustBeInteger, mustBePositive} = []
                options.NumResidualComponents (1,1) {mustBeNumeric, mustBeInteger, mustBeNonnegative} = 0
                options.ConditionTolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThan(options.ConditionTolerance, 1)} = 1e-8
            end
            if ~isempty(options.NumAugmentationComponents) && ~isscalar(options.NumAugmentationComponents)
                error('patworks:regression:ConstraintSize', 'NumAugmentationComponents must be a scalar.');
            end
            obj.PureSpectra = options.PureSpectra;
            obj.Augmentation = options.Augmentation;
            obj.NumAugmentationComponents = double(options.NumAugmentationComponents);
            obj.NumResidualComponents = double(options.NumResidualComponents);
            obj.ConditionTolerance = double(options.ConditionTolerance);
        end

        function obj = fit(obj, X, C, options)
            %FIT - Estimate or store the pure spectra and the augmentation shapes
            %   FITTED = FIT(OBJ,X,C) estimates K = C\X. With PureSpectra,
            %   FIT(OBJ) or FIT(OBJ,X) (X only for residual shapes and width),
            %   and FIT(OBJ,X,C) uses X - C*K as residuals.
            %   Metadata - accepted for pipeline compatibility.
            %
            %   See also predict, diagnostics
            arguments
                obj
                X = []
                C = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj.IsFitted = false;
            residual = [];
            if isempty(obj.PureSpectra)
                if isempty(X)
                    error('patworks:regression:MissingCalibration', ...
                        'Supply PureSpectra or calibration spectra with concentrations.');
                end
                [X, C] = patworks.internal.unwrapData(X, C, options.Metadata);
                X = patworks.internal.matrix(X);
                if isempty(C)
                    error('patworks:regression:MissingCalibration', ...
                        'Supply PureSpectra or calibration spectra with concentrations.');
                end
                C = patworks.regression.internal.responseMatrix(C, size(X, 1), []);
                if rank(C) < size(C, 2)
                    error('patworks:regression:RankDeficientConcentrations', ...
                        'Calibration concentrations must identify all component spectra.');
                end
                K = patworks.regression.internal.linearSolve(C, X);
                residual = X - C * K;
            else
                % A fixed library ignores responses stored in a SpectralData.
                [X, ~] = patworks.internal.unwrapData(X, [], options.Metadata);
                K = patworks.internal.matrix(obj.PureSpectra);
                if ~isempty(X)
                    X = patworks.internal.matrix(X);
                    if size(X, 2) ~= size(K, 2)
                        error('patworks:estimator:FeatureMismatch', ...
                            'Pure spectra must match the measured variable width.');
                    end
                    if ~isempty(C)
                        C = patworks.regression.internal.responseMatrix(C, size(X, 1), size(K, 1));
                        residual = X - C * K;
                    end
                elseif ~isempty(C)
                    error('patworks:regression:ConflictingCalibration', ...
                        'Concentrations need calibration spectra X.');
                end
            end
            p = size(K, 2);

            P = zeros(0, p);
            if ~isempty(obj.Augmentation)
                P = shapes(obj.Augmentation, p);
                if ~isempty(obj.NumAugmentationComponents)
                    [~, sv, V] = svd(P, 'econ');
                    sv = diag(sv);
                    available = nnz(sv > max(size(P)) * eps(max(sv)));
                    if obj.NumAugmentationComponents > available
                        error('patworks:regression:TooManyComponents', ...
                            'Augmentation has only %d independent shapes.', available);
                    end
                    P = V(:, 1:obj.NumAugmentationComponents).';
                end
            end

            Q = zeros(0, p);
            obj.ResidualSingularValues = zeros(0, 1);
            r = obj.NumResidualComponents;
            if r > 0
                if isempty(X)
                    error('patworks:regression:MissingCalibration', ...
                        'NumResidualComponents needs calibration spectra X.');
                end
                if isempty(residual)
                    warning('patworks:regression:ResidualShapesNoEffect', ...
                        ['Without calibration concentrations the residual shapes are ' ...
                         'orthogonal to the pure spectra, so NumResidualComponents=%d ' ...
                         'leaves the concentrations equal to CLS (it changes only ' ...
                         'AugmentationScores and Residuals). To correct an interferent, ' ...
                         'call fit(model, X, C) with known concentrations or supply its ' ...
                         'shape in Augmentation.'], r);
                    basis = orth([K; P].');
                    residual = X - (X * basis) * basis.';
                elseif ~isempty(P)
                    basis = orth(P.');
                    residual = residual - (residual * basis) * basis.';
                end
                [~, sv, V] = svd(residual, 'econ');
                sv = diag(sv);
                obj.ResidualSingularValues = sv;
                available = 0;
                if ~isempty(sv) && sv(1) > 0
                    available = nnz(sv > max(size(residual)) * eps(sv(1)));
                end
                if r > available
                    error('patworks:regression:TooManyComponents', ...
                        'The calibration residuals have only %d independent shapes.', available);
                end
                Q = V(:, 1:r).';
            end

            obj.Spectra = K;
            obj.NumComponents = size(K, 1);
            obj.SuppliedAugmentation = P;
            obj.ResidualShapes = Q;
            obj.AugmentationSpectra = [P; Q];
            [obj.Projection, obj.ConditionRatio] = projector([K; P; Q], obj.ConditionTolerance);
            obj.NumFeaturesIn = p;
            obj.NumFeaturesOut = obj.NumComponents;
            obj.IsFitted = true;
        end

        function tf = usesResponses(obj)
            %usesResponses - True when fit needs concentrations (no fixed library)
            %   A Pipeline or crossValidate does not forward responses to a
            %   PACLS with fixed PureSpectra; call FIT(OBJ,X,C) directly to
            %   build residual shapes from known concentrations.
            tf = isempty(obj.PureSpectra);
        end

        function [C, details] = predict(obj, X, options)
            %PREDICT - Estimate analyte concentrations with the augmented library
            %   [C,DETAIL] = PREDICT(FITTED,X,Augmentation=Q) appends shapes Q
            %   for this call. Metadata - accepted for pipeline compatibility.
            arguments
                obj
                X
                options.Augmentation {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, ~, metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            details = obj.diagnostics(X, [], Augmentation=options.Augmentation, ...
                Metadata=metadata);
            C = details.Concentrations;
        end

        function data = diagnostics(obj, X, C_ref, options)
            %DIAGNOSTICS - Concentrations, shape scores, residuals and optional metrics
            %   DATA = DIAGNOSTICS(FITTED,X,CREF,Augmentation=Q)
            arguments
                obj
                X
                C_ref = []
                options.Augmentation {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Metadata (1,1) struct = struct()
            end
            [X, C_ref] = patworks.internal.unwrapData(X, C_ref, options.Metadata, obj.NumComponents);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the PACLS model first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Spectral width must match calibration.');
            end
            library = [obj.Spectra; obj.AugmentationSpectra];
            projection = obj.Projection;
            if ~isempty(options.Augmentation)
                library = [library; shapes(options.Augmentation, obj.NumFeaturesIn)];
                projection = projector(library, obj.ConditionTolerance);
            end
            k = obj.NumComponents;
            coefficients = X * projection;
            reconstruction = coefficients * library;
            residual = X - reconstruction;
            C = coefficients(:, 1:k);
            data = struct('Concentrations', C, ...
                'AugmentationScores', coefficients(:, k+1:end), ...
                'Reconstruction', reconstruction, 'Residuals', residual, ...
                'QResiduals', sum(residual.^2, 2), ...
                'ConcentrationResiduals', [], 'Metrics', []);
            if ~isempty(C_ref)
                C_ref = patworks.regression.internal.responseMatrix(C_ref, size(C, 1), k);
                data.ConcentrationResiduals = C_ref - C;
                data.Metrics = patworks.regression.internal.predictionMetrics(C_ref, C);
            end
        end

        function value = score(obj, X, C, options)
            %SCORE - Coefficient of determination of the predicted concentrations
            %   SampleWeights - optional per-sample weights; Metadata as in predict.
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

function P = shapes(P, p)
    P = patworks.internal.matrix(P);
    if isvector(P) && numel(P) == p
        P = reshape(P, 1, []);
    end
    if size(P, 2) ~= p
        error('patworks:estimator:FeatureMismatch', 'Augmentation shapes must match the spectral width.');
    end
end

function [projection, ratio] = projector(library, limit)
    % Same SVD projector as CLS(Algorithm="ls"), with a conditioning check.
    [left, diagonal, right] = svd(library, 'econ');
    singular = diag(diagonal);
    rows = size(library, 1);
    ratio = 0;
    if numel(singular) == rows && singular(1) > 0
        ratio = singular(end) / singular(1);
    end
    if ~(ratio > limit) || ratio <= max(size(library)) * eps
        error('patworks:regression:IllConditionedSpectra', ...
            ['The pure spectra and augmentation shapes are (nearly) linearly dependent ' ...
            '(singular-value ratio %.3g, limit %.3g).'], ratio, limit);
    end
    projection = (right ./ singular.') * left.';
end
