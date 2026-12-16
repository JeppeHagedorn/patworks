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
    %   result = patworks.monitoring.kalmanFilter(Z, F, H, Q, R, x0, P0, ...
    %   Times=t, InitialTime=t0) filters rows at irregular times. F and Q
    %   are then function handles of the interval dt in seconds (F = @(dt)
    %   ..., Q = @(dt) ...; one of them may stay a matrix), evaluated once
    %   per step with dt = t(k) - t(k-1) and, for the first row,
    %   dt = t(1) - t0. patworks.monitoring.kalmanModel returns F and Q of
    %   a random walk or a constant-velocity model.
    %
    %   Inputs:
    %       Z  - observations, T-by-m (one row per step, one column per
    %            channel). NaN marks a missing value. A row with every value
    %            missing is not corrected (prediction only); a partially
    %            missing row is corrected with its observed channels only
    %            (the matching rows of H and rows and columns of R).
    %       F  - state transition, n-by-n, or (with Times) a function
    %            handle F(dt) returning it for an interval of dt seconds
    %       H  - observation matrix, m-by-n
    %       Q  - process noise covariance, n-by-n, symmetric positive
    %            semidefinite, or (with Times) a function handle Q(dt)
    %       R  - observation noise covariance, m-by-m, symmetric positive
    %            semidefinite
    %       x0 - state estimate BEFORE the first row of Z (a vector of n
    %            values): the first step predicts F*x0, then corrects it
    %            with Z(1,:)
    %       P0 - covariance of x0, n-by-n, symmetric positive semidefinite
    %
    %   Options:
    %       Tolerance   - relative tolerance of the symmetry and positive
    %                     semidefinite checks of Q, R and P0 (default
    %                     1e-10), also of every Q(dt). Inputs within it are
    %                     symmetrised before use.
    %       Times       - the time each row of Z represents (a vector of T
    %                     values: numbers in seconds, durations or
    %                     datetimes), finite and strictly increasing. Needs
    %                     F or Q as a function handle of dt, and InitialTime.
    %                     Not given: one row per fixed step.
    %       InitialTime - the time of x0 and P0, on the clock of Times
    %                     (required with Times, before Times(1)). To
    %                     continue a run, pass FinalState.Time.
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
    %                              (n-by-n) after the last row, and with
    %                              Times also Time (the last time, or
    %                              InitialTime when Z is empty). Pass them as
    %                              x0, P0 (and InitialTime) to continue with
    %                              the next rows: the continued run equals
    %                              one run over all rows exactly.
    %
    %   Notes:
    %       The covariance correction uses the Joseph form
    %       (I-K*H)*P*(I-K*H)' + K*R*K', which stays symmetric positive
    %       semidefinite under round-off, and every covariance is
    %       symmetrised. The gain comes from a Cholesky solve with the
    %       innovation covariance; no matrix is inverted. Noises are assumed
    %       independent of each other and over time, and H and R are
    %       constant. Without Times, F and Q are constant matrices and every
    %       row is one fixed step (a missing step is a row of NaN). With
    %       Times, F(dt) and Q(dt) are checked at every step (size, finite,
    %       Q(dt) symmetric positive semidefinite); constant F and Q with
    %       Times are rejected, because they would ignore the intervals.
    %       Numeric Times are seconds (the handles receive dt in the unit
    %       of the numbers); durations and datetimes are converted to
    %       seconds. An observation updates the step of its row: give it
    %       the time it represents (when the sample was taken), not the
    %       time the result became available. Delayed or out-of-sequence
    %       assays are not handled (re-run from an earlier FinalState).
    %       There is no smoothing, noise estimation or nonlinear (extended,
    %       unscented) filtering. Q and R are choices: tune them on
    %       development runs and check them on independent later runs.
    %       Errors: patworks:monitoring:KalmanDimensions (sizes),
    %       KalmanCovariance (Q, Q(dt), R or P0 not symmetric positive
    %       semidefinite), KalmanObservations (Inf in Z),
    %       KalmanSingularInnovation (innovation covariance not positive
    %       definite), KalmanNonFinite (the prediction overflowed),
    %       KalmanModel (F or Q neither a matrix nor a handle, or a handle
    %       returning a wrong size or non-finite value), KalmanTimes
    %       (Times of the wrong class, size or clock, non-finite, or not
    %       matched with handles), KalmanTimeOrder (not strictly
    %       increasing) and KalmanInitialTime (missing with Times, or given
    %       without them).
    %       Guide: docs/MONITORING.md. Design: docs/design/KALMAN_FILTER.md.
    %
    %   References:
    %       Kalman, R. E. (1960). A new approach to linear filtering and
    %       prediction problems. Journal of Basic Engineering, 82(1), 35-45.
    %       Bucy, R. S. and Joseph, P. D. (1968). Filtering for Stochastic
    %       Processes with Applications to Guidance. Interscience (the Joseph
    %       form of the covariance update).
    %       Bar-Shalom, Y., Li, X. R. and Kirubarajan, T. (2001). Estimation
    %       with Applications to Tracking and Navigation. Wiley (discretised
    %       continuous-time models, section 6.2).
    %
    %   Example:
    %       t = (1:80)';
    %       z = 2 + (t > 40) + 0.2 * sin(2.7 * t);      % a step at row 41
    %       z(55:60) = NaN;                              % a measurement gap
    %       r = patworks.monitoring.kalmanFilter(z, 1, 1, 0.01, 0.04, 2, 1);
    %       fprintf("Estimate %.2f, SD %.3f after the gap\n", r.State(61), ...
    %           sqrt(r.Covariance(1, 1, 61)));
    %
    %       % Irregular times (seconds) with a random-walk model:
    %       times = cumsum([1; 0.5; 2; 0.25; 6; 1]);
    %       [Ft, Qt] = patworks.monitoring.kalmanModel("randomWalk", 0.01);
    %       s = patworks.monitoring.kalmanFilter([2.1; 1.9; 2.0; 2.2; 3.1; 2.9], ...
    %           Ft, 1, Qt, 0.04, 2, 1, Times=times, InitialTime=0);
    %       disp([times s.State sqrt(squeeze(s.Covariance))])
    %
    %   See also patworks.monitoring.kalmanModel,
    %       patworks.monitoring.movingBlockSD,
    %       patworks.monitoring.ResidualControlChart,
    %       patworks.monitoring.replayReferenceRun
    arguments
        Z (:,:) double {mustBeReal}
        F
        H (:,:) double {mustBeReal, mustBeFinite}
        Q
        R (:,:) double {mustBeReal, mustBeFinite}
        x0 double {mustBeReal, mustBeFinite, mustBeVector}
        P0 (:,:) double {mustBeReal, mustBeFinite}
        options.Tolerance (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 1e-10
        options.Times
        options.InitialTime
    end
    [F, functionF] = modelInput(F, "F");
    [Q, functionQ] = modelInput(Q, "Q");
    x = x0(:);
    n = numel(x);
    m = size(H, 1);
    if ~functionF
        checkSize(F, [n n], "F", "n-by-n, with n = numel(x0) = " + n);
    end
    if m < 1 || size(H, 2) ~= n
        error('patworks:monitoring:KalmanDimensions', ...
            'H must be m-by-n with m >= 1 and n = numel(x0) = %d; it is %d-by-%d.', ...
            n, size(H, 1), size(H, 2));
    end
    if ~functionQ
        checkSize(Q, [n n], "Q", "n-by-n, with n = numel(x0) = " + n);
    end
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
    T = size(Z, 1);
    timed = isfield(options, 'Times');
    if timed ~= isfield(options, 'InitialTime')
        if timed
            error('patworks:monitoring:KalmanInitialTime', ...
                'InitialTime (the time of x0 and P0) is required with Times.');
        end
        error('patworks:monitoring:KalmanInitialTime', ...
            'InitialTime is used only with Times.');
    end
    timeVarying = functionF || functionQ;
    if timeVarying && ~timed
        error('patworks:monitoring:KalmanTimes', ...
            'F or Q as a function of the interval dt needs Times and InitialTime.');
    end
    if timed && ~timeVarying
        error('patworks:monitoring:KalmanTimes', ...
            ['Times needs F or Q as a function handle of the interval dt (see ' ...
            'patworks.monitoring.kalmanModel); constant F and Q would ignore the intervals.']);
    end
    if timed
        [interval, finalTime] = timeIntervals(options.Times, options.InitialTime, T);
    end
    tolerance = options.Tolerance;
    if ~functionQ
        Q = checkedCovariance(Q, "Q", tolerance);
    end
    R = checkedCovariance(R, "R", tolerance);
    P = checkedCovariance(P0, "P0", tolerance);

    priorState = zeros(T, n);
    priorCovariance = zeros(n, n, T);
    state = zeros(T, n);
    covariance = zeros(n, n, T);
    innovation = NaN(T, m);
    innovationCovariance = NaN(m, m, T);
    gain = zeros(n, m, T);
    updated = false(T, 1);
    identity = eye(n);
    Fk = F;
    Qk = Q;
    for k = 1:T
        if timeVarying
            % The model of this interval.
            dt = interval(k);
            if functionF
                Fk = modelOutput(F(dt), n, "F", k, dt);
            end
            if functionQ
                Qk = checkedCovariance(modelOutput(Q(dt), n, "Q", k, dt), ...
                    sprintf('Q(dt) at step %d (dt = %g s)', k, dt), tolerance);
            end
        end
        % Predict.
        x = Fk * x;
        P = Fk * P * Fk.' + Qk;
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

    finalState = struct('State', x, 'Covariance', P);
    if timed
        finalState.Time = finalTime;
    end
    result = struct('PriorState', priorState, 'PriorCovariance', priorCovariance, ...
        'State', state, 'Covariance', covariance, 'Innovation', innovation, ...
        'InnovationCovariance', innovationCovariance, 'Gain', gain, 'Updated', updated, ...
        'FinalState', finalState);
end

function [A, isFunction] = modelInput(A, name)
    % F or Q: a function handle of dt, or a real finite numeric matrix
    % (validated and converted as the former arguments block did).
    isFunction = isa(A, 'function_handle');
    if isFunction
        return
    end
    if ~(isnumeric(A) || islogical(A))
        error('patworks:monitoring:KalmanModel', ...
            '%s must be a numeric matrix or a function handle of the interval dt.', name);
    end
    mustBeReal(A);
    mustBeFinite(A);
    A = double(A);
end

function A = modelOutput(A, n, name, k, dt)
    % The value of F(dt) or Q(dt): a real, finite n-by-n matrix.
    if ~(isnumeric(A) || islogical(A)) || ~isreal(A) || ~isequal(size(A), [n n]) || ...
            ~all(isfinite(A), 'all')
        error('patworks:monitoring:KalmanModel', ...
            '%s(dt) at step %d (dt = %g s) must return a real, finite %d-by-%d matrix; it returned a %s %s.', ...
            name, k, dt, n, n, char(join(string(size(A)), "-by-")), class(A));
    end
    A = double(A);
end

function [interval, finalTime] = timeIntervals(times, origin, T)
    % Intervals dt(k) = t(k) - t(k-1) in seconds, with t(0) = ORIGIN.
    if ~((isnumeric(times) && isreal(times)) || isduration(times) || isdatetime(times)) || ...
            numel(times) ~= T || (T > 0 && ~isvector(times))
        error('patworks:monitoring:KalmanTimes', ...
            'Times must be a numeric, duration or datetime vector with one value per row of Z (%d).', T);
    end
    if ~isscalar(origin)
        error('patworks:monitoring:KalmanInitialTime', ...
            'InitialTime must be a single time (the time of x0 and P0).');
    end
    if isnumeric(times)
        sameClock = isnumeric(origin) && isreal(origin);
    elseif isduration(times)
        sameClock = isduration(origin);
    else
        sameClock = isdatetime(origin) && isempty(times.TimeZone) == isempty(origin.TimeZone);
    end
    if ~sameClock
        error('patworks:monitoring:KalmanTimes', ...
            ['InitialTime must use the clock of Times (numbers, durations, or datetimes ' ...
            'all with or all without a time zone).']);
    end
    times = reshape(times, [], 1);
    if isnumeric(times)
        interval = diff([double(origin); double(times)]);
    else
        interval = seconds(diff([origin; times]));
    end
    if ~all(isfinite(interval))
        error('patworks:monitoring:KalmanTimes', ...
            'Times and InitialTime must be finite (no NaN, NaT or Inf).');
    end
    bad = find(interval <= 0, 1);
    if ~isempty(bad)
        error('patworks:monitoring:KalmanTimeOrder', ...
            ['Times must be strictly increasing and after InitialTime; row %d is %g s ' ...
            'after the previous time.'], bad, interval(bad));
    end
    if T > 0
        finalTime = times(end);
    else
        finalTime = origin;
    end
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
