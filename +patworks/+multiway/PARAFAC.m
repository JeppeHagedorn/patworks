classdef PARAFAC
    %PARAFAC - Split a three-way array into components with one profile per mode
    %   OBJ = patworks.multiway.PARAFAC(NumComponents=R,SampleMode=M) creates
    %   an unfitted model; FITTED = fit(OBJ,X) decomposes the array X (for
    %   example samples x emission x excitation) into R components, each the
    %   product of one profile per mode (PARAFAC/CP, fitted by alternating
    %   least squares). For fluorescence landscapes each component can be
    %   read as one fluorophore: its emission and excitation spectra and its
    %   amount in every sample. transform(FITTED,XNEW) gives the amounts in
    %   new samples. Use it when the data are close to trilinear (EEM
    %   fluorescence, chromatography with spectral detection); use Tucker
    %   when modes interact, MultiwayPCA for a plain unfolded PCA, and NPLS
    %   to predict a response.
    %
    %   Options:
    %       NumComponents  - number of components R (2); at most the
    %                        smallest mode size (and fewer than samples
    %                        when centring)
    %       SampleMode     - which dimension of X holds the samples (1)
    %       Center         - subtract the mean sample (false)
    %       Initialization - "svd" (default; deterministic) or "random"
    %       Seed           - seed of the random start (2300)
    %       MaxIterations  - ALS iterations (200)
    %       Tolerance      - relative change of the fit to stop (1e-8)
    %
    %   Properties (after fit):
    %       Factors          - one matrix per mode, size(X,mode)-by-R; the
    %                          sample-mode factor holds the scores
    %       TrainingScores   - samples-by-R scores (amounts)
    %       Mean             - mean sample, unfolded (zeros if Center=false)
    %       Converged, TerminationReason, NumIterations, ObjectiveHistory
    %       ModeSizes, FeatureBasis
    %
    %   Methods: transform (scores of new samples; every non-sample mode
    %   must keep its size), inverseTransform (array from scores),
    %   reconstruct, diagnostics(X) (QResiduals per sample,
    %   RelativeReconstructionError).
    %
    %   Notes:
    %       SampleMode defaults to 1 (samples first, as in the bundled
    %       dorrit study); pass SampleMode=3 for the default up to 0.18.
    %       Components are only defined up to scale, sign and order. Here
    %       each non-sample profile has unit length with its largest entry
    %       positive, the scale goes into the scores, and components are
    %       sorted by score size; a profile can still come out mirrored in
    %       two modes.
    %       Center=false (the default) keeps the profiles readable as
    %       spectra (centred profiles mix compounds); pass Center=true, the
    %       default up to 0.18, to model deviations from the mean sample.
    %       Tucker and NPLS keep Center=true: they model variation about the
    %       mean (Bro and Smilde 2003).
    %       No nonnegativity is imposed.
    %       Rayleigh scatter is not trilinear; remove it before fitting.
    %       Guide: docs/MODELS.md (multiway).
    %
    %   Example:
    %       s = patworks.datasets.loadStudy("dorrit");
    %       model = patworks.multiway.PARAFAC(NumComponents=4, SampleMode=s.SampleMode);
    %       model = fit(model, s.Tensor);
    %       patworks.plot.multiwayLoadings(model, Mode=2, Axis=s.Axes{2}, AxisLabel="Emission (nm)");
    %
    %   See also patworks.multiway.Tucker, patworks.multiway.NPLS,
    %   patworks.multiway.MultiwayPCA, patworks.plot.multiwayLoadings

    properties (SetAccess = private)
        NumComponents = 2
        SampleMode = 1
        Center = false
        Initialization = "svd"
        Seed = 2300
        MaxIterations = 200
        Tolerance = 1e-8
        IsFitted = false
        ModeSizes = []
        Mean = []
        Factors = {}
        FeatureBasis = []
        TrainingScores = []
        ObjectiveHistory = []
        NumIterations = 0
        Converged = false
        TerminationReason = "not-fitted"
    end

    properties (Access = private)
        Projection = []
    end

    methods
        function obj = PARAFAC(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.SampleMode (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
                options.Center (1,1) {mustBeA(options.Center, 'logical')} = false
                options.Initialization {mustBeTextScalar, mustBeMember(options.Initialization, ["svd", "random"])} = "svd"
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 200
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-8
            end
            obj.NumComponents = double(options.NumComponents);
            obj.SampleMode = double(options.SampleMode);
            obj.Center = options.Center;
            obj.Initialization = string(options.Initialization);
            obj.Seed = double(options.Seed);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
        end

        function obj = fit(obj, X)
            %FIT - Fit new CP mode factors using only the supplied tensor
            [X, sizes, matrix, average] = patworks.multiway.internal.TensorOps.fitData( ...
                X, obj.SampleMode, obj.Center);
            count = numel(sizes);
            rank = double(obj.NumComponents);
            if rank > min(sizes) || (obj.Center && rank >= sizes(obj.SampleMode))
                error('patworks:multiway:Ranks', ...
                    'CP rank exceeds this implementation''s fitted mode limits.');
            end

            factors = cell(1, count);
            unfoldedModes = cell(1, count);
            remainingModes = cell(1, count);
            gramFactors = cell(1, count);
            stream = RandStream('mt19937ar', 'Seed', double(obj.Seed));
            for mode = 1:count
                unfoldedModes{mode} = patworks.multiway.internal.TensorOps.unfold(X, mode, count);
                remainingModes{mode} = setdiff(1:count, mode, 'stable');
                if obj.Initialization == "svd"
                    [left, ~, ~] = svd(unfoldedModes{mode}, 'econ');
                    factors{mode} = left(:, 1:rank);
                else
                    factors{mode} = randn(stream, sizes(mode), rank);
                end
                gramFactors{mode} = factors{mode}.' * factors{mode};
            end

            others = remainingModes{obj.SampleMode};
            order = [others, obj.SampleMode];
            basis = patworks.multiway.internal.TensorOps.khatriRao(factors, others);
            normXSq = sum(matrix.^2, 'all');
            history = zeros(obj.MaxIterations + 1, 1);
            history(1) = sum((matrix - factors{obj.SampleMode} * basis.').^2, 'all');
            converged = false;
            iterations = 0;

            for iteration = 1:obj.MaxIterations
                mttkrpSample = [];
                gramSample = [];
                for mode = order
                    rem = remainingModes{mode};
                    basis = patworks.multiway.internal.TensorOps.khatriRao(factors, rem);
                    gram = gramFactors{rem(1)};
                    for rIdx = 2:numel(rem)
                        gram = gram .* gramFactors{rem(rIdx)};
                    end
                    mttkrp = unfoldedModes{mode} * basis;
                    if rcond(gram) > 1e-12
                        factors{mode} = mttkrp / gram;
                    else
                        factors{mode} = unfoldedModes{mode} * pinv(basis.');
                    end
                    gramFactors{mode} = factors{mode}.' * factors{mode};
                    if mode == obj.SampleMode
                        mttkrpSample = mttkrp;
                        gramSample = gram;
                    end
                end

                % Fast trace identity avoids allocating full sample-by-feature residual matrix
                objective = normXSq ...
                    - 2 * sum(factors{obj.SampleMode} .* mttkrpSample, 'all') ...
                    + sum(gramFactors{obj.SampleMode} .* gramSample, 'all');
                if objective <= 1e-7 * normXSq || ~isfinite(objective)
                    objective = sum((matrix - factors{obj.SampleMode} * basis.').^2, 'all');
                end
                if ~isfinite(objective)
                    error('patworks:multiway:TensorNumerics', 'CP iterations produced nonfinite factors.');
                end

                history(iteration + 1) = objective;
                iterations = iteration;
                change = abs(history(iteration) - objective) / max(history(iteration), eps * normXSq);
                if iteration > 1 && change <= obj.Tolerance
                    converged = true;
                    break
                end
            end

            factors = canonicalFactors(factors, obj.SampleMode);
            basis = patworks.multiway.internal.TensorOps.khatriRao(factors, others);
            projection = patworks.multiway.internal.TensorOps.projection(basis);
            scores = matrix * projection;
            factors{obj.SampleMode} = scores;
            history = history(1:iterations + 1);
            history(end) = sum((matrix - scores * basis.').^2, 'all');

            obj.ModeSizes = sizes;
            obj.Mean = average;
            obj.Factors = factors;
            obj.FeatureBasis = basis;
            obj.Projection = projection;
            obj.TrainingScores = scores;
            obj.ObjectiveHistory = history;
            obj.NumIterations = iterations;
            obj.Converged = converged;
            if converged
                obj.TerminationReason = "relative-objective-change";
            else
                obj.TerminationReason = "maximum-iterations";
            end
            obj.IsFitted = true;
        end

        function scores = transform(obj, X)
            %TRANSFORM - Project complete new samples onto fitted patterns
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted);
            [~, matrix] = patworks.multiway.internal.TensorOps.newData( ...
                X, obj.ModeSizes, obj.SampleMode);
            scores = (matrix - obj.Mean) * obj.Projection;
        end

        function X = inverseTransform(obj, scores)
            %inverseTransform - Restore complete batches from sample scores
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted);
            scores = patworks.multiway.internal.TensorOps.validateScores(scores, obj.NumComponents);
            X = patworks.multiway.internal.TensorOps.fold( ...
                scores * obj.FeatureBasis.' + obj.Mean, obj.ModeSizes, obj.SampleMode);
        end

        function X = reconstruct(obj, input)
            %RECONSTRUCT - Return reconstructions for training or new samples
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted);
            if nargin == 1
                X = obj.inverseTransform(obj.TrainingScores);
            else
                X = obj.inverseTransform(obj.transform(input));
            end
        end

        function data = diagnostics(obj, X)
            %DIAGNOSTICS - Report predicted scores, tensor fit and sample Q
            scores = obj.transform(X);
            fitted = obj.inverseTransform(scores);
            data = patworks.multiway.internal.TensorOps.diagnostics( ...
                X, fitted, scores, obj.SampleMode, numel(obj.ModeSizes));
            data.Converged = obj.Converged;
            data.TerminationReason = obj.TerminationReason;
        end
    end
end

function factors = canonicalFactors(factors, sampleMode)
    rank = size(factors{sampleMode}, 2);
    for mode = setdiff(1:numel(factors), sampleMode, 'stable')
        for component = 1:rank
            magnitude = norm(factors{mode}(:, component));
            if magnitude == 0 || ~isfinite(magnitude)
                error('patworks:multiway:DegenerateTensor', 'A requested CP component collapsed.');
            end
            factors{mode}(:, component) = factors{mode}(:, component) / magnitude;
            factors{sampleMode}(:, component) = factors{sampleMode}(:, component) * magnitude;
            [~, pivot] = max(abs(factors{mode}(:, component)));
            if factors{mode}(pivot, component) < 0
                factors{mode}(:, component) = -factors{mode}(:, component);
                factors{sampleMode}(:, component) = -factors{sampleMode}(:, component);
            end
        end
    end
    [~, order] = sort(vecnorm(factors{sampleMode}), 'descend');
    for mode = 1:numel(factors)
        factors{mode} = factors{mode}(:, order);
    end
end
