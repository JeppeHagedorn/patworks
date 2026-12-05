classdef CLS
    %CLS - Fit native classical least squares mixture concentrations
    %   OBJ = CLS(PureSpectra=S) treats K-by-P rows of S as fixed pure
    %   spectra; FIT(OBJ,X) retains the library and PREDICT estimates C in
    %   X = C*S + E. Without PureSpectra, FIT(OBJ,X,C) estimates S from C.
    %
    %   OBJ = CLS(Algorithm=A) selects "ls", "snnls", "cnnls", "nnls",
    %   "stepwise", "stepwisennls", or "iot" (closed nonnegative fractions).
    %   NNLS uses a native Lawson-Hanson (1974) / Bro-De Jong (1997) solver.
    %
    %   See also patworks.decomposition.MCR, patworks.regression.MLR

    properties (SetAccess = private)
        Algorithm = "cnnls"
        PureSpectra = []
        NonnegativeComponents = []
        StepwiseConfidence = 0.95
        Tolerance = 1e-10
        MaxIterations = 500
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
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.Algorithm = string(options.Algorithm);
            obj.PureSpectra = options.PureSpectra;
            obj.NonnegativeComponents = options.NonnegativeComponents;
            obj.StepwiseConfidence = double(options.StepwiseConfidence);
            obj.Tolerance = double(options.Tolerance);
            obj.MaxIterations = double(options.MaxIterations);
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, C, options)
            %FIT - Calibrate pure spectra or retain a fixed supplied library
            %   FITTED = FIT(OBJ,X,C) estimates spectra from concentrations.
            %   FITTED = FIT(OBJ,X) requires the PureSpectra constructor value.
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
            if isIOT && any(isfield(options.Metadata, {'XAxis', 'FeatureNames'}))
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
                    error('patworks:FeatureMismatch', ...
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
            [X, C_ref, options.Metadata] = patworks.internal.unwrapData(X, C_ref, options.Metadata);
            if ~obj.IsFitted
                error('patworks:NotFitted', 'Fit the CLS model first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:FeatureMismatch', 'Spectral width must match calibration.');
            end
            if ~isempty(obj.FeatureSchema)
                X = obj.FeatureSchema.transform(X, Metadata=options.Metadata);
            end

            mask = concentrationMask(obj);
            if obj.Algorithm == "iot"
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

            reconstruction = C * obj.Spectra;
            residual = X - reconstruction;
            data = struct('Concentrations', C, 'Reconstruction', reconstruction, ...
                'Residuals', residual, 'QResiduals', sum(residual.^2, 2), ...
                'SelectedComponents', selected, 'Execution', execution, ...
                'Algorithm', obj.Algorithm, 'ConcentrationResiduals', [], 'Metrics', []);
            if ~isempty(C_ref)
                C_ref = patworks.regression.internal.responseMatrix(C_ref, size(C, 1), size(C, 2));
                data.ConcentrationResiduals = C_ref - C;
                data.Metrics = patworks.regression.internal.predictionMetrics(C_ref, C);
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
            arguments
                obj
                X
                C = []
                options.SampleWeights = []
                options.Metadata (1,1) struct = struct()
            end
            [X, C, metadata] = patworks.internal.unwrapData(X, C, options.Metadata);
            if isempty(C)
                error('patworks:MissingResponses', 'Supply responses Y (or a SpectralData with responses).');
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
