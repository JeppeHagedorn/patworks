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
    %       MissingX       - missing cells (NaN) in the fitted array:
    %                        "error" (default; as before) or "em" (impute
    %                        them inside the ALS iterations, see below)
    %
    %   Properties (after fit):
    %       Factors          - one matrix per mode, size(X,mode)-by-R; the
    %                          sample-mode factor holds the scores
    %       TrainingScores   - samples-by-R scores (amounts)
    %       Mean             - mean sample, unfolded (zeros if Center=false)
    %       Converged, TerminationReason, NumIterations, ObjectiveHistory
    %       ModeSizes, FeatureBasis
    %       NumMissing, MissingFraction - count and share of NaN cells
    %       MissingIndices, ImputedValues - linear indices of those cells in
    %                          the fitted array and their imputed values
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
    %       Missing values (MissingX="em"): every ALS iteration fits the
    %       completed array and replaces the missing cells by the model
    %       (single imputation; Tomasi and Bro 2005). Missing cells start at
    %       the mean of their variable over the samples (the mean of all
    %       observed cells when a variable is missing in every sample, which
    %       the trilinear model can still estimate); with Center=true the
    %       mean is re-estimated each iteration. ObjectiveHistory and the
    %       convergence test use the observed cells only. A sample with every
    %       cell missing is an error (patworks:missing:AllVariablesMissing).
    %       An array without NaN gives exactly the MissingX="error" model.
    %       transform still needs complete new samples. Imputation converges
    %       more slowly than complete-data ALS: raise MaxIterations.
    %       No nonnegativity is imposed.
    %       Rayleigh scatter is not trilinear; remove it before fitting.
    %       Guide: docs/MODELS.md (multiway).
    %
    %   Example:
    %       s = patworks.datasets.loadStudy("dorrit");
    %       model = patworks.multiway.PARAFAC(NumComponents=4, SampleMode=s.SampleMode);
    %       model = fit(model, s.Tensor);
    %       patworks.plot.multiwayLoadings(model, Mode=2, Axis=s.Axes{2}, AxisLabel="Emission (nm)");
    %       gapped = s.Tensor;
    %       gapped(1:3, 1:5, :) = NaN;                % cells not measured
    %       em = patworks.multiway.PARAFAC(NumComponents=4, SampleMode=s.SampleMode, ...
    %           MissingX="em", MaxIterations=1000);
    %       em = fit(em, gapped);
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
        MissingX = "error"
        NumMissing = 0
        MissingFraction = 0
        MissingIndices = zeros(0, 1)
        ImputedValues = zeros(0, 1)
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
                options.MissingX {mustBeTextScalar, mustBeMember(options.MissingX, ["error", "em"])} = "error"
            end
            obj.NumComponents = double(options.NumComponents);
            obj.SampleMode = double(options.SampleMode);
            obj.Center = options.Center;
            obj.Initialization = string(options.Initialization);
            obj.Seed = double(options.Seed);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
            obj.MissingX = string(options.MissingX);
        end

        function obj = fit(obj, X)
            %FIT - Fit new CP mode factors using only the supplied tensor
            %   With MissingX="em", NaN cells are imputed during the fit.
            obj.NumMissing = 0;
            obj.MissingFraction = 0;
            obj.MissingIndices = zeros(0, 1);
            obj.ImputedValues = zeros(0, 1);
            if obj.MissingX == "em" && isnumeric(X) && any(isnan(X), 'all')
                obj = obj.fitWithGaps(X);
                return
            end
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

    methods (Access = private)
        function obj = fitWithGaps(obj, X)
            % ALS with single imputation (Tomasi and Bro 2005): each sweep
            % fits the completed array, then the missing cells take the
            % model values. Convergence is judged on the observed cells.
            [X, sizes, raw, gaps, filled, average] = ...
                patworks.multiway.internal.missingTensor(X, obj.SampleMode, obj.Center);
            count = numel(sizes);
            sampleMode = obj.SampleMode;
            numFactors = double(obj.NumComponents);
            if numFactors > min(sizes) || (obj.Center && numFactors >= sizes(sampleMode))
                error('patworks:multiway:Ranks', ...
                    'CP rank exceeds this implementation''s fitted mode limits.');
            end
            observed = ~gaps;
            [~, gapColumns] = find(gaps);
            [~, observedColumns] = find(observed);
            centred = filled - average;
            tensor = patworks.multiway.internal.TensorOps.fold(centred, sizes, sampleMode);

            factors = cell(1, count);
            unfoldedModes = cell(1, count);
            remainingModes = cell(1, count);
            gramFactors = cell(1, count);
            stream = RandStream('mt19937ar', 'Seed', double(obj.Seed));
            for way = 1:count
                unfoldedModes{way} = patworks.multiway.internal.TensorOps.unfold(tensor, way, count);
                remainingModes{way} = setdiff(1:count, way, 'stable');
                if obj.Initialization == "svd"
                    [left, ~, ~] = svd(unfoldedModes{way}, 'econ');
                    factors{way} = left(:, 1:numFactors);
                else
                    factors{way} = randn(stream, sizes(way), numFactors);
                end
                gramFactors{way} = factors{way}.' * factors{way};
            end

            others = remainingModes{sampleMode};
            order = [others, sampleMode];
            basis = patworks.multiway.internal.TensorOps.khatriRao(factors, others);
            target = raw(observed) - reshape(average(observedColumns), [], 1);
            normXSq = sum(target.^2);
            model = factors{sampleMode} * basis.';
            history = zeros(obj.MaxIterations + 1, 1);
            history(1) = sum((target - model(observed)).^2);
            converged = false;
            iterations = 0;

            for iteration = 1:obj.MaxIterations
                for way = order
                    rest = remainingModes{way};
                    basis = patworks.multiway.internal.TensorOps.khatriRao(factors, rest);
                    gram = gramFactors{rest(1)};
                    for rIdx = 2:numel(rest)
                        gram = gram .* gramFactors{rest(rIdx)};
                    end
                    if rcond(gram) > 1e-12
                        factors{way} = (unfoldedModes{way} * basis) / gram;
                    else
                        factors{way} = unfoldedModes{way} * pinv(basis.');
                    end
                    gramFactors{way} = factors{way}.' * factors{way};
                end
                % basis now spans the non-sample modes (sampleMode is last)
                model = factors{sampleMode} * basis.';
                if any(~isfinite(model), 'all')
                    error('patworks:multiway:TensorNumerics', 'CP iterations produced nonfinite factors.');
                end
                objective = sum((target - model(observed)).^2);

                % Impute, re-centre and refold for the next sweep.
                filled(gaps) = model(gaps) + reshape(average(gapColumns), [], 1);
                if obj.Center
                    average = mean(filled, 1);
                    target = raw(observed) - reshape(average(observedColumns), [], 1);
                end
                centred = filled - average;
                tensor = patworks.multiway.internal.TensorOps.fold(centred, sizes, sampleMode);
                for way = 1:count
                    unfoldedModes{way} = patworks.multiway.internal.TensorOps.unfold(tensor, way, count);
                end

                history(iteration + 1) = objective;
                iterations = iteration;
                change = abs(history(iteration) - objective) / max(history(iteration), eps * normXSq);
                if iteration > 1 && change <= obj.Tolerance
                    converged = true;
                    break
                end
            end

            factors = canonicalFactors(factors, sampleMode);
            basis = patworks.multiway.internal.TensorOps.khatriRao(factors, others);
            projection = patworks.multiway.internal.TensorOps.projection(basis);
            scores = centred * projection;
            factors{sampleMode} = scores;
            history = history(1:iterations + 1);
            model = scores * basis.';
            history(end) = sum((target - model(observed)).^2);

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
            completed = patworks.multiway.internal.TensorOps.fold(filled, sizes, sampleMode);
            obj.MissingIndices = find(isnan(X));
            obj.ImputedValues = completed(obj.MissingIndices);
            obj.NumMissing = numel(obj.MissingIndices);
            obj.MissingFraction = obj.NumMissing / numel(X);
            obj.IsFitted = true;
        end
    end
end

function factors = canonicalFactors(factors, sampleMode)
    numFactors = size(factors{sampleMode}, 2);
    for way = setdiff(1:numel(factors), sampleMode, 'stable')
        for component = 1:numFactors
            magnitude = norm(factors{way}(:, component));
            if magnitude == 0 || ~isfinite(magnitude)
                error('patworks:multiway:DegenerateTensor', 'A requested CP component collapsed.');
            end
            factors{way}(:, component) = factors{way}(:, component) / magnitude;
            factors{sampleMode}(:, component) = factors{sampleMode}(:, component) * magnitude;
            [~, pivot] = max(abs(factors{way}(:, component)));
            if factors{way}(pivot, component) < 0
                factors{way}(:, component) = -factors{way}(:, component);
                factors{sampleMode}(:, component) = -factors{sampleMode}(:, component);
            end
        end
    end
    [~, order] = sort(vecnorm(factors{sampleMode}), 'descend');
    for way = 1:numel(factors)
        factors{way} = factors{way}(:, order);
    end
end
