classdef MCR
    %MCR - Resolve pure spectra and concentrations from mixture spectra (MCR-ALS)
    %   OBJ = patworks.decomposition.MCR(NumComponents=K) creates an unfitted
    %   model; FITTED = fit(OBJ,X) factors the mixture spectra as X = C*S + E
    %   by alternating least squares with constraints (Tauler 1995): K pure
    %   spectra S (FITTED.Spectra) and their concentrations C
    %   (FITTED.CalibrationConcentrations). predict(FITTED,XNEW) estimates
    %   concentrations of new spectra with S fixed. Use it when the pure
    %   spectra are unknown (reaction monitoring, impurities); use CLS when
    %   you know them, and PCA when you only need an abstract summary.
    %
    %   Options:
    %       NumComponents            - number of species K (2), fewer than
    %                                  samples and variables
    %       ConcentrationNonnegative - C >= 0 (true); scalar or K-vector
    %       SpectrumNonnegative      - S >= 0 (true); scalar or K-vector
    %       Closure                  - each row of C sums to ClosureTotal (false)
    %       ClosureTotal             - the row sum under Closure (1)
    %       KnownSpectra             - up to K rows of known spectra; NaN
    %                                  entries are free, others held fixed ([])
    %       InitialSpectra           - K-by-p starting spectra ([] = random)
    %       NumStarts                - random starts; the best fit is kept (1)
    %       Seed                     - seed of the random starts (0)
    %       MaxIterations            - ALS iterations (200)
    %       Tolerance                - relative change of the fit to stop (1e-8)
    %       NJobs                    - parallel workers over starts ("auto")
    %
    %   Properties (after fit):
    %       Spectra                   - K-by-p resolved pure spectra
    %       CalibrationConcentrations - n-by-K concentrations of the fit data
    %       Converged, TerminationReason, NumIterations, ObjectiveHistory
    %       StartObjectives, SelectedStart - fit of each start and the winner
    %
    %   Methods: [C,D] = predict(FITTED,X) (D: Reconstruction, Residuals,
    %   QResiduals); diagnostics(X); reconstruct(X) (C*S);
    %   score(X,C,SampleWeights=W) (R² against known concentrations).
    %   fit takes no responses and accepts Metadata=M, which it ignores.
    %
    %   Notes:
    %       The solution is not unique: each component's scale can move
    %       between C and S, and other C and S may fit equally well
    %       (rotational ambiguity); constraints, KnownSpectra and Closure
    %       narrow it. Component order follows the start, not the data.
    %       No centring: X is modelled as measured.
    %       Guide: docs/MODELS.md (mixtures).
    %       RandomState= (option and property) is a deprecated alias of Seed.
    %       ConvergenceStatus (property) is a deprecated alias of TerminationReason.
    %
    %   Example:
    %       x = linspace(1000, 1600, 301);
    %       S = [exp(-((x-1200)/60).^2); exp(-((x-1400)/80).^2)];
    %       X = rand(20, 2)*S + 0.001*randn(20, 301);
    %       model = fit(patworks.decomposition.MCR(NumComponents=2, NumStarts=3), X);
    %       fprintf("Lack of fit %.2g %%\n", 100*norm(X - reconstruct(model, X), "fro")/norm(X, "fro"));
    %
    %   See also patworks.regression.CLS, patworks.regression.PACLS,
    %   patworks.multiway.PARAFAC, patworks.decomposition.PCA

    properties (SetAccess = private)
        NumComponents = 2
        InitialSpectra = []
        KnownSpectra = []
        ConcentrationNonnegative = true
        SpectrumNonnegative = true
        Closure = false
        ClosureTotal = 1
        MaxIterations = 200
        Tolerance = 1e-8
        Seed = 0
        NumStarts = 1
        NJobs = "auto"
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        Spectra = []
        CalibrationConcentrations = []
        ObjectiveHistory = []
        NormalizedObjectiveHistory = []
        NumIterations = 0
        Converged = false
        TerminationReason = "unfitted"
        StartObjectives = []
        NormalizedStartObjectives = []
        SelectedStart = 0
        Execution = struct()
    end

    methods
        function obj = MCR(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.InitialSpectra {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.KnownSpectra {mustBeNumeric,mustBeReal} = []
                options.ConcentrationNonnegative {mustBeA(options.ConcentrationNonnegative,'logical')} = true
                options.SpectrumNonnegative {mustBeA(options.SpectrumNonnegative,'logical')} = true
                options.Closure (1,1) {mustBeA(options.Closure,'logical')} = false
                options.ClosureTotal (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1
                options.MaxIterations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 200
                options.Tolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-8
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 0
                options.RandomState (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.RandomState,4294967295)}   % deprecated alias of Seed
                options.NumStarts (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.decomposition.MCR", 0);
            obj.NumComponents = double(options.NumComponents);
            obj.InitialSpectra = options.InitialSpectra;
            obj.KnownSpectra = options.KnownSpectra;
            obj.ConcentrationNonnegative = options.ConcentrationNonnegative;
            obj.SpectrumNonnegative = options.SpectrumNonnegative;
            obj.Closure = options.Closure;
            obj.ClosureTotal = double(options.ClosureTotal);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
            obj.Seed = double(options.Seed);
            obj.NumStarts = double(options.NumStarts);
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Resolve factors using current calibration samples only
            %   FITTED = FIT(OBJ,X,[],Metadata=M) estimates constrained C and S.
            %
            %   See also predict, diagnostics
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            if ~isempty(Y)
                error('patworks:decomposition:UnexpectedResponses', ...
                    'MCR fits a predictor block without response targets.');
            end
            % Responses stored in a SpectralData are ignored: MCR resolves the
            % spectra alone.
            X = patworks.internal.unwrapData(X);
            X = patworks.internal.matrix(X);
            obj.IsFitted = false;
            if obj.NumComponents >= min(size(X))
                error('patworks:decomposition:TooManyComponents', ...
                    'MCR components must be fewer than samples and variables.');
            end

            [cmask, smask, known] = constraints(obj, size(X, 2));
            if ~isempty(obj.InitialSpectra)
                if ~isequal(size(obj.InitialSpectra), [obj.NumComponents, size(X, 2)])
                    error('patworks:decomposition:InitialSpectraSize', ...
                        'InitialSpectra must have NumComponents rows and input width columns.');
                end
                if any(obj.InitialSpectra(smask, :) < 0, 'all')
                    error('patworks:decomposition:NegativeInitialSpectra', ...
                        'Initial spectra violate requested nonnegativity.');
                end
            end

            workEst = double(numel(X)) * obj.NumComponents^2 * obj.MaxIterations * obj.NumStarts;
            execution = patworks.internal.parallelPlan(obj.NumStarts, NJobs=obj.NJobs, ...
                WorkEstimate=workEst, TaskName="MCR independent starts");
            innerJobs = obj.NJobs;
            if execution.Method == "parallel"
                innerJobs = 1;
            end

            starts = patworks.internal.executeTasks( ...
                @(index) runStart(obj, X, index, cmask, smask, known, innerJobs), execution);
            objectives = cellfun(@(s) s.ObjectiveHistory(end), starts);
            normalizedObjectives = cellfun(@(s) s.NormalizedObjectiveHistory(end), starts);
            [~, winner] = min(normalizedObjectives);
            chosen = starts{winner};

            obj.Spectra = chosen.Spectra;
            obj.CalibrationConcentrations = chosen.Concentrations;
            obj.ObjectiveHistory = chosen.ObjectiveHistory;
            obj.NormalizedObjectiveHistory = chosen.NormalizedObjectiveHistory;
            obj.NumIterations = chosen.Iterations;
            obj.Converged = chosen.Converged;
            obj.TerminationReason = chosen.Status;
            obj.StartObjectives = objectives;
            obj.NormalizedStartObjectives = normalizedObjectives;
            obj.SelectedStart = winner;
            obj.NumFeaturesIn = size(X, 2);
            obj.NumFeaturesOut = obj.NumComponents;
            obj.Execution = struct('Starts', execution, ...
                'Concentrations', chosen.ConcentrationExecution, 'Spectra', chosen.SpectralExecution);
            obj.IsFitted = true;
        end

        function [C, data] = predict(obj, X, options)
            %PREDICT - Solve new concentrations using fitted spectra
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            data = obj.diagnostics(X);
            C = data.Concentrations;
        end

        function data = diagnostics(obj, X)
            %DIAGNOSTICS - Calculate held-out concentration and residual data
            X = patworks.internal.unwrapData(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the MCR model first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Spectral width must match calibration.');
            end
            [cmask, ~, ~] = constraints(obj, size(X, 2));
            [tol, limit, total] = solverSettings(obj);
            [C, execution] = patworks.regression.internal.mixtureBlock( ...
                obj.Spectra.', X.', cmask, [], total, obj.NJobs, tol, limit);
            C = C.';
            reconstruction = C * obj.Spectra;
            residual = X - reconstruction;
            data = struct('Concentrations', C, 'Reconstruction', reconstruction, ...
                'Residuals', residual, 'QResiduals', sum(residual.^2, 2), ...
                'Execution', execution, 'ConvergenceStatus', obj.TerminationReason, 'TerminationReason', obj.TerminationReason);
        end

        function Xhat = reconstruct(obj, X)
            %RECONSTRUCT - Return the reference-spectrum mixture reconstruction
            data = obj.diagnostics(X);
            Xhat = data.Reconstruction;
        end

        function value = score(obj, X, C, options)
            %SCORE - Evaluate predicted concentrations against known amounts
            arguments
                obj
                X
                C = []
                options.SampleWeights = []
            end
            [X, C] = patworks.internal.unwrapData(X, C);
            if isempty(C)
                error('patworks:estimator:MissingResponses', 'Supply responses Y (or a SpectralData with responses).');
            end
            value = patworks.metrics.r2(C, obj.predict(X), ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        RandomState % deprecated: use Seed
    end

    methods
        function value = get.RandomState(obj)
            value = obj.Seed;
        end

        function obj = set.RandomState(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Seed = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        ConvergenceStatus % deprecated: use TerminationReason
    end

    methods
        function value = get.ConvergenceStatus(obj)
            value = obj.TerminationReason;
        end

        function obj = set.ConvergenceStatus(obj, value)
            % Lets objects saved before the rename load their value.
            obj.TerminationReason = value;
        end
    end
end

function [tol, limit, total] = solverSettings(obj)
    tol = min(obj.Tolerance, 1e-10);
    limit = max(500, 10 * obj.NumComponents);
    total = [];
    if obj.Closure
        total = obj.ClosureTotal;
    end
end

function [cmask, smask, known] = constraints(obj, width)
    cmask = expandMask(obj.ConcentrationNonnegative, obj.NumComponents);
    smask = expandMask(obj.SpectrumNonnegative, obj.NumComponents);
    known = nan(obj.NumComponents, width);
    if ~isempty(obj.KnownSpectra)
        F = obj.KnownSpectra;
        if ~ismatrix(F) || size(F, 1) > obj.NumComponents || size(F, 2) ~= width || any(isinf(F), 'all')
            error('patworks:decomposition:KnownSpectraSize', ...
                'KnownSpectra must be finite/NaN with input width and at most NumComponents rows.');
        end
        known(1:size(F, 1), :) = F;
    end
    if any(known(smask, :) < 0, 'all')
        error('patworks:decomposition:NegativeFixedSpectra', ...
            'Known spectra violate requested nonnegativity.');
    end
end

function mask = expandMask(mask, count)
    if isscalar(mask)
        mask = repmat(mask, count, 1);
    elseif isvector(mask) && numel(mask) == count
        mask = mask(:);
    else
        error('patworks:decomposition:ConstraintSize', ...
            'A nonnegativity mask must be scalar or match component count.');
    end
end

function result = runStart(obj, X, index, cmask, smask, known, nJobs)
    stream = RandStream('mt19937ar', 'Seed', mod(double(obj.Seed) + index - 1, 2^32));
    if ~isempty(obj.InitialSpectra) && index == 1
        S = double(obj.InitialSpectra);
    else
        S = rand(stream, obj.NumComponents, size(X, 2));
        S(~smask, :) = S(~smask, :) - 0.5;
        level = norm(X, 'fro') / sqrt(numel(X));
        if level == 0
            level = 1;
        end
        S = S * level;
    end

    fixed = isfinite(known);
    S(fixed) = known(fixed);
    [tol, limit, total] = solverSettings(obj);
    [C, cexecution] = patworks.regression.internal.mixtureBlock( ...
        S.', X.', cmask, [], total, nJobs, tol, limit);
    C = C.';

    dataScale = max(abs(X), [], 'all');
    if dataScale == 0
        dataScale = 1;
    end
    referenceEnergy = sum((X / dataScale).^2, 'all');
    if referenceEnergy == 0
        referenceEnergy = 1;
    end

    [objective, absolute] = objectiveValue(X, C, S, dataScale, referenceEnergy);
    history = zeros(obj.MaxIterations + 1, 1);
    history(1) = absolute;
    normalizedHistory = zeros(obj.MaxIterations + 1, 1);
    normalizedHistory(1) = objective;

    iterations = 0;
    converged = false;
    status = "maximum-iterations";
    sexecution = struct('Method', "fixed", 'Backend', "known-spectra", 'Concurrency', 1);

    for iteration = 1:obj.MaxIterations
        [candidateS, sexecution] = patworks.regression.internal.mixtureBlock( ...
            C, X, smask, known, [], nJobs, tol, limit);
        [candidateC, cexecution] = patworks.regression.internal.mixtureBlock( ...
            candidateS.', X.', cmask, [], total, nJobs, tol, limit);
        candidateC = candidateC.';
        [next, absolute] = objectiveValue(X, candidateC, candidateS, dataScale, referenceEnergy);

        if next > objective
            if next - objective <= obj.Tolerance * max(objective, eps)
                converged = true;
                status = "numerical-stationarity";
            else
                status = "nondecreasing-step-rejected";
            end
            break
        end

        iterations = iteration;
        S = candidateS;
        C = candidateC;
        history(iteration + 1) = absolute;
        normalizedHistory(iteration + 1) = next;
        improvement = objective - next;
        objective = next;
        if improvement <= obj.Tolerance * max(normalizedHistory(iteration), eps)
            converged = true;
            status = "relative-objective-tolerance";
            break
        end
    end

    result = struct('Spectra', S, 'Concentrations', C, ...
        'ObjectiveHistory', history(1:iterations+1), ...
        'NormalizedObjectiveHistory', normalizedHistory(1:iterations+1), ...
        'Iterations', iterations, 'Converged', converged, 'Status', status, ...
        'ConcentrationExecution', cexecution, 'SpectralExecution', sexecution);
end

function [normalized, absolute] = objectiveValue(X, C, S, dataScale, referenceEnergy)
    residual = X - C * S;
    normalized = sum((residual / dataScale).^2, 'all') / referenceEnergy;
    absolute = sum(residual.^2, 'all');
    if ~isfinite(normalized)
        error('patworks:decomposition:NumericalRange', ...
            'The normalized MCR objective exceeded floating-point range.');
    end
end
