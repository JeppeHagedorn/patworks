function report = benchmarkSolverCandidates
    %benchmarkSolverCandidates - Compare Whittaker linear-system solvers
    %   REPORT = benchmarkSolverCandidates() checks and times native sparse
    %   Cholesky, cached decompositions, and a pentadiagonal LDL recurrence.
    %   Fixed systems use 2048 variables with one or 128 right-hand sides.
    %   Variable systems use 64 representative AirPls weight vectors.
    %   Results are written to artifacts/solver_candidates.json.
    %
    %   The variable-system case measures linear solves, not full AirPls
    %   convergence. All candidates must agree with the original sparse
    %   Cholesky helper within an absolute error of 1e-8 before timing.
    %
    %   See also timeit, decomposition, chol

    repositoryRoot = fileparts(fileparts(mfilename('fullpath')));
    addpath(repositoryRoot);
    nFeatures = 2048;
    lambda = 1e4;
    tolerance = 1e-8;
    solverNames = ["sparse_cholesky", "decomposition_chol", ...
        "decomposition_banded", "pentadiagonal_ldl"];
    penalty = patworks.preprocessing.internal.whittakerPenalty( ...
        nFeatures, "banded");
    scaledPenalty = lambda * penalty;
    mainDiagonal = full(diag(scaledPenalty));
    firstDiagonal = full(diag(scaledPenalty, -1));
    secondDiagonal = full(diag(scaledPenalty, -2));
    fixedWeights = ones(nFeatures, 1);
    fixedSystem = scaledPenalty + spdiags(fixedWeights, 0, ...
        nFeatures, nFeatures);
    systemBuildSeconds = timeit(@() buildSystem(scaledPenalty, fixedWeights));

    report.schemaVersion = 1;
    report.metadata = struct( ...
        'matlabVersion', string(version), ...
        'matlabRelease', string(version('-release')), ...
        'platform', string(computer), ...
        'blasVersion', string(version('-blas')), ...
        'maxComputationalThreads', maxNumCompThreads, ...
        'timingMethod', "Warmed timeit, one output, no parallel execution", ...
        'nFeatures', nFeatures, 'lambda', lambda, ...
        'solverConvention', "banded", ...
        'absoluteTolerance', tolerance, ...
        'inputFormulaVersion', 1, ...
        'fixedTimingScope', ...
            "Factor timings exclude system assembly. Cached solve timings exclude factorization. Factor-and-solve timings include both but exclude system assembly.", ...
        'variableTimingScope', ...
            "64 independently weighted systems. Native candidates include sparse diagonal assembly and factorization; LDL uses the equivalent three diagonal vectors. All candidates reuse the scaled penalty. This is not a full AirPls timing.", ...
        'notes', ...
            "No speed claim is made until these measured candidates pass correctness checks. Data construction, startup, and JSON I/O are excluded from timings.");

    sampleCounts = [1, 128];
    fixedRecords = cell(numel(sampleCounts), 1);
    for sizeIndex = 1:numel(sampleCounts)
        nSamples = sampleCounts(sizeIndex);
        X = makeSpectra(nSamples, nFeatures);
        rhs = X.' .* fixedWeights;
        expected = patworks.preprocessing.internal.solveWhittaker( ...
            X, fixedWeights, lambda, penalty, "banded").';
        candidateRecords = cell(numel(solverNames), 1);
        for solverIndex = 1:numel(solverNames)
            solverName = solverNames(solverIndex);
            factor = createFactor(solverName, fixedSystem, ...
                mainDiagonal + fixedWeights, firstDiagonal, secondDiagonal);
            actual = solveWithFactor(solverName, factor, rhs);
            maxError = checkAgreement(actual, expected, tolerance);
            factorSeconds = timeit(@() createFactor(solverName, ...
                fixedSystem, mainDiagonal + fixedWeights, ...
                firstDiagonal, secondDiagonal));
            cachedSolveSeconds = timeit(@() solveWithFactor( ...
                solverName, factor, rhs));
            factorAndSolveSeconds = timeit(@() factorAndSolve( ...
                solverName, fixedSystem, mainDiagonal + fixedWeights, ...
                firstDiagonal, secondDiagonal, rhs));
            candidateRecords{solverIndex} = struct( ...
                'name', solverName, 'maxAbsError', maxError, ...
                'factorSeconds', factorSeconds, ...
                'cachedSolveSeconds', cachedSolveSeconds, ...
                'factorAndSolveSeconds', factorAndSolveSeconds);
            fprintf(['Fixed %dx%d %-23s: factor=%.6gs, ' ...
                'cached solve=%.6gs, factor+solve=%.6gs, error=%.3g\n'], ...
                nSamples, nFeatures, solverName, factorSeconds, ...
                cachedSolveSeconds, factorAndSolveSeconds, maxError);
        end
        fixedRecords{sizeIndex} = struct( ...
            'nSamples', nSamples, 'nFeatures', nFeatures, ...
            'systemBuildSeconds', systemBuildSeconds, ...
            'candidates', vertcat(candidateRecords{:}));
    end
    report.fixedSystems = vertcat(fixedRecords{:});

    nVariableSystems = 64;
    X = makeSpectra(nVariableSystems, nFeatures);
    grid = linspace(-1, 1, nFeatures);
    sampleIndices = (1:nVariableSystems).';
    residualPattern = sin(13*pi*grid + 0.17*sampleIndices) + ...
        0.2*cos(3*pi*grid - 0.11*sampleIndices);
    variableWeights = exp(0.7*abs(residualPattern)) .* (residualPattern < 0);
    variableWeights(:, [1 end]) = 1;
    expected = zeros(size(X));
    for rowIndex = 1:nVariableSystems
        expected(rowIndex, :) = patworks.preprocessing.internal.solveWhittaker( ...
            X(rowIndex, :), variableWeights(rowIndex, :), ...
            lambda, penalty, "banded");
    end
    variableRecords = cell(numel(solverNames), 1);
    for solverIndex = 1:numel(solverNames)
        solverName = solverNames(solverIndex);
        actual = solveVariableSystems(solverName, X, variableWeights, ...
            scaledPenalty, mainDiagonal, firstDiagonal, secondDiagonal);
        maxError = checkAgreement(actual, expected, tolerance);
        totalSeconds = timeit(@() solveVariableSystems( ...
            solverName, X, variableWeights, scaledPenalty, ...
            mainDiagonal, firstDiagonal, secondDiagonal));
        variableRecords{solverIndex} = struct( ...
            'name', solverName, 'maxAbsError', maxError, ...
            'totalSeconds', totalSeconds, ...
            'secondsPerSystem', totalSeconds / nVariableSystems);
        fprintf('Variable %dx%d %-23s: total=%.6gs, error=%.3g\n', ...
            nVariableSystems, nFeatures, solverName, totalSeconds, maxError);
    end
    report.variableSystems = struct( ...
        'nSamples', nVariableSystems, 'nFeatures', nFeatures, ...
        'zeroWeightFraction', nnz(variableWeights == 0)/numel(variableWeights), ...
        'minWeight', min(variableWeights, [], 'all'), ...
        'maxWeight', max(variableWeights, [], 'all'), ...
        'candidates', vertcat(variableRecords{:}));

    outputDirectory = fullfile(repositoryRoot, 'artifacts');
    if ~isfolder(outputDirectory)
        mkdir(outputDirectory);
    end
    destination = fullfile(outputDirectory, 'solver_candidates.json');
    report.outputFile = destination;
    fileId = fopen(destination, 'w', 'n', 'UTF-8');
    if fileId < 0
        error('patworks:BenchmarkWriteFailed', ...
            'Cannot open the solver benchmark output file for writing.');
    end
    closeFile = onCleanup(@() fclose(fileId));
    fprintf(fileId, '%s\n', jsonencode(report, PrettyPrint=true));
    clear closeFile
    fprintf('Wrote %s\n', destination);
