classdef RecursivePLSSelector < patworks.featureSelection.internal.Selector
    %RecursivePLSSelector - Select wavelengths by recursive PLS reweighting
    %   OBJ = patworks.featureSelection.RecursivePLSSelector(NumComponents=A)
    %   repeatedly fits a mean-centred PLS model to the weighted spectra,
    %   multiplies each wavelength's weight by its absolute coefficient and
    %   rescales the weights to a maximum of 1. FITTED = fit(OBJ,X,Y) keeps the
    %   wavelengths whose final weight is at least Threshold. Use it to
    %   concentrate on a few strongly predictive regions of one response; use
    %   CARSSelector or MCUVESelector for resampling-based selection.
    %
    %   Options:
    %       NumComponents - LVs of each PLS model (default 2)
    %       MaxIterations - maximum number of reweighting rounds (default 8)
    %       Threshold     - keep weights at or above it, in (0,1] (default 0.01)
    %       Tolerance     - stop early when no weight changes by more (default 1e-8)
    %
    %   Properties:
    %       WeightPath     - (rounds+1)-by-p weights, starting at all ones
    %       ComponentsUsed - LVs actually used per round
    %       Converged      - true when it stopped on Tolerance
    %       SupportMask    - kept wavelengths; getSupport(FITTED) returns it
    %
    %   Notes:
    %       One response, which must vary. More rounds usually keep fewer
    %       wavelengths; tune MaxIterations and Threshold inside CV.
    %       Iterations (option and property) is a deprecated alias of MaxIterations.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       rpls = fit(patworks.featureSelection.RecursivePLSSelector(MaxIterations=4), cal);
    %       patworks.plot.regions(rpls, cal);
    %
    %   See also CARSSelector, MCUVESelector, FoldPLSSelector

    properties (SetAccess = private)
        NumComponents
        MaxIterations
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
                opts.MaxIterations (1,1) double {mustBeInteger, mustBePositive} = 8
                opts.Iterations (1,1) double {mustBeInteger, mustBePositive}   % deprecated alias of MaxIterations
                opts.Threshold (1,1) double {mustBeGreaterThan(opts.Threshold, 0), mustBeLessThanOrEqual(opts.Threshold, 1)} = 0.01
                opts.Tolerance (1,1) double {mustBeNonnegative, mustBeFinite} = 1e-8
            end
            opts = patworks.internal.deprecatedOption(opts, "Iterations", "MaxIterations", "patworks.featureSelection.RecursivePLSSelector", 8);
            obj.NumComponents = opts.NumComponents;
            obj.MaxIterations = opts.MaxIterations;
            obj.Threshold = opts.Threshold;
            obj.Tolerance = opts.Tolerance;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, ~)
            if ~isnumeric(y) || ~isreal(y) || ~iscolumn(y) || numel(y) ~= size(X, 1) || ...
                    any(~isfinite(y)) || all(y == y(1))
                error('patworks:featureSelection:Response', ...
                    'Supply one varying finite response per spectrum.');
            end
            if obj.NumComponents > min(size(X, 1) - 1, size(X, 2))
                error('patworks:featureSelection:Rank', ...
                    'Component count exceeds centered matrix dimensions.');
            end

            weights = ones(1, size(X, 2));
            path = zeros(obj.MaxIterations + 1, size(X, 2));
            path(1, :) = weights;
            counts = zeros(obj.MaxIterations, 1);
            obj.Converged = false;

            for k = 1:obj.MaxIterations
                model = patworks.regression.PLS( ...
                    NumComponents=obj.NumComponents, Scale=false);
                model = model.fit(X .* weights, y);
                stable = model.MaxStableComponents;
                if stable < 1
                    error('patworks:featureSelection:Rank', 'No predictive component remains.');
                end
                coefficients = reshape(model.ComponentCoefficients(stable, :, 1), 1, []);
                updated = weights .* abs(coefficients);
                peak = max(updated);
                if ~isfinite(peak) || peak == 0
                    error('patworks:featureSelection:Rank', 'No finite wavelength weight remains.');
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

    properties (Dependent, Hidden, SetAccess = private)
        Iterations % deprecated: use MaxIterations
    end

    methods
        function value = get.Iterations(obj)
            value = obj.MaxIterations;
        end

        function obj = set.Iterations(obj, value)
            % Lets objects saved before the rename load their value.
            obj.MaxIterations = value;
        end
    end
end
