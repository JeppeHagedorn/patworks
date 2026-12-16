function result = kalmanFilter(Z, F, H, Q, R, x0, P0, options)
    %kalmanFilter - Filter a time series with a discrete linear Kalman filter
    %   result = patworks.monitoring.kalmanFilter(Z, F, H, Q, R, x0, P0) runs
    %   the causal Kalman filter of the linear model
    %
    %       x(k) = F*x(k-1) + w(k),   w ~ N(0, Q)    (state, n-by-1)
    %       z(k) = H*x(k)   + v(k),   v ~ N(0, R)    (observation, m-by-1)
    %
    %   over the rows of Z, one row per step at a fixed sampling interval.
    %   At every step it predicts the state from the previous estimate, then
    %   corrects the prediction with the observed values of that row. Each
    %   estimate uses only the rows up to its own.
    %
    %   Inputs:
    %       Z  - observations, T-by-m (one row per step, one column per
    %            channel). NaN marks a missing value. A row with every value
    %            missing is not corrected (prediction only); a partially
    %            missing row is corrected with its observed channels only
    %            (the matching rows of H and rows and columns of R).
    %       F  - state transition, n-by-n
    %       H  - observation matrix, m-by-n
    %       Q  - process noise covariance, n-by-n, symmetric positive
    %            semidefinite
    %       R  - observation noise covariance, m-by-m, symmetric positive
    %            semidefinite
    %       x0 - state estimate BEFORE the first row of Z (a vector of n
    %            values): the first step predicts F*x0, then corrects it
    %            with Z(1,:)
    %       P0 - covariance of x0, n-by-n, symmetric positive semidefinite
    %
    %   Options:
    %       Tolerance - relative tolerance of the symmetry and positive
    %                   semidefinite checks of Q, R and P0 (default 1e-10).
    %                   Inputs within it are symmetrised before use.
    %
    %   Result (struct):
    %       PriorState           - predicted state before each correction,
    %                              T-by-n
    %       PriorCovariance      - its covariance, n-by-n-by-T
    %       State                - estimate after each correction, T-by-n
    %       Covariance           - its covariance, n-by-n-by-T
    %       Innovation           - observed minus predicted observation,
    %                              T-by-m (NaN for missing channels)
    %       InnovationCovariance - its covariance, m-by-m-by-T (NaN rows and
    %                              columns for missing channels)
    %       Gain                 - Kalman gain, n-by-m-by-T (zero columns for
    %                              missing channels)
    %       Updated              - true where the row had at least one
    %                              observed value, T-by-1
    %       FinalState           - struct with State (n-by-1) and Covariance
    %                              (n-by-n) after the last row. Pass them as
    %                              x0 and P0 to continue with the next rows:
    %                              the continued run equals one run over all
    %                              rows exactly.
    %
    %   Notes:
    %       The covariance correction uses the Joseph form
    %       (I-K*H)*P*(I-K*H)' + K*R*K', which stays symmetric positive
    %       semidefinite under round-off, and every covariance is
    %       symmetrised. The gain comes from a Cholesky solve with the
    %       innovation covariance; no matrix is inverted. Noises are assumed
    %       independent of each other and over time, and F, H, Q and R are
    %       constant. Irregular sampling is not supported: put the series on
    %       a fixed grid first (a missing step is a row of NaN). An
    %       observation updates the step of its row; a delayed assay must be
    %       placed on the row of the time it represents. There is no
    %       smoothing, noise estimation or nonlinear (extended, unscented)
    %       filtering. Q and R are choices: tune them on development runs
    %       and check them on independent later runs.
    %       Errors: patworks:monitoring:KalmanDimensions (sizes),
    %       KalmanCovariance (Q, R or P0 not symmetric positive
    %       semidefinite), KalmanObservations (Inf in Z),
    %       KalmanSingularInnovation (innovation covariance not positive
    %       definite) and KalmanNonFinite (the prediction overflowed).
    %       Guide: docs/MONITORING.md. Design: docs/design/KALMAN_FILTER.md.
    %
    %   References:
    %       Kalman, R. E. (1960). A new approach to linear filtering and
    %       prediction problems. Journal of Basic Engineering, 82(1), 35-45.
    %       Bucy, R. S. and Joseph, P. D. (1968). Filtering for Stochastic
    %       Processes with Applications to Guidance. Interscience (the Joseph
    %       form of the covariance update).
    %
    %   Example:
    %       t = (1:80)';
    %       z = 2 + (t > 40) + 0.2 * sin(2.7 * t);      % a step at row 41
    %       z(55:60) = NaN;                              % a measurement gap
    %       r = patworks.monitoring.kalmanFilter(z, 1, 1, 0.01, 0.04, 2, 1);
    %       fprintf("Estimate %.2f, SD %.3f after the gap\n", r.State(61), ...
    %           sqrt(r.Covariance(1, 1, 61)));
    %
    %   See also patworks.monitoring.movingBlockSD,
    %       patworks.monitoring.ResidualControlChart,
    %       patworks.monitoring.replayReferenceRun
    arguments
        Z (:,:) double {mustBeReal}
        F (:,:) double {mustBeReal, mustBeFinite}
        H (:,:) double {mustBeReal, mustBeFinite}
        Q (:,:) double {mustBeReal, mustBeFinite}
        R (:,:) double {mustBeReal, mustBeFinite}
        x0 double {mustBeReal, mustBeFinite, mustBeVector}
        P0 (:,:) double {mustBeReal, mustBeFinite}
        options.Tolerance (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 1e-10
    end
    x = x0(:);
    n = numel(x);
    m = size(H, 1);
    checkSize(F, [n n], "F", "n-by-n, with n = numel(x0) = " + n);
    if m < 1 || size(H, 2) ~= n
        error('patworks:monitoring:KalmanDimensions', ...
            'H must be m-by-n with m >= 1 and n = numel(x0) = %d; it is %d-by-%d.', ...
            n, size(H, 1), size(H, 2));
    end
    checkSize(Q, [n n], "Q", "n-by-n, with n = numel(x0) = " + n);
    checkSize(R, [m m], "R", "m-by-m, with m = size(H,1) = " + m);
    checkSize(P0, [n n], "P0", "n-by-n, with n = numel(x0) = " + n);
    if size(Z, 2) ~= m
        error('patworks:monitoring:KalmanDimensions', ...
            'Z must have one column per row of H (%d); it has %d.', m, size(Z, 2));
    end
    if any(isinf(Z), 'all')
        error('patworks:monitoring:KalmanObservations', ...
            'Z must not contain Inf; mark missing values with NaN.');
    end
    tolerance = options.Tolerance;
    Q = checkedCovariance(Q, "Q", tolerance);
    R = checkedCovariance(R, "R", tolerance);
    P = checkedCovariance(P0, "P0", tolerance);

    T = size(Z, 1);
    priorState = zeros(T, n);
    priorCovariance = zeros(n, n, T);
    state = zeros(T, n);
    covariance = zeros(n, n, T);
    innovation = NaN(T, m);
    innovationCovariance = NaN(m, m, T);
    gain = zeros(n, m, T);
    updated = false(T, 1);
    identity = eye(n);
    for k = 1:T
        % Predict.
        x = F * x;
        P = F * P * F.' + Q;
        P = (P + P.') / 2;
        if ~all(isfinite(P), 'all') || ~all(isfinite(x))
            error('patworks:monitoring:KalmanNonFinite', ...
                'The predicted state or covariance at step %d is not finite.', k);
        end
        priorState(k, :) = x.';
        priorCovariance(:, :, k) = P;

        % Correct with the observed channels of this row.
        observed = ~isnan(Z(k, :));
        if any(observed)
            Hk = H(observed, :);
            Rk = R(observed, observed);
            e = Z(k, observed).' - Hk * x;
            HP = Hk * P;
            S = HP * Hk.' + Rk;
            S = (S + S.') / 2;
            [U, flag] = chol(S);
            if flag ~= 0 || rcond(S) < eps
                error('patworks:monitoring:KalmanSingularInnovation', ...
                    'The innovation covariance at step %d is not positive definite (check R and P0).', k);
            end
            K = (U \ (U.' \ HP)).';          % P*H'/S, with S = U'*U
            A = identity - K * Hk;
            P = A * P * A.' + K * Rk * K.';
            P = (P + P.') / 2;
            x = x + K * e;
            innovation(k, observed) = e.';
            innovationCovariance(observed, observed, k) = S;
            gain(:, observed, k) = K;
            updated(k) = true;
        end
        state(k, :) = x.';
        covariance(:, :, k) = P;
    end

    result = struct('PriorState', priorState, 'PriorCovariance', priorCovariance, ...
        'State', state, 'Covariance', covariance, 'Innovation', innovation, ...
        'InnovationCovariance', innovationCovariance, 'Gain', gain, 'Updated', updated, ...
        'FinalState', struct('State', x, 'Covariance', P));
end

function checkSize(A, expected, name, description)
    if ~isequal(size(A), expected)
        error('patworks:monitoring:KalmanDimensions', '%s must be %s; it is %d-by-%d.', ...
            name, description, size(A, 1), size(A, 2));
    end
end

function A = checkedCovariance(A, name, tolerance)
    % Symmetric within TOLERANCE of the largest entry and positive
    % semidefinite within TOLERANCE of the largest eigenvalue; symmetrised.
    scale = max(abs(A), [], 'all');
    if max(abs(A - A.'), [], 'all') > tolerance * scale
        error('patworks:monitoring:KalmanCovariance', ...
            '%s must be a symmetric covariance matrix.', name);
    end
    A = (A + A.') / 2;
    lambda = eig(A);
    if min(lambda) < -tolerance * max(abs(lambda))
        error('patworks:monitoring:KalmanCovariance', ...
            '%s must be positive semidefinite; its smallest eigenvalue is %g.', ...
            name, min(lambda));
    end
end
