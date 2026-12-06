function model = svcDualFit(X, y, cost, settings)
    %svcDualFit - Solve one binary C-SVC or nu-SVC dual with the WSS2 solver
    %   MODEL = svcDualFit(X, Y, COST, SETTINGS) trains a binary support
    %   vector classifier on rows X with labels Y = +1/-1. SETTINGS.Type is
    %   "c" (C-SVC, Cortes & Vapnik 1995; per-row upper bounds COST) or "nu"
    %   (nu-SVC, Schölkopf et al. 2000, Neural Computation 12:1207;
    %   SETTINGS.Nu, COST ignored). The nu-SVC solution is rescaled by its
    %   margin r as in Chang & Lin (2011), so both types return the same
    %   decision function form f(x) = K(x,SV)*Coefficients + Bias and the
    %   same struct as svmBinaryFit.
    %
    %   See also patworks.internal.kernel.smoSolve, svmBinaryFit
    n = size(X, 1);
    y = double(y(:));
    solverSettings = struct('Kernel', settings.Kernel, 'KernelScale', settings.KernelScale, ...
        'Degree', settings.Degree, 'Coef0', settings.Coef0, ...
        'Tolerance', settings.Tolerance, 'MaxIterations', settings.MaxIterations, ...
        'CacheSizeMB', settings.CacheSizeMB, 'Formulation', "standard");
    if settings.Type == "nu"
        bound = ones(n, 1);
        start = zeros(n, 1);
        sums = settings.Nu * n / 2 * [1, 1];
        for row = 1:n
            side = 1 + (y(row) < 0);
            start(row) = min(1, sums(side));
            sums(side) = sums(side) - start(row);
        end
        solverSettings.Formulation = "nu";
        solution = patworks.internal.kernel.smoSolve( ...
            X, (1:n).', y, zeros(n, 1), bound, start, solverSettings);
        margin = solution.R;
        if ~(isfinite(margin) && margin > 0)
            margin = 1;
        end
        alpha = solution.Alpha / margin;
        bias = -solution.Rho / margin;
        upperBound = 1 / margin;
        objective = solution.Objective / margin^2;
    else
        bound = double(cost(:));
        solution = patworks.internal.kernel.smoSolve( ...
            X, (1:n).', y, -ones(n, 1), bound, zeros(n, 1), solverSettings);
        alpha = solution.Alpha;
        bias = -solution.Rho;
        upperBound = bound;
        margin = [];
        objective = solution.Objective;
    end

    coefficient = alpha .* y;
    support = find(alpha > 0);
    bounded = nnz(solution.Alpha >= bound & solution.Alpha > 0);
    convergence = struct('Converged', solution.Converged, ...
        'KKTResidual', solution.MaximalViolation, ...
        'EqualityResidual', abs(y.' * alpha), ...
        'DualObjective', -objective, 'Iterations', solution.Iterations, ...
        'StopReason', solution.StopReason, 'KernelCacheBytes', solution.KernelCacheBytes, ...
        'SupportVectorCount', numel(support), 'BoundedSupportVectorCount', bounded, ...
        'Solver', solution.Solver, 'Type', string(settings.Type), 'Margin', margin);
    if any(~isfinite([alpha; bias]))
        error('patworks:classification:NumericalRange', ...
            'SVM arithmetic exceeded numeric range; rescale inputs or costs.');
    end

    weightVector = [];
    if settings.Kernel == "linear"
        weightVector = X.' * coefficient;
    end
    if isscalar(upperBound)
        upperBound = repmat(upperBound, n, 1);
    end
    model = struct('SupportVectors', X(support, :), 'Coefficients', coefficient(support), ...
        'Alpha', alpha(support), 'SupportIndices', support, 'Bias', bias, ...
        'WeightVector', weightVector, 'Convergence', convergence, ...
        'UpperBound', upperBound(support));
end
