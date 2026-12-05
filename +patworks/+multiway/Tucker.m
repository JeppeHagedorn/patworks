classdef Tucker
    %Tucker - Fit a native orthogonal Tucker HOSVD or HOOI tensor model
    %   MODEL = Tucker(Ranks=R).FIT(X) retains one rank per tensor mode
    %   with samples in SampleMode (default 3). Center=true learns feature
    %   means across training samples only.
    %
    %   Algorithm="hosvd" uses truncated mode singular vectors; "hooi"
    %   refines orthonormal factors by higher-order orthogonal iteration.
    %
    %   T = TRANSFORM(MODEL, XNEW) projects onto fitted core/non-sample
    %   patterns; inverseTransform and reconstruct restore sample tensors.
    %
    %   See also PARAFAC, MultiwayPCA

    properties (SetAccess = private)
        Ranks = []
        SampleMode = 3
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
    end

    properties (Access = private)
        Projection = []
    end

    methods
        function obj = Tucker(options)
            arguments
                options.Ranks {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeInteger, mustBePositive} = []
                options.SampleMode (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 3
                options.Center (1,1) {mustBeA(options.Center, 'logical')} = true
                options.Algorithm {mustBeTextScalar, mustBeMember(options.Algorithm, ["hosvd", "hooi"])} = "hosvd"
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-8
            end
            obj.Ranks = double(options.Ranks(:).');
            obj.SampleMode = double(options.SampleMode);
            obj.Center = options.Center;
            obj.Algorithm = string(options.Algorithm);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
        end

        function obj = fit(obj, X)
            %FIT - Learn mode subspaces and their interaction core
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
end
