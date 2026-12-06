classdef BackgroundFit < patworks.Transformer
    %BackgroundFit - Subtract a fitted amount of measured background spectra
    %   OBJ = patworks.preprocessing.BackgroundFit(Background=R) models each
    %   spectrum as R*a (one or more measured background spectra: glass,
    %   container, cuvette, solvent, fluorescence of the matrix) plus a smooth
    %   baseline plus the remainder, and subtracts the fitted background and
    %   baseline. The amounts a are fitted per spectrum with asymmetric
    %   weights, so points above the model (the sample's own peaks) count
    %   little and the background is not over-subtracted (asymmetric least
    %   squares, Eilers and Boelens 2005), and with a >= 0 by default. Use it
    %   when the background's shape is known but its amount varies;
    %   ReferenceBaseline subtracts a fixed or region-scaled reference, and
    %   EMSC models scatter relative to a reference.
    %
    %   Options:
    %       Background       - p-by-k (or k-by-p) measured background spectra,
    %                          one per column (required before fit)
    %       Baseline         - smooth baseline fitted with the background:
    %                          "polynomial" (default), "whittaker" or "none"
    %       Order            - polynomial degree for "polynomial" (default 2)
    %       Lambda           - stiffness for "whittaker" (default 1e6); must be
    %                          stiff enough not to absorb the background
    %       Asymmetry        - weight of points above the model, 0 to 1 (default
    %                          0.01); 0 ignores them, 0.5 is ordinary least squares
    %       NonNegativeScale - constrain the amounts a >= 0 (default true)
    %       RemoveBaseline   - subtract the baseline as well as the background
    %                          (default true); false subtracts only R*a
    %       MaxIterations    - reweighting iterations per spectrum (default 50)
    %
    %   Properties:
    %       BackgroundSpectra - the p-by-k backgrounds used
    %   [Z, DETAILS] = decompose(FITTED,X) also returns DETAILS.Scale (n-by-k
    %   amounts a), DETAILS.Background (n-by-p, R*a), DETAILS.Baseline (n-by-p)
    %   and DETAILS.Iterations (n-by-1).
    %
    %   Notes:
    %       Fit learns nothing from the spectra: the background is given, and
    %       fit only checks its size. Each spectrum is fitted on its own, so
    %       the step cannot leak between calibration and test. The polynomial
    %       runs over variable position scaled to [-1, 1]. A background as
    %       smooth as the baseline cannot be told apart from it.
    %       Eilers PHC, Boelens HFM (2005), Leiden University Medical Centre
    %       report (asymmetric least squares); Lawson CL, Hanson RJ (1974),
    %       Solving Least Squares Problems (non-negative amounts, lsqnonneg).
    %
    %   Example:
    %       x = linspace(-1, 1, 400);
    %       glass = exp(-((x + 0.2)/0.5).^2);             % measured empty-vial spectrum
    %       peaks = exp(-((x - 0.3)/0.02).^2);
    %       X = peaks + [0.8; 1.3]*glass + 0.1 + 0.05*x;
    %       step = patworks.preprocessing.BackgroundFit(Background=glass, Order=1, Asymmetry=0);
    %       [Z, details] = decompose(fit(step, X), X);
    %       disp(details.Scale.')                          % 0.8 and 1.3
    %
    %   See also ReferenceBaseline, EMSC, AsLS, PolynomialBaseline

    properties (SetAccess = private)
        Background = []
        Baseline = "polynomial"
        Order = 2
        Lambda = 1e6
        Asymmetry = 0.01
        NonNegativeScale = true
        RemoveBaseline = true
        MaxIterations = 50
        BackgroundSpectra = []
    end

    methods
        function obj = BackgroundFit(options)
            arguments
                options.Background {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Baseline {mustBeTextScalar, mustBeMember(options.Baseline, ["polynomial", "whittaker", "none"])} = "polynomial"
                options.Order (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Order, 15)} = 2
                options.Lambda (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e6
                options.Asymmetry (1,1) {mustBeNumeric, mustBeReal, mustBeNonnegative, mustBeLessThanOrEqual(options.Asymmetry, 1)} = 0.01
                options.NonNegativeScale (1,1) logical = true
                options.RemoveBaseline (1,1) logical = true
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 50
            end
            if ~ismatrix(options.Background)
                error('patworks:preprocessing:BackgroundSize', ...
                    'Background must be a vector or a matrix.');
            end
            obj.Background = double(options.Background);
            obj.Baseline = string(options.Baseline);
            obj.Order = double(options.Order);
            obj.Lambda = double(options.Lambda);
            obj.Asymmetry = double(options.Asymmetry);
            obj.NonNegativeScale = options.NonNegativeScale;
            obj.RemoveBaseline = options.RemoveBaseline;
            obj.MaxIterations = double(options.MaxIterations);
        end

        function [Z, details] = decompose(obj, X)
            %decompose - Corrected spectra with the fitted amounts and components
            X = obj.validateTransformInput(X);
            [Z, details] = obj.correctRows(X);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            % Nothing is learned from X: orient and check the given background.
            nFeatures = size(X, 2);
            R = obj.Background;
            if isempty(R)
                error('patworks:preprocessing:MissingBackground', ...
                    'Give the measured background spectra with Background=R.');
            end
            if isvector(R)
                R = R(:);
            elseif size(R, 1) ~= nFeatures && size(R, 2) == nFeatures
                R = R.';
            end
            if size(R, 1) ~= nFeatures
                error('patworks:preprocessing:BackgroundSize', ...
                    'Background must have one value per spectral variable (%d).', nFeatures);
            end
            if any(vecnorm(R, 2, 1) == 0)
                error('patworks:preprocessing:BackgroundSize', ...
                    'A background spectrum is all zeros.');
            end
            obj.BackgroundSpectra = R;
        end

        function Y = transformCore(obj, X)
            Y = obj.correctRows(X);
        end
    end

    methods (Access = private)
        function [Z, details] = correctRows(obj, X)
            [nRows, nFeatures] = size(X);
            R = obj.BackgroundSpectra;
            nBackgrounds = size(R, 2);
            scale = zeros(nRows, nBackgrounds);
            baseline = zeros(nRows, nFeatures);
            iterations = zeros(nRows, 1);
            switch obj.Baseline
                case "polynomial"
                    position = linspace(-1, 1, nFeatures).';
                    if nFeatures == 1
                        position = 0;
                    end
                    smoothBasis = position .^ (0:obj.Order);
                    penalty = [];
                case "whittaker"
                    smoothBasis = [];
                    penalty = obj.Lambda * ...
                        patworks.preprocessing.internal.whittakerPenalty(nFeatures, "sparse");
                otherwise
                    smoothBasis = zeros(nFeatures, 0);
                    penalty = [];
            end
            for row = 1:nRows
                [scale(row, :), baseline(row, :), iterations(row)] = fitSpectrum( ...
                    X(row, :).', R, smoothBasis, penalty, obj.Asymmetry, ...
                    obj.NonNegativeScale, obj.MaxIterations);
            end
            background = scale * R.';
            if obj.RemoveBaseline
                Z = X - background - baseline;
            else
                Z = X - background;
            end
            if nargout > 1
                details = struct('Scale', scale, 'Background', background, ...
                    'Baseline', baseline, 'Iterations', iterations);
            end
        end
    end
end

function [a, baseline, iteration] = fitSpectrum(y, R, smoothBasis, penalty, asymmetry, nonNegative, maxIterations)
    % Asymmetrically reweighted fit of y = R*a + baseline. Residuals within
    % round-off of zero count as "below", so a noise-free fit settles.
    nFeatures = numel(y);
    weights = ones(nFeatures, 1);
    deadband = 1e-10 * max(abs(y));
    baseline = zeros(nFeatures, 1);
    a = zeros(size(R, 2), 1);
    for iteration = 1:maxIterations
        if isempty(penalty)
            [a, baseline] = fitPolynomial(y, R, smoothBasis, weights, nonNegative);
        else
            [a, baseline] = fitWhittaker(y, R, penalty, weights, nonNegative);
        end
        residual = y - R * a - baseline;
        newWeights = repmat(1 - asymmetry, nFeatures, 1);
        newWeights(residual > deadband) = asymmetry;
        if isequal(newWeights, weights)
            break
        end
        weights = newWeights;
    end
    a = a.';
    baseline = baseline.';
end

function [a, baseline] = fitPolynomial(y, R, basis, weights, nonNegative)
    % Eliminate the free polynomial by weighted projection, solve for the
    % amounts (non-negative if asked), then recover the polynomial.
    root = sqrt(weights);
    Rw = R .* root;
    yw = y .* root;
    if isempty(basis)
        a = solveAmounts(Rw, yw, nonNegative);
        baseline = zeros(numel(y), 1);
        return
    end
    [Q, ~] = qr(basis .* root, 0);
    Rp = Rw - Q * (Q.' * Rw);
    yp = yw - Q * (Q.' * yw);
    a = solveAmounts(Rp, yp, nonNegative);
    coefficients = (basis .* root) \ (yw - Rw * a);
    baseline = basis * coefficients;
end

function [a, baseline] = fitWhittaker(y, R, penalty, weights, nonNegative)
    % min_a,z sum w (y - R a - z)^2 + lambda |D z|^2. For fixed a,
    % z = C \ (W (y - R a)) with C = W + lambda D'D; eliminating z leaves
    % (y - R a)' M (y - R a), M = W - W C^-1 W (banded solves only).
    nFeatures = numel(y);
    W = spdiags(weights, 0, nFeatures, nFeatures);
    C = W + penalty;
    [lowerFactor, status] = chol(C, 'lower');
    if status ~= 0
        error('patworks:preprocessing:SingularSystem', ...
            'The weighted Whittaker system is not positive definite; raise Asymmetry.');
    end
    solveC = @(v) lowerFactor.' \ (lowerFactor \ v);
    WR = R .* weights;
    Wy = y .* weights;
    MR = WR - weights .* solveC(WR);
    My = Wy - weights .* solveC(Wy);
    G = R.' * MR;
    G = (G + G.') / 2;
    h = R.' * My;
    [upperFactor, status] = chol(G);
    if status == 0
        a = solveAmounts(upperFactor, upperFactor.' \ h, nonNegative);
    else
        % Collinear backgrounds: fall back to the normal equations.
        a = solveAmounts(G, h, nonNegative);
    end
    baseline = solveC(weights .* (y - R * a));
end

function a = solveAmounts(A, b, nonNegative)
    if nonNegative
        a = lsqnonneg(A, b);
    else
        a = A \ b;
    end
end
