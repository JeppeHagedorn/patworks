function [rotated, R, history, information] = orthomax(input, options)
    %orthomax - Rotate loadings (varimax and related) so components are easier to read
    %   [A,R,H,INFO] = patworks.decomposition.orthomax(LOADINGS) rotates the
    %   p-by-K LOADINGS by an orthogonal K-by-K matrix R (A = LOADINGS*R) that
    %   maximises the orthomax criterion, so each column loads strongly on
    %   fewer rows (Clarkson-Jennrich 1988 planar rotations). H is the
    %   criterion per sweep and INFO holds Converged, Iterations and
    %   StopReason (also as TerminationReason). Given a fitted PCA or RotatedPCA, it returns a RotatedPCA;
    %   given a fitted PLS, PLSDA or PCR, a RotatedPredictor; given a fitted
    %   Pipeline, the pipeline with its last step rotated. Use it to
    %   interpret components; the rotated set spans the same subspace.
    %
    %   Options:
    %       Method        - "varimax" (default; gamma 1), "quartimax" (0),
    %                       "equamax" (K/2) or "parsimax"
    %       Gamma         - orthomax weight, overrides Method ([])
    %       Normalize     - Kaiser normalization of rows during the
    %                       optimisation (false)
    %       Tolerance     - relative change of the criterion to stop (1e-6)
    %       MaxIterations - sweeps over all column pairs (1000)
    %
    %   Notes:
    %       Every rotated column gets the sign that makes its large loadings
    %       positive. The components of a fitted PCA, RotatedPCA or PCR are
    %       ordered by the variance of their rotated scores, largest first.
    %       Those of a PLS or PLSDA, and the columns of a LOADINGS matrix,
    %       are ordered by sum of squared loadings. Equal values (to 10
    %       digits) keep the order before the rotation. PCA loadings given
    %       as a matrix all have sum of squares 1, so they keep it: rotate
    %       the fitted model for the order by variance.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       pca = fit(patworks.decomposition.PCA(NumComponents=3), d.role("calibration"));
    %       [A, R, ~, info] = patworks.decomposition.orthomax(pca.XLoadings);
    %       disp(R), disp(info.StopReason)
    %
    %   See also patworks.decomposition.RotatedPCA,
    %   patworks.decomposition.RotatedPredictor, patworks.decomposition.SparsePCA
    arguments
        input
        options.Method {mustBeTextScalar, mustBeMember(options.Method, ["varimax", "quartimax", "equamax", "parsimax"])} = "varimax"
        options.Gamma = []
        options.Normalize (1,1) {mustBeA(options.Normalize, 'logical')} = false
        options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-6
        options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1000
    end

    if ~isnumeric(input)
        [rotated, R, history, information] = rotateFittedModel(input, options);
        return
    end

    A = patworks.internal.matrix(input);
    [n, k] = size(A);
    gamma = resolveGamma(options.Gamma, string(options.Method), n, k);
    original = A;
    scale = max(abs(A), [], 'all');
    if scale == 0
        scale = 1;
    end
    A = A / scale;
    criterionScale = scale;
    if options.Normalize
        lengths = vecnorm(A, 2, 2);
        lengths(lengths == 0) = 1;
        A = A ./ lengths;
        criterionScale = 1;
    end

    R = eye(k);
    value = objective(A, gamma);
    normalized = value;
    converged = k == 1 || all(A == 0, 'all');
    iterations = 0;
    reason = "criterion-tolerance";

    for iteration = 1:options.MaxIterations
        if converged
            break
        end
        previousA = A;
        priorR = R;
        priorValue = value;

        % Clarkson-Jennrich planar quartic maximization across all column pairs
        for first = 1:k - 1
            for second = first + 1:k
                x = A(:, first);
                y = A(:, second);
                u = x.^2 - y.^2;
                v = 2 * x .* y;
                centeredCross = sum(u .* v) - gamma * sum(u) * sum(v) / n;
                contrast = sum(u.^2 - v.^2) - gamma * (sum(u)^2 - sum(v)^2) / n;
                angle = atan2(2 * centeredCross, contrast) / 4;
                c = cos(angle);
                s = sin(angle);
                plane = [c, -s; s, c];
                pair = [first, second];
                A(:, pair) = A(:, pair) * plane;
                R(:, pair) = R(:, pair) * plane;
            end
        end

        value = objective(A, gamma);
        iterations = iteration;
        if value < priorValue - 64 * eps(max(abs([value, priorValue])))
            A = previousA;
            R = priorR;
            value = priorValue;
            reason = "roundoff-stagnation";
            converged = true;
        else
            converged = abs(value - priorValue) <= options.Tolerance * max(abs(value), eps);
        end
        normalized(end + 1) = value; %#ok<AGROW>
    end

    if ~converged
        reason = "iteration-limit";
    end

    rotated = original * R;
    order = largestFirst(rotated / scale);
    signs = sign(sum((rotated(:, order) / scale).^3, 1));
    signs(signs == 0) = 1;
    R = R(:, order) .* signs;
    rotated = original * R;
    if any(~isfinite(rotated), 'all')
        error('patworks:decomposition:OrthomaxRange', ...
            'Rotated values exceed numeric range; rescale loadings.');
    end

    history = normalized * criterionScale^4;
    information = struct('Method', string(options.Method), 'Gamma', gamma, ...
        'Normalize', options.Normalize, 'Converged', converged, 'Iterations', iterations, ...
        'StopReason', reason, 'TerminationReason', reason, 'CriterionHistory', history, ...
        'NormalizedCriterionHistory', normalized, 'CriterionScale', criterionScale, ...
        'Redistribution', "Author provenance retained; see third_party/KU_PROVENANCE_NOTICE.md");
