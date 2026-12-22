classdef TensorOps
    %TensorOps - Internal explicit-mode tensor algebra without covariance

    methods (Static)
        function [X, sizes, matrix, average] = fitData(X, sampleMode, center)
            patworks.multiway.internal.TensorOps.validateArray(X);
            if ismatrix(X) || sampleMode > ndims(X)
                error('patworks:multiway:TensorShape', 'Fit a tensor with at least three explicit modes.');
            end
            X = double(X);
            sizes = size(X);
            matrix = patworks.multiway.internal.TensorOps.unfold(X, sampleMode, numel(sizes));
            average = zeros(1, size(matrix, 2));
            if center
                if size(matrix, 1) < 2
                    error('patworks:multiway:TensorShape', 'Centered fitting needs two training samples.');
                end
                average = mean(matrix, 1);
                matrix = matrix - average;
            end
            energy = sum(matrix.^2, 'all');
            if ~isfinite(energy)
                error('patworks:multiway:TensorNumerics', 'Rescale the tensor to avoid overflow.');
            elseif energy == 0
                error('patworks:multiway:DegenerateTensor', 'The fitting tensor has no remaining variation.');
            end
            X = patworks.multiway.internal.TensorOps.fold(matrix, sizes, sampleMode);
        end

        function [X, matrix] = newData(X, sizes, sampleMode)
            patworks.multiway.internal.TensorOps.validateArray(X);
            actual = size(X);
            count = numel(sizes);
            if ndims(X) > count
                error('patworks:multiway:ShapeMismatch', 'The tensor has additional fitted feature modes.');
            end
            actual(end + 1:count) = 1;
            others = setdiff(1:count, sampleMode, 'stable');
            if any(actual(others) ~= sizes(others))
                error('patworks:multiway:ShapeMismatch', 'Non-sample mode lengths must equal the fitted tensor.');
            end
            X = double(X);
            matrix = patworks.multiway.internal.TensorOps.unfold(X, sampleMode, count);
        end

        function matrix = unfold(X, mode, count)
            order = [mode, setdiff(1:count, mode, 'stable')];
            matrix = reshape(permute(X, order), size(X, mode), []);
        end

        function X = fold(matrix, sizes, mode)
            count = numel(sizes);
            order = [mode, setdiff(1:count, mode, 'stable')];
            sizes(mode) = size(matrix, 1);
            X = ipermute(reshape(matrix, sizes(order)), order);
        end

        function [Y, sizes] = modeProduct(X, U, mode, sizes)
            matrix = patworks.multiway.internal.TensorOps.unfold(X, mode, numel(sizes));
            sizes(mode) = size(U, 1);
            Y = patworks.multiway.internal.TensorOps.fold(U * matrix, sizes, mode);
        end

        function [core, ranks] = contract(X, factors, sizes)
            core = X;
            ranks = sizes;
            for mode = 1:numel(sizes)
                [core, ranks] = patworks.multiway.internal.TensorOps.modeProduct( ...
                    core, factors{mode}.', mode, ranks);
            end
        end

        function X = expand(core, factors, ranks)
            X = core;
            sizes = ranks;
            for mode = 1:numel(factors)
                [X, sizes] = patworks.multiway.internal.TensorOps.modeProduct( ...
                    X, factors{mode}, mode, sizes);
            end
        end

        function basis = khatriRao(factors, modes)
            basis = factors{modes(end)};
            for index = numel(modes) - 1:-1:1
                next = factors{modes(index)};
                combined = zeros(size(basis, 1) * size(next, 1), size(basis, 2));
                for component = 1:size(basis, 2)
                    combined(:, component) = kron(basis(:, component), next(:, component));
                end
                basis = combined;
            end
        end

        function basis = featurePatterns(core, factors, ranks, sampleMode)
            patterns = core;
            sizes = ranks;
            for mode = setdiff(1:numel(ranks), sampleMode, 'stable')
                [patterns, sizes] = patworks.multiway.internal.TensorOps.modeProduct( ...
                    patterns, factors{mode}, mode, sizes);
            end
            basis = patworks.multiway.internal.TensorOps.unfold( ...
                patterns, sampleMode, numel(ranks)).';
        end

        function projection = projection(basis)
            [left, singular, right] = svd(basis, 'econ');
            values = diag(singular);
            if numel(values) < size(basis, 2) || any(~isfinite(values)) || ...
                    any(values <= max(size(basis)) * eps(max(values)))
                error('patworks:multiway:DegenerateTensor', ...
                    'The fitted sample-pattern basis is not independently identifiable at this rank.');
            end
            projection = (left ./ values.') * right.';
        end

        function scores = validateScores(scores, count)
            if ~isnumeric(scores) || ~isreal(scores) || ~ismatrix(scores) || ...
                    isempty(scores) || size(scores, 2) ~= count || any(~isfinite(scores), 'all')
                error('patworks:multiway:ScoreShape', 'Scores must be a finite samples-by-components matrix.');
            end
            scores = double(scores);
        end

        function validateArray(X)
            if ~isnumeric(X) || ~isreal(X) || isempty(X) || issparse(X) || any(~isfinite(X), 'all')
                error('patworks:multiway:TensorShape', 'Use a nonempty finite real dense numeric tensor.');
            end
        end

        function requireFitted(isFitted, modelLabel)
            if isFitted
                return
            end
            if nargin < 2
                modelLabel = 'tensor';
            end
            error('patworks:estimator:NotFitted', 'Fit and retain the %s model first.', modelLabel);
        end

        function diagnostics = diagnostics(X, reconstruction, scores, sampleMode, count)
            X = double(X);
            residual = patworks.multiway.internal.TensorOps.unfold( ...
                X - reconstruction, sampleMode, count);
            q = sum(residual.^2, 2);
            % No absolute floor: it would make the ratio depend on the units.
            relError = 0;
            if any(q > 0)
                relError = sqrt(sum(q) / sum(X.^2, 'all'));
            end
            diagnostics = struct( ...
                'Scores', scores, ...
                'Reconstruction', reconstruction, ...
                'QResiduals', q, ...
                'RelativeReconstructionError', relError);
        end
    end
end
