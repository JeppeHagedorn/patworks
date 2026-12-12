function ellipse = scoreEllipse(scores, options)
    %scoreEllipse - Hotelling T² confidence ellipse of one or two score components
    %   E = patworks.outliers.scoreEllipse(T) returns the 95 % confidence
    %   ellipse of the first two columns of the calibration scores T
    %   (n-by-A, samples in rows, e.g. MODEL.XScores of a fitted PCA or
    %   PLS): the region in which a new sample from the calibration
    %   population falls with 95 % probability. Its boundary is the
    %   Hotelling T² limit for k = 2 components and a new sample,
    %   k(n²-1)/(n(n-k))·F^-1(Confidence; k, n-k), around the mean and the
    %   covariance (n-1 divisor) of the plotted calibration scores, so the
    %   ellipse is rotated when the scores are correlated (RotatedPCA,
    %   SparsePCA). Use it to draw the limit on a scores plot (what
    %   patworks.plot.scores draws) or to flag samples outside it; use
    %   patworks.outliers.HotellingT2 for the limit over every component.
    %
    %   E = scoreEllipse(T, Components=[I J], Confidence=C, Points=P)
    %   chooses the components (one or two), the level, and samples P
    %   (scores in the same columns as T) to test against the limit.
    %
    %   Options:
    %       Components  - one or two columns of T (default [1 2]); with one
    %                     the limit is an interval around the mean
    %       Confidence  - confidence level in (0,1) (default 0.95)
    %       Points      - m-by-A scores to test (default [] = none)
    %       NumVertices - points on the ellipse curve (default 241)
    %
    %   Output (struct):
    %       Components, Confidence
    %       Limit      - the T² limit for k = numel(Components) components
    %       Center     - 1-by-k mean of the calibration scores
    %       Covariance - k-by-k covariance of the calibration scores
    %       Radii      - 1-by-k half-extent along each component,
    %                    sqrt(Limit·variance)
    %       Curve      - the boundary: NumVertices-by-2 points [x y] for two
    %                    components, the interval [low; high] (2-by-1) for one
    %       Outside    - m-by-1 logical, true for each row of Points beyond
    %                    the limit (empty without Points)
    %
    %   Notes:
    %       The limit is for a new sample; calibration samples have a
    %       slightly lower exact limit (HotellingT2.CalibrationLimit).
    %       Guide: docs/DIAGNOSTICS.md.
    %
    %   References:
    %       Hotelling, H. (1931). The generalization of Student's ratio. Ann.
    %         Math. Stat. 2, 360-378.
    %       Tracy, N.D., Young, J.C. and Mason, R.L. (1992). Multivariate
    %         control charts for individual observations. J. Qual. Technol. 24,
    %         88-95.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.PCA(NumComponents=3), cal);
    %       test = transform(model, d.role("test"));
    %       e = patworks.outliers.scoreEllipse(model.XScores, Components=[1 3], Points=test);
    %       fprintf("%d of %d test samples outside the 95 %% ellipse\n", nnz(e.Outside), numel(e.Outside));
    %
    %   See also patworks.outliers.HotellingT2, patworks.plot.scores
    arguments
        scores {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        options.Components (1,:) double {mustBeInteger, mustBePositive} = [1 2]
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence, 0), ...
            mustBeLessThan(options.Confidence, 1)} = 0.95
        options.Points {mustBeNumeric, mustBeReal} = []
        options.NumVertices (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.NumVertices, 3)} = 241
    end
    if ~ismatrix(scores)
        error('patworks:outliers:ScoresSize', 'Scores must be an n-by-A matrix (samples in rows).');
    end
    scores = double(scores);
    c = options.Components;
    [n, A] = size(scores);
    k = numel(c);
    if k < 1 || k > 2
        error('patworks:outliers:EllipseComponents', 'Give one or two components.');
    end
    if any(c > A)
        error('patworks:outliers:Components', 'The scores have %d components.', A);
    end
    if n - k < 1
        error('patworks:outliers:TooFewSamples', ...
            'The confidence limit needs more calibration samples (%d) than components (%d).', n, k);
    end
    points = double(options.Points);
    if ~isempty(points) && (~ismatrix(points) || size(points, 2) < max(c))
        error('patworks:outliers:PointsSize', ...
            'Points must have the score columns of the calibration scores (at least %d).', max(c));
    end
    limit = k * (n^2 - 1) / (n * (n - k)) * ...
        patworks.outliers.internal.fQuantile(options.Confidence, k, n - k);
    center = mean(scores(:, c), 1);
    covariance = cov(scores(:, c));
    outside = false(size(points, 1), 1);
    if k == 1
        half = sqrt(limit * covariance);
        curve = [center - half; center + half];
        if ~isempty(points)
            outside = abs(points(:, c) - center) > half;
        end
    else
        [vectors, variances] = eig((covariance + covariance.') / 2, 'vector');
        theta = linspace(0, 2*pi, options.NumVertices);
        circle = [cos(theta); sin(theta)];
        curve = (center.' + vectors * (sqrt(limit * max(variances, 0)) .* circle)).';
        if ~isempty(points)
            centred = points(:, c) - center;
            outside = sum((centred / covariance) .* centred, 2) > limit;
        end
    end
    ellipse = struct('Components', c, 'Confidence', options.Confidence, 'Limit', limit, ...
        'Center', center, 'Covariance', covariance, 'Radii', sqrt(limit * diag(covariance)).', ...
        'Curve', curve, 'Outside', outside);
end
