function model = svrDualFit(X, y, settings)
    %svrDualFit - Solve one epsilon-SVR or nu-SVR dual with the WSS2 solver
    %   MODEL = svrDualFit(X, Y, SETTINGS) fits support vector regression of
    %   the response vector Y on rows X. SETTINGS.Type is "epsilon"
    %   (Vapnik 1995; tube half-width SETTINGS.Epsilon, penalty
    %   SETTINGS.BoxConstraint) or "nu" (Schölkopf et al. 2000; SETTINGS.Nu
    %   replaces Epsilon, which is then found by the fit). The dual has two
    %   variables per sample (alpha, alpha*), labelled +1 and -1, sharing one
    %   kernel cache (Chang & Lin 2011, sections 2.3-2.4). The model is
    %   f(x) = K(x,SV)*Coefficients + Bias with Coefficients = alpha - alpha*.
    %
    %   See also patworks.internal.kernel.smoSolve
    n = size(X, 1);
    y = double(y(:));
    C = settings.BoxConstraint;
    labels = [ones(n, 1); -ones(n, 1)];
    bound = C * ones(2 * n, 1);
    solverSettings = struct('Kernel', settings.Kernel, 'KernelScale', settings.KernelScale, ...
        'Degree', settings.Degree, 'Coef0', settings.Coef0, ...
        'Tolerance', settings.Tolerance, 'MaxIterations', settings.MaxIterations, ...
        'CacheSizeMB', settings.CacheSizeMB, 'Formulation', "standard");
    if settings.Type == "nu"
        remaining = C * settings.Nu * n / 2;
        start = zeros(n, 1);
        for row = 1:n
            start(row) = min(remaining, C);
            remaining = remaining - start(row);
        end
        start = [start; start];
        linear = [-y; y];
        solverSettings.Formulation = "nu";
    else
        start = zeros(2 * n, 1);
        linear = [settings.Epsilon - y; settings.Epsilon + y];
    end
    solution = patworks.internal.kernel.smoSolve( ...
        X, [(1:n).'; (1:n).'], labels, linear, bound, start, solverSettings);
    alpha = solution.Alpha(1:n);
    alphaStar = solution.Alpha(n + 1:end);
    coefficient = alpha - alphaStar;
    bias = -solution.Rho;
    epsilon = settings.Epsilon;
    if settings.Type == "nu"
        epsilon = -solution.R;
    end
    if any(~isfinite([coefficient; bias; epsilon]))
        error('patworks:regression:NumericalRange', ...
            'SVR arithmetic exceeded numeric range; rescale inputs or BoxConstraint.');
    end
    support = find(coefficient ~= 0);
    bounded = nnz(abs(coefficient) >= C);
    convergence = struct('Converged', solution.Converged, ...
        'KKTResidual', solution.MaximalViolation, 'Iterations', solution.Iterations, ...
        'StopReason', solution.StopReason, 'DualObjective', -solution.Objective, ...
        'SupportVectorCount', numel(support), 'BoundedSupportVectorCount', bounded, ...
        'KernelCacheBytes', solution.KernelCacheBytes, 'Solver', solution.Solver, ...
        'Type', string(settings.Type));
    weightVector = [];
    if settings.Kernel == "linear"
        weightVector = X.' * coefficient;
    end
    model = struct('SupportVectors', X(support, :), 'Coefficients', coefficient(support), ...
        'SupportIndices', support, 'Bias', bias, 'Epsilon', epsilon, ...
        'Alpha', alpha, 'AlphaStar', alphaStar, 'WeightVector', weightVector, ...
        'Convergence', convergence);
end
