classdef PSplineSmoother < patworks.Transformer
    %PSplineSmoother - Smooth spectra with penalized B-splines (P-splines)
    %   OBJ = patworks.preprocessing.PSplineSmoother(NumKnots=K, Lambda=L)
    %   fits each spectrum with a B-spline curve on K equally spaced knots
    %   along the axis and penalizes differences between neighbouring spline
    %   coefficients (Eilers and Marx 1996). The knots follow the axis values,
    %   so unevenly spaced axes are handled correctly. Use it for smoothing
    %   with a compact model (fewer coefficients than variables) or on an
    %   uneven axis; WhittakerFilter is the special case with one coefficient
    %   per variable, and SavGol keeps narrow peaks at light smoothing.
    %
    %   Options:
    %       NumKnots      - knots spanning the axis, ends included (default
    %                       101, at most the number of variables)
    %       Degree        - degree of the B-splines (default 3, cubic)
    %       Order         - order of the coefficient differences penalized
    %                       (default 2)
    %       Lambda        - penalty weight (default 1); larger = smoother; 0
    %                       gives a plain least-squares spline. Or "gcv" or
    %                       "cv" to choose it from LambdaGrid
    %       LambdaGrid    - candidates for "gcv"/"cv" (default 10.^(-4:0.25:6))
    %       LambdaScope   - "spectrum" (default): a lambda per spectrum at
    %                       transform; "calibration": one lambda chosen at fit
    %       PositionUnits - where the knots lie: "auto" (default) along the
    %                       axis when one is available, else along variable
    %                       index; "index"; "axis" (error without an axis)
    %       Axis          - axis values, one per variable (default: the axis of
    %                       the data at fit)
    %
    %   Properties:
    %       FittedLambda - lambda in use (NaN when chosen per spectrum)
    %       FittedAxis   - positions the basis was built on
    %       NumBasis     - number of B-spline coefficients per spectrum
    %   [L, C] = selectLambda(FITTED,X) returns the lambda the criterion picks
    %   for each row of X and the criterion at every LambdaGrid value.
    %
    %   Notes:
    %       The basis is built at fit for the calibration axis; new spectra
    %       must share that axis. Lambda=0 needs data in every knot segment.
    %       GCV and CV use the hat-matrix diagonal from the banded Cholesky
    %       factor (no p-by-p matrix). Eilers PHC, Marx BD (1996), Stat. Sci.
    %       11:89-121; Eilers PHC (2003), Anal. Chem. 75:3631-3636.
    %
    %   Example:
    %       x = linspace(0, 1, 400);
    %       X = exp(-((x - 0.5)/0.05).^2) + 0.05*randn(3, 400);
    %       step = patworks.preprocessing.PSplineSmoother(NumKnots=60, Lambda="gcv");
    %       fitted = fit(step, X);
    %       plot(x, X(1,:), x, transform(fitted, X(1,:)))
    %
    %   See also WhittakerFilter, SavGol, LOWESSSmoother, GaussianSmoother

    properties (SetAccess = private)
        NumKnots = 101
        Degree = 3
        Order = 2
        Lambda = 1
        LambdaGrid = 10.^(-4:0.25:6)
        LambdaScope = "spectrum"
        PositionUnits = "auto"
        Axis = []
        FittedLambda = []
        FittedAxis = []
        NumBasis = []
    end

    properties (Access = private)
        Basis_ = []
        BasisValues_ = []
        FirstBasis_ = []
        Gram_ = []
        Penalty_ = []
        Lower_ = []
        System_ = []
    end

    methods
        function obj = PSplineSmoother(options)
            arguments
                options.NumKnots (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeGreaterThanOrEqual(options.NumKnots, 2)} = 101
                options.Degree (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Degree, 5)} = 3
                options.Order (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive, mustBeLessThanOrEqual(options.Order, 4)} = 2
                options.Lambda {patworks.preprocessing.internal.mustBeSmoothingLambda} = 1
                options.LambdaGrid {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive, mustBeVector} = 10.^(-4:0.25:6)
                options.LambdaScope {mustBeTextScalar, mustBeMember(options.LambdaScope, ["spectrum", "calibration"])} = "spectrum"
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto", "index", "axis"])} = "auto"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            obj.NumKnots = double(options.NumKnots);
            obj.Degree = double(options.Degree);
            obj.Order = double(options.Order);
            if isnumeric(options.Lambda)
                obj.Lambda = double(options.Lambda);
            else
                obj.Lambda = lower(string(options.Lambda));
            end
            obj.LambdaGrid = sort(double(options.LambdaGrid(:).'));
            obj.LambdaScope = string(options.LambdaScope);
            obj.PositionUnits = string(options.PositionUnits);
            obj.Axis = patworks.preprocessing.internal.optionalRowVector(options.Axis, 'Axis');
        end

        function [lambdas, criteria] = selectLambda(obj, X)
            %selectLambda - Lambda the GCV or CV criterion picks for each spectrum
            %   [L, C] = selectLambda(FITTED, X) returns one lambda per row of X
            %   and the criterion at every LambdaGrid value (n-by-g). With a
            %   numeric Lambda, L repeats it and C is empty.
            X = obj.validateTransformInput(X);
            if isnumeric(obj.Lambda)
                lambdas = repmat(obj.Lambda, size(X, 1), 1);
                criteria = [];
                return
            end
            [~, index, criteria] = patworks.preprocessing.internal.searchSmoothingLambda( ...
                X, obj.LambdaGrid, obj.Lambda, false, obj.smootherAt(), ones(1, size(X, 2)));
            lambdas = reshape(obj.LambdaGrid(index), [], 1);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                obj.PositionUnits, obj.Axis, metadata, nFeatures, "patworks:preprocessing:InvalidAxis");
            if ~useAxis
                coordinates = 1:nFeatures;
            end
            obj.FittedAxis = coordinates;
            nSegments = max(1, min(obj.NumKnots, nFeatures) - 1);
            lowerEnd = min(coordinates);
            upperEnd = max(coordinates);
            [obj.BasisValues_, obj.FirstBasis_, obj.Basis_] = ...
                patworks.preprocessing.internal.uniformBSplineBasis( ...
                    coordinates, lowerEnd, upperEnd, nSegments, obj.Degree);
            nBasis = nSegments + obj.Degree;
            obj.NumBasis = nBasis;
            if obj.Order >= nBasis
                error('patworks:preprocessing:InvalidPenaltyOrder', ...
                    'Order (%d) must be smaller than the number of B-splines (%d).', ...
                    obj.Order, nBasis);
            end
            difference = diff(speye(nBasis), obj.Order);
            obj.Penalty_ = difference.' * difference;
            obj.Gram_ = obj.Basis_.' * obj.Basis_;
            obj.Lower_ = [];
            obj.System_ = [];
            if isnumeric(obj.Lambda)
                obj.FittedLambda = obj.Lambda;
            elseif obj.LambdaScope == "calibration"
                [~, index] = patworks.preprocessing.internal.searchSmoothingLambda( ...
                    X, obj.LambdaGrid, obj.Lambda, true, obj.smootherAt(), ones(1, nFeatures));
                obj.FittedLambda = obj.LambdaGrid(index);
            else
                obj.FittedLambda = NaN;
                return
            end
            system = obj.Gram_ + obj.FittedLambda * obj.Penalty_;
            [lowerFactor, status] = chol(system, 'lower');
            if status == 0
                obj.Lower_ = lowerFactor;
            else
                % Singular normal equations (e.g. Lambda=0 with empty knot
                % segments): fall back to a sparse direct solve.
                obj.System_ = system;
            end
        end

        function Y = transformCore(obj, X)
            if isnan(obj.FittedLambda)
                Y = patworks.preprocessing.internal.searchSmoothingLambda( ...
                    X, obj.LambdaGrid, obj.Lambda, false, obj.smootherAt(), ones(1, size(X, 2)));
                return
            end
            rhs = obj.Basis_.' * X.';
            if ~isempty(obj.Lower_)
                coefficients = obj.Lower_.' \ (obj.Lower_ \ rhs);
            else
                coefficients = obj.System_ \ rhs;
            end
            Y = (obj.Basis_ * coefficients).';
        end

        function handle = smootherAt(obj)
            basis = obj.Basis_;
            values = obj.BasisValues_;
            first = obj.FirstBasis_;
            gram = obj.Gram_;
            penalty = obj.Penalty_;
            bandwidth = max(obj.Degree, obj.Order);
            handle = @(lambda, X) psplineAt(lambda, X, basis, values, first, gram, penalty, bandwidth);
        end
    end
end

function [Z, leverage] = psplineAt(lambda, X, basis, values, first, gram, penalty, bandwidth)
    [lowerFactor, status] = chol(gram + lambda * penalty, 'lower');
    if status ~= 0
        % Not positive definite at this lambda: rule it out.
        Z = X;
        leverage = ones(1, size(X, 2));
        return
    end
    coefficients = lowerFactor.' \ (lowerFactor \ (basis.' * X.'));
    Z = (basis * coefficients).';
    band = patworks.preprocessing.internal.bandedSelectedInverse(lowerFactor, bandwidth);
    % h_i = sum_r sum_s N(i,r) N(i,s) inv(A)(first_i+r, first_i+s)
    nTerms = size(values, 2);
    leverage = zeros(size(values, 1), 1);
    for r = 1:nTerms
        for s = 1:nTerms
            low = first + min(r, s) - 1;
            offset = abs(r - s);
            leverage = leverage + values(:, r) .* values(:, s) .* band(low, offset + 1);
        end
    end
    leverage = leverage.';
end
