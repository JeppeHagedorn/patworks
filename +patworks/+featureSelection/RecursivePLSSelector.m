classdef RecursivePLSSelector < patworks.featureSelection.internal.Selector
    %RecursivePLSSelector - Select wavelengths by recursive PLS reweighting
    %   S = RecursivePLSSelector(NumComponents=2, Iterations=8, Threshold=0.01)
    %   fits unscaled, mean-centered PLS iteratively, updating cumulative
    %   column weights normalized to unit peak and keeping weights >= Threshold.
    %
    %   See also CARSSelector, FoldPLSSelector

    properties (SetAccess = private)
        NumComponents
        Iterations
        Threshold
        Tolerance
        WeightPath = []
        ComponentsUsed = []
        Converged = false
    end

    methods
        function obj = RecursivePLSSelector(opts)
            arguments
                opts.NumComponents (1,1) double {mustBeInteger, mustBePositive} = 2
                opts.Iterations (1,1) double {mustBeInteger, mustBePositive} = 8
                opts.Threshold (1,1) double {mustBeGreaterThan(opts.Threshold, 0), mustBeLessThanOrEqual(opts.Threshold, 1)} = 0.01
                opts.Tolerance (1,1) double {mustBeNonnegative, mustBeFinite} = 1e-8
            end
            obj.NumComponents = opts.NumComponents;
            obj.Iterations = opts.Iterations;
            obj.Threshold = opts.Threshold;
            obj.Tolerance = opts.Tolerance;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, ~)
            if ~isnumeric(y) || ~isreal(y) || ~iscolumn(y) || numel(y) ~= size(X, 1) || ...
                    any(~isfinite(y)) || all(y == y(1))
                error('patworks:rpls:Response', ...
                    'Supply one varying finite response per spectrum.');
            end
            if obj.NumComponents > min(size(X, 1) - 1, size(X, 2))
                error('patworks:rpls:Rank', ...
                    'Component count exceeds centered matrix dimensions.');
            end

            weights = ones(1, size(X, 2));
            path = zeros(obj.Iterations + 1, size(X, 2));
            path(1, :) = weights;
            counts = zeros(obj.Iterations, 1);
            obj.Converged = false;

            for k = 1:obj.Iterations
                model = patworks.regression.PLS( ...
                    NumComponents=obj.NumComponents, Scale=false);
                model = model.fit(X .* weights, y);
                stable = model.MaxStableComponents;
                if stable < 1
                    error('patworks:rpls:Rank', 'No predictive component remains.');
                end
                coefficients = reshape(model.ComponentCoefficients(stable, :, 1), 1, []);
                updated = weights .* abs(coefficients);
                peak = max(updated);
                if ~isfinite(peak) || peak == 0
                    error('patworks:rpls:Rank', 'No finite wavelength weight remains.');
                end
                updated = updated / peak;
                path(k + 1, :) = updated;
                counts(k) = stable;
                obj.Converged = max(abs(updated - weights)) <= obj.Tolerance;
                weights = updated;
                if obj.Converged
                    break
                end
            end

            obj.WeightPath = path(1:k + 1, :);
            obj.ComponentsUsed = counts(1:k);
            obj = obj.setMask(weights >= obj.Threshold);
        end
    end
end