end

function [rotated, R, history, info] = rotateFittedModel(input, options)
    if isa(input, 'patworks.Pipeline')
        if ~input.IsFitted
            error('patworks:estimator:NotFitted', 'Fit the PCA pipeline before rotation.');
        end
        steps = input.Steps;
        args = namedargs2cell(options);
        [steps{end}, R, history, info] = patworks.decomposition.orthomax(steps{end}, args{:});
        rotated = patworks.Pipeline.fromFittedSteps(steps);
        return
    end
    isPredictor = isa(input, 'patworks.regression.PLS') || ...
        isa(input, 'patworks.regression.PCR');
    isPCA = isa(input, 'patworks.decomposition.PCA') || ...
        isa(input, 'patworks.decomposition.RotatedPCA');
    if ~isPredictor && ~isPCA
        A = patworks.internal.matrix(input); %#ok<NASGU>
    end
    if ~input.IsFitted
        error('patworks:estimator:NotFitted', 'Fit the latent model before rotation.');
    end
    args = namedargs2cell(options);
    [~, R, history, info] = patworks.decomposition.orthomax(input.XLoadings, args{:});
    if ~isa(input, 'patworks.regression.PLS')
        % PCA and PCR loadings are orthonormal and stay so: their sums of
        % squares say nothing about the order. The variance of the rotated
        % scores does.
        T = double(input.XScores);
        R = R(:, largestFirst((T / max(abs(T), [], 'all')) * R));
    end
    if isPredictor
        rotated = patworks.decomposition.RotatedPredictor(input, R, RotationInfo=info);
    else
        rotated = patworks.decomposition.RotatedPCA.fromPCA(input, R, RotationInfo=info);
    end
end

function order = largestFirst(columns)
    % Columns by sum of squares, largest first. The sums are compared to 10
    % digits, so that the stable sort keeps the order of equal columns
    % instead of sorting their rounding errors.
    key = sum(columns.^2, 1);
    if max(key) > 0
        key = round(key / max(key), 10);
    end
    [~, order] = sort(key, 'descend');
end

function value = objective(A, gamma)
    value = sum(A.^4, 'all') - gamma / size(A, 1) * sum(sum(A.^2, 1).^2);
    if ~isfinite(value)
        error('patworks:decomposition:OrthomaxRange', ...
            'Criterion exceeds numeric range.');
    end
end

function gamma = resolveGamma(gamma, method, n, k)
    if isempty(gamma)
        switch method
            case "varimax"
                gamma = 1;
            case "quartimax"
                gamma = 0;
            case "equamax"
                gamma = k / 2;
            case "parsimax"
                gamma = 0;
                if n + k > 2
                    gamma = n * (k - 1) / (n + k - 2);
                end
        end
    elseif ~isnumeric(gamma) || ~isreal(gamma) || ~isscalar(gamma) || ~isfinite(gamma) || gamma < 0
        error('patworks:decomposition:OrthomaxGamma', ...
            'Gamma must be a finite nonnegative numeric scalar.');
    end
end
