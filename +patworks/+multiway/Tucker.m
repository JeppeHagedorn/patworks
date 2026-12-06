classdef Tucker
    %Tucker - Compress a three-way array to a small core with a basis per mode
    %   OBJ = patworks.multiway.Tucker(Ranks=[R1 R2 R3],SampleMode=M) creates
    %   an unfitted model; FITTED = fit(OBJ,X) finds an orthonormal basis of
    %   Rk columns for every mode k and a core array that says how the
    %   bases combine (Tucker3; HOSVD, optionally refined by HOOI).
    %   transform(FITTED,XNEW) gives the scores of new samples. Use it when
    %   the modes interact (a component in one mode pairs with several in
    %   another), or to compress a large array; use PARAFAC when one profile
    %   per mode and component is expected (more interpretable, unique), and
    %   MultiwayPCA for a plain unfolded PCA.
    %
    %   Options:
    %       Ranks         - one rank per mode, e.g. [3 3 3] (required; no
    %                       default, fit errors without it); the sample-mode
    %                       rank must be below the number of samples when
    %                       centring
    %       SampleMode    - which dimension of X holds the samples (1)
    %       Center        - subtract the mean sample (true)
    %       Algorithm     - "hosvd" (default; truncated SVD of each
    %                       unfolding, no iteration) or "hooi" (iterative
    %                       refinement, lower error)
    %       MaxIterations - HOOI iterations, or imputation iterations with
    %                       missing cells (100)
    %       Tolerance     - relative change of the fit to stop (1e-8)
    %       MissingX      - missing cells (NaN) in the fitted array:
    %                       "error" (default; as before) or "em" (impute
    %                       them iteratively, see below)
    %
    %   Properties (after fit):
    %       Factors        - one orthonormal size(X,k)-by-Rk basis per mode
    %       Core           - R1-by-R2-by-R3 core array
    %       TrainingScores - samples-by-R(SampleMode) scores
    %       Mean, FeatureBasis, ModeSizes, ObjectiveHistory, NumIterations,
    %       Converged, TerminationReason
    %       NumMissing, MissingFraction - count and share of NaN cells
    %       MissingIndices, ImputedValues - linear indices of those cells in
    %                        the fitted array and their imputed values
    %
    %   Methods: transform, inverseTransform, reconstruct (the fitted
    %   decomposition, or of new samples), diagnostics(X) (QResiduals,
    %   RelativeReconstructionError).
    %
    %   Notes:
    %       The bases are unique only up to rotation within each mode: read
    %       the subspace, not single columns, as spectra.
    %       Center=true by default, unlike PARAFAC: Tucker3 is used like PCA
    %       to model variation about the mean sample (centring across the
    %       sample mode keeps the multilinear structure; Bro and Smilde 2003,
    %       J. Chemometrics 17, 16-33). PARAFAC fits raw data so that its
    %       profiles read as spectra.
    %       SampleMode defaults to 1 (samples first, as in dorrit); pass
    %       SampleMode=3 for the default up to 0.18.
    %       Missing values (MissingX="em"): each iteration fits the
    %       completed array (an HOSVD, or one HOOI sweep with
    %       Algorithm="hooi"), then replaces the missing cells by the model
    %       (as for PARAFAC; Tomasi and Bro 2005), re-estimating the mean
    %       sample when Center=true, until the fit to the observed cells
    %       changes by less than Tolerance or MaxIterations is reached. A
    %       sample with every cell missing is an error
    %       (patworks:missing:AllVariablesMissing). An array without NaN gives
    %       exactly the MissingX="error" model. transform still needs
    %       complete new samples.
    %       Guide: docs/MODELS.md (multiway).
    %
    %   Example:
    %       s = patworks.datasets.loadStudy("dorrit");
    %       model = patworks.multiway.Tucker(Ranks=[3 3 3], SampleMode=s.SampleMode, Algorithm="hooi");
    %       model = fit(model, s.Tensor);
    %       patworks.plot.multiwayLoadings(model, Mode=3, Axis=s.Axes{3}, AxisLabel="Excitation (nm)");
    %       gapped = s.Tensor;
    %       gapped(1:3, 1:5, :) = NaN;                % cells not measured
    %       em = fit(patworks.multiway.Tucker(Ranks=[3 3 3], SampleMode=s.SampleMode, ...
    %           MissingX="em", MaxIterations=500), gapped);
    %
    %   See also patworks.multiway.PARAFAC, patworks.multiway.MultiwayPCA,
    %   patworks.plot.multiwayLoadings

    properties (SetAccess = private)
        Ranks = []
        SampleMode = 1
        Center = true
        Algorithm = "hosvd"
        MaxIterations = 100
        Tolerance = 1e-8
        IsFitted = false
        ModeSizes = []
        Mean = []
        Core = []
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
        function obj = Tucker(options)
            arguments
                options.Ranks {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
                options.SampleMode (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
                options.Center (1,1) {mustBeA(options.Center, 'logical')} = true
                options.Algorithm {mustBeTextScalar, mustBeMember(options.Algorithm, ["hosvd", "hooi"])} = "hosvd"
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-8
                options.MissingX {mustBeTextScalar, mustBeMember(options.MissingX, ["error", "em"])} = "error"
            end
            if ~isempty(options.Ranks) && ~isvector(options.Ranks)
                error('patworks:multiway:Ranks', 'Ranks must be a vector with one rank per mode.');
            end
            obj.Ranks = double(options.Ranks(:).');
            obj.SampleMode = double(options.SampleMode);
            obj.Center = options.Center;
            obj.Algorithm = string(options.Algorithm);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
            obj.MissingX = string(options.MissingX);
        end

        function obj = fit(obj, X)
            %FIT - Learn mode subspaces and their interaction core
            %   With MissingX="em", NaN cells are imputed during the fit.
            if isempty(obj.Ranks)
                error('patworks:multiway:Ranks', ...
                    ['Tucker needs Ranks, one retained rank per mode of X, ' ...
                    'e.g. patworks.multiway.Tucker(Ranks=[2 2 2]) for a three-way array.']);
            end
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
            ranks = obj.Ranks;
            if numel(ranks) ~= count || any(ranks > sizes) || ...
                    (obj.Center && ranks(obj.SampleMode) >= sizes(obj.SampleMode))
                error('patworks:multiway:Ranks', 'Provide one feasible retained rank per tensor mode.');
            end

            factors = cell(1, count);
            for mode = 1:count
                unfolded = patworks.multiway.internal.TensorOps.unfold(X, mode, count);
                [left, ~, ~] = svd(unfolded, 'econ');
                if ranks(mode) > size(left, 2)
                    error('patworks:multiway:Ranks', 'A retained mode rank exceeds its unfolding width.');
                end
                factors{mode} = left(:, 1:ranks(mode));
            end

            [core, ~] = patworks.multiway.internal.TensorOps.contract(X, factors, sizes);
            reconstructed = patworks.multiway.internal.TensorOps.expand(core, factors, ranks);
            history = zeros(obj.MaxIterations + 1, 1);
            history(1) = sum((X - reconstructed).^2, 'all');
            iterations = 0;
            converged = false;

            if obj.Algorithm == "hooi"
                normXSq = sum(matrix.^2, 'all');
                order = [setdiff(1:count, obj.SampleMode, 'stable'), obj.SampleMode];
                for iteration = 1:obj.MaxIterations
                    for mode = order
                        projected = X;
                        projectedSizes = sizes;
                        for other = setdiff(1:count, mode, 'stable')
                            [projected, projectedSizes] = patworks.multiway.internal.TensorOps.modeProduct( ...
                                projected, factors{other}.', other, projectedSizes);
                        end
                        unfolded = patworks.multiway.internal.TensorOps.unfold(projected, mode, count);
                        [left, ~, ~] = svd(unfolded, 'econ');
                        if ranks(mode) > size(left, 2)
                            error('patworks:multiway:Ranks', ...
                                'Tucker ranks are incompatible with the contracted modes.');
                        end
                        factors{mode} = left(:, 1:ranks(mode));
                    end
                    [core, ~] = patworks.multiway.internal.TensorOps.contract(X, factors, sizes);
                    reconstructed = patworks.multiway.internal.TensorOps.expand(core, factors, ranks);
                    objective = sum((X - reconstructed).^2, 'all');
                    history(iteration + 1) = objective;
                    iterations = iteration;
                    change = abs(history(iteration) - objective) / max(history(iteration), eps * normXSq);
                    if iteration > 1 && change <= obj.Tolerance
                        converged = true;
                        break
                    end
                end
            end

            basis = patworks.multiway.internal.TensorOps.featurePatterns( ...
                core, factors, ranks, obj.SampleMode);
            projection = patworks.multiway.internal.TensorOps.projection(basis);

            obj.ModeSizes = sizes;
            obj.Mean = average;
            obj.Core = core;
            obj.Factors = factors;
            obj.FeatureBasis = basis;
            obj.Projection = projection;
            obj.TrainingScores = matrix * projection;
            obj.ObjectiveHistory = history(1:iterations + 1);
            obj.NumIterations = iterations;
            obj.Converged = converged;
            if obj.Algorithm ~= "hooi"
                obj.TerminationReason = "hosvd-completed";
            elseif converged
                obj.TerminationReason = "relative-objective-change";
            else
                obj.TerminationReason = "maximum-iterations";
            end
            obj.IsFitted = true;
        end

        function scores = transform(obj, X)
            %TRANSFORM - Project new samples onto fitted core/feature patterns
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted);
            [~, matrix] = patworks.multiway.internal.TensorOps.newData( ...
                X, obj.ModeSizes, obj.SampleMode);
            scores = (matrix - obj.Mean) * obj.Projection;
        end

        function X = inverseTransform(obj, scores)
            %inverseTransform - Reconstruct samples from scores and fitted patterns
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted);
            scores = patworks.multiway.internal.TensorOps.validateScores( ...
                scores, obj.Ranks(obj.SampleMode));
            X = patworks.multiway.internal.TensorOps.fold( ...
                scores * obj.FeatureBasis.' + obj.Mean, obj.ModeSizes, obj.SampleMode);
        end

        function X = reconstruct(obj, input)
            %RECONSTRUCT - Return actual decomposition or a new projection
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted);
            if nargin == 1
                centered = patworks.multiway.internal.TensorOps.expand(obj.Core, obj.Factors, obj.Ranks);
                matrix = patworks.multiway.internal.TensorOps.unfold( ...
                    centered, obj.SampleMode, numel(obj.ModeSizes));
                X = patworks.multiway.internal.TensorOps.fold( ...
                    matrix + obj.Mean, obj.ModeSizes, obj.SampleMode);
            else
                X = obj.inverseTransform(obj.transform(input));
            end
        end

        function data = diagnostics(obj, X)
            %DIAGNOSTICS - Report residuals after projection onto fitted patterns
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
            % Iterative imputation: fit the completed array (HOSVD or one
            % HOOI sweep), replace the missing cells by the model, repeat.
            [X, sizes, raw, gaps, filled, average] = ...
                patworks.multiway.internal.missingTensor(X, obj.SampleMode, obj.Center);
            count = numel(sizes);
            sampleMode = obj.SampleMode;
            ranks = obj.Ranks;
            if numel(ranks) ~= count || any(ranks > sizes) || ...
                    (obj.Center && ranks(sampleMode) >= sizes(sampleMode))
                error('patworks:multiway:Ranks', 'Provide one feasible retained rank per tensor mode.');
            end
            observed = ~gaps;
            [~, gapColumns] = find(gaps);
            [~, observedColumns] = find(observed);
            target = raw(observed) - reshape(average(observedColumns), [], 1);
            normXSq = sum(target.^2);
            centred = filled - average;
            tensor = patworks.multiway.internal.TensorOps.fold(centred, sizes, sampleMode);
            factors = hosvdFactors(tensor, ranks, count);
            [core, ~] = patworks.multiway.internal.TensorOps.contract(tensor, factors, sizes);
            model = patworks.multiway.internal.TensorOps.unfold( ...
                patworks.multiway.internal.TensorOps.expand(core, factors, ranks), sampleMode, count);
            history = zeros(obj.MaxIterations + 1, 1);
            history(1) = sum((target - model(observed)).^2);
            iterations = 0;
            converged = false;
            order = [setdiff(1:count, sampleMode, 'stable'), sampleMode];

            for iteration = 1:obj.MaxIterations
                % Impute from the current model, re-centre and refit.
                filled(gaps) = model(gaps) + reshape(average(gapColumns), [], 1);
                if obj.Center
                    average = mean(filled, 1);
                    target = raw(observed) - reshape(average(observedColumns), [], 1);
                end
                centred = filled - average;
                tensor = patworks.multiway.internal.TensorOps.fold(centred, sizes, sampleMode);
                if obj.Algorithm == "hooi"
                    factors = hooiSweep(tensor, factors, ranks, sizes, order);
                else
                    factors = hosvdFactors(tensor, ranks, count);
                end
                [core, ~] = patworks.multiway.internal.TensorOps.contract(tensor, factors, sizes);
                model = patworks.multiway.internal.TensorOps.unfold( ...
                    patworks.multiway.internal.TensorOps.expand(core, factors, ranks), sampleMode, count);
                objective = sum((target - model(observed)).^2);
                history(iteration + 1) = objective;
                iterations = iteration;
                change = abs(history(iteration) - objective) / max(history(iteration), eps * normXSq);
                if iteration > 1 && change <= obj.Tolerance
                    converged = true;
                    break
                end
            end

            basis = patworks.multiway.internal.TensorOps.featurePatterns( ...
                core, factors, ranks, sampleMode);
            projection = patworks.multiway.internal.TensorOps.projection(basis);

            obj.ModeSizes = sizes;
            obj.Mean = average;
            obj.Core = core;
            obj.Factors = factors;
            obj.FeatureBasis = basis;
            obj.Projection = projection;
            obj.TrainingScores = centred * projection;
            obj.ObjectiveHistory = history(1:iterations + 1);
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

function factors = hosvdFactors(tensor, ranks, count)
    % Leading left singular vectors of every unfolding (truncated HOSVD)
    factors = cell(1, count);
    for way = 1:count
        unfolded = patworks.multiway.internal.TensorOps.unfold(tensor, way, count);
        [left, ~, ~] = svd(unfolded, 'econ');
        if ranks(way) > size(left, 2)
            error('patworks:multiway:Ranks', 'A retained mode rank exceeds its unfolding width.');
        end
        factors{way} = left(:, 1:ranks(way));
    end
end

function factors = hooiSweep(tensor, factors, ranks, sizes, order)
    % One HOOI sweep: update each mode basis with the others fixed
    count = numel(sizes);
    for way = order
        projected = tensor;
        projectedSizes = sizes;
        for other = setdiff(1:count, way, 'stable')
            [projected, projectedSizes] = patworks.multiway.internal.TensorOps.modeProduct( ...
                projected, factors{other}.', other, projectedSizes);
        end
        unfolded = patworks.multiway.internal.TensorOps.unfold(projected, way, count);
        [left, ~, ~] = svd(unfolded, 'econ');
        if ranks(way) > size(left, 2)
            error('patworks:multiway:Ranks', ...
                'Tucker ranks are incompatible with the contracted modes.');
        end
        factors{way} = left(:, 1:ranks(way));
    end
end