end

function systemMatrix = buildSystem(scaledPenalty, weights)
    count = numel(weights);
    systemMatrix = scaledPenalty + spdiags(weights, 0, count, count);
end

function factor = createFactor(name, systemMatrix, main, first, second)
    switch name
        case "sparse_cholesky"
            [lowerFactor, status] = chol(systemMatrix, 'lower');
            if status ~= 0
                error('patworks:preprocessing:SingularSystem', ...
                    'The Whittaker benchmark system is not positive definite.');
            end
            factor = struct('lower', lowerFactor, 'upper', lowerFactor.');
        case "decomposition_chol"
            factor = decomposition(systemMatrix, 'chol');
        case "decomposition_banded"
            factor = decomposition(systemMatrix, 'banded');
        case "pentadiagonal_ldl"
            factor = factorPentadiagonal(main, first, second);
    end
end

function solution = solveWithFactor(name, factor, rhs)
    switch name
        case "sparse_cholesky"
            solution = factor.upper \ (factor.lower \ rhs);
        case {"decomposition_chol", "decomposition_banded"}
            solution = factor \ rhs;
        case "pentadiagonal_ldl"
            solution = solvePentadiagonal(factor, rhs);
    end
end

function solution = factorAndSolve(name, systemMatrix, main, first, second, rhs)
    factor = createFactor(name, systemMatrix, main, first, second);
    solution = solveWithFactor(name, factor, rhs);
end

function Z = solveVariableSystems(name, X, weights, scaledPenalty, main, first, second)
    Z = zeros(size(X));
    for rowIndex = 1:size(X, 1)
        rowWeights = weights(rowIndex, :).';
        rhs = X(rowIndex, :).' .* rowWeights;
        if name == "pentadiagonal_ldl"
            systemMatrix = [];
        else
            systemMatrix = buildSystem(scaledPenalty, rowWeights);
        end
        solution = factorAndSolve(name, systemMatrix, ...
            main + rowWeights, first, second, rhs);
        Z(rowIndex, :) = solution.';
    end
end

function factor = factorPentadiagonal(main, first, second)
    %factorPentadiagonal - Factor a symmetric pentadiagonal SPD matrix
    count = numel(main);
    pivots = zeros(count, 1);
    lowerFirst = zeros(count, 1);
    lowerSecond = zeros(count, 1);
    pivots(1) = main(1);
    if ~(pivots(1) > 0 && isfinite(pivots(1)))
        error('patworks:preprocessing:SingularSystem', 'Nonpositive LDL pivot.');
    end
    if count >= 2
        lowerFirst(2) = first(1) / pivots(1);
        pivots(2) = main(2) - lowerFirst(2)^2 * pivots(1);
        if ~(pivots(2) > 0 && isfinite(pivots(2)))
            error('patworks:preprocessing:SingularSystem', 'Nonpositive LDL pivot.');
        end
    end
    for featureIndex = 3:count
        lowerSecond(featureIndex) = second(featureIndex - 2) / ...
            pivots(featureIndex - 2);
        lowerFirst(featureIndex) = (first(featureIndex - 1) - ...
            lowerSecond(featureIndex) * pivots(featureIndex - 2) * ...
            lowerFirst(featureIndex - 1)) / pivots(featureIndex - 1);
        pivots(featureIndex) = main(featureIndex) - ...
            lowerFirst(featureIndex)^2 * pivots(featureIndex - 1) - ...
            lowerSecond(featureIndex)^2 * pivots(featureIndex - 2);
        if ~(pivots(featureIndex) > 0 && isfinite(pivots(featureIndex)))
            error('patworks:preprocessing:SingularSystem', 'Nonpositive LDL pivot.');
        end
    end
    factor = struct('pivots', pivots, ...
        'first', lowerFirst, 'second', lowerSecond);
end

function solution = solvePentadiagonal(factor, rhs)
    %solvePentadiagonal - Apply unit-lower, diagonal, and upper solves
    count = numel(factor.pivots);
    solution = rhs;
    if count >= 2
        solution(2, :) = solution(2, :) - factor.first(2)*solution(1, :);
    end
    for featureIndex = 3:count
        solution(featureIndex, :) = solution(featureIndex, :) - ...
            factor.first(featureIndex)*solution(featureIndex - 1, :) - ...
            factor.second(featureIndex)*solution(featureIndex - 2, :);
    end
    solution = solution ./ factor.pivots;
    if count >= 2
        solution(end - 1, :) = solution(end - 1, :) - ...
            factor.first(end)*solution(end, :);
    end
    for featureIndex = count - 2:-1:1
        solution(featureIndex, :) = solution(featureIndex, :) - ...
            factor.first(featureIndex + 1)*solution(featureIndex + 1, :) - ...
            factor.second(featureIndex + 2)*solution(featureIndex + 2, :);
    end
end

function maxError = checkAgreement(actual, expected, tolerance)
    if ~isequal(size(actual), size(expected)) || any(~isfinite(actual), 'all')
        error('patworks:SolverCandidateMismatch', ...
            'A solver candidate returned invalid output.');
    end
    maxError = max(abs(actual - expected), [], 'all');
    assert(maxError < tolerance, 'patworks:SolverCandidateMismatch', ...
        'Solver candidate error %.6g exceeds the %.6g tolerance.', ...
        maxError, tolerance);
end

function X = makeSpectra(nSamples, nFeatures)
    grid = linspace(-1, 1, nFeatures);
    sampleIndices = (1:nSamples).';
    X = 2 + 0.2*sin(0.11*sampleIndices) + ...
        (0.8 + 0.4*sin(0.17*sampleIndices)) .* exp(-((grid + 0.32)/0.18).^2) + ...
        (0.9 + 0.3*cos(0.13*sampleIndices)) .* exp(-((grid - 0.37)/0.26).^2) + ...
        0.12*cos(0.07*sampleIndices).*grid + ...
        (0.06 + 0.02*sin(0.05*sampleIndices)).*grid.^2 + ...
        0.008*cos(0.23*sampleIndices).*cos(17*pi*grid);
end
