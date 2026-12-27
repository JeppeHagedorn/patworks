function [selected, info] = exchangeDesign(candidateMatrix, numRuns, options)
    %exchangeDesign - Exchange search for D-optimal and I-optimal designs
    %   SELECTED = exchangeDesign(C,N) chooses N rows of the candidate model
    %   matrix C (candidates by model terms) with the largest det(X'*X), where
    %   X = C(SELECTED,:). SELECTED is an ascending column of row indices.
    %
    %   [SELECTED,INFO] = exchangeDesign(C,N,Name=Value) also describes the
    %   search. With fixed rows F the information matrix is M = F'*F + X'*X.
    %
    %   Name-value arguments:
    %       FixedRows - Model rows that are always in the design, already
    %         divided by the square root of the number of replicates (default:
    %         none)
    %       Criterion - "d" (default): largest det(M). "i": smallest
    %         trace(inv(M)*B), the average prediction variance over a region;
    %         needs RegionRows or Moments.
    %       RegionRows - Model rows of points of the region; B is the average
    %         of z'*z over its rows z. Preferred over Moments when C is poorly
    %         conditioned.
    %       Moments - Moment matrix B of the model terms over the region.
    %         RegionRows wins when both are given.
    %       AvoidDuplicates - Select a candidate at most once (default: true)
    %       NumStarts - Number of random starts (default: 10)
    %       Stream - RandStream that supplies the starts (default: mt19937ar
    %         with seed 2300)
    %       Starts - Explicit starts, one row of N candidate indices per start.
    %         They replace NumStarts and Stream.
    %       RankTolerance - Singular values of [C;F] up to this one count as
    %         zero, for candidates whose rounding is larger than that of the
    %         matrix itself; see modelRank (default: 0)
    %       MaxPasses - Largest number of passes over the design in each phase
    %         of one start (default: 100)
    %       ProgressFcn - Function called after every pass, STOP = F(INFO), see
    %         reportPass. It can stop the search with an error and does not
    %         change the result otherwise (default: [], none)
    %       Trace - Record every accepted exchange (default: false)
    %
    %   INFO is a scalar structure. Algorithm, Criterion and NumStarts (the
    %   number of starts searched) say what was run. LogDet and ICriterion are
    %   those of the result (ICriterion is NaN without a region). Starts holds
    %   the starts used. Columns with one entry per start: StartCriterion (log
    %   det(M) or the I-criterion the start reached, NaN when it failed),
    %   StartEfficiency (relative to the result, at most 1), TrackedCriterion
    %   (I only: the value carried through the update formulas), Status
    %   ("converged", "max-passes" or "failed"), Converged, Passes, Exchanges
    %   and UsedRidge. BestStart, RidgeStarts, FailedStarts, CandidateCondition
    %   (condition number of [C;F]), MomentRank (NaN without a region) and
    %   Tolerances are scalars.
    %   Trace is a cell column with one matrix per start and one row per
    %   accepted exchange: phase (1 D, 2 I), position in the design, candidate
    %   removed, candidate added, determinant ratio (phase 1) or decrease of the
    %   I-criterion (phase 2), and 1 when the ridge was on. It is empty unless
    %   Trace is true.
    %
    %   Algorithm: the modified Fedorov exchange of Cook and Nachtsheim (1980).
    %   One pass visits every design position and swaps its row for the
    %   candidate that improves the criterion most, with the determinant ratio
    %   of Fedorov (1972) and rank-two updates of inv(M) and of the prediction
    %   variances, all recomputed from the design at the start of each pass. A
    %   start ends after a pass without an exchange. The I search runs from the
    %   design the D search ends with. Neither certifies a global optimum.
    %
    %   The candidates are whitened first (C/R from a QR factor of [C;F]), which
    %   changes neither ranking. While the reciprocal condition of M is 1e-4 or
    %   less, a ridge of 1e-2 is added to the whitened M so that singular starts
    %   can be improved; the result is always judged without it.
    %
    %   Reproducibility: the starts use only RAND on STREAM, all drawn before
    %   the search, and candidates within 1e-9 (relative) of the best count as
    %   tied and go to the lowest index, so rounding does not decide.
    %
    %   Errors: patworks:doe:RankDeficient when [C;F] cannot estimate the model
    %   or no start reaches a design that can. patworks:doe:RunBudget when more
    %   distinct runs are asked for than there are candidates.
    %   patworks:doe:ExchangeInput when FixedRows, RegionRows or Moments do not
    %   match the model terms, Criterion "i" has no region, or Starts is not a
    %   valid list of candidates. patworks:doe:SearchStopped when ProgressFcn
    %   stops the search. Warning: patworks:doe:SearchNotConverged when the
    %   result comes from a start that MaxPasses stopped.
    %
    %   References:
    %       Fedorov, V.V. (1972). Theory of Optimal Experiments. Academic Press.
    %       Cook, R.D. and Nachtsheim, C.J. (1980). A comparison of algorithms
    %         for constructing exact D-optimal designs. Technometrics 22,
    %         315-324.
    %       Hardin, R.H. and Sloane, N.J.A. (1993). A new approach to the
    %         construction of optimal designs. Journal of Statistical Planning
    %         and Inference 37, 339-369.
    %       Matsumoto, M. and Nishimura, T. (1998). Mersenne Twister. ACM
    %         Transactions on Modeling and Computer Simulation 8, 3-30.
    %
    %   See also modelRank, patworks.doe.design, patworks.doe.diagnostics
    arguments
        candidateMatrix (:,:) double {mustBeNonempty, mustBeReal, mustBeFinite}
        numRuns (1,1) double {mustBeInteger, mustBePositive}
        options.FixedRows (:,:) double {mustBeReal, mustBeFinite} = []
        options.Criterion (1,1) string {mustBeMember(options.Criterion, ["d", "i"])} = "d"
        options.RegionRows (:,:) double {mustBeReal, mustBeFinite} = []
        options.Moments (:,:) double {mustBeReal, mustBeFinite} = []
        options.AvoidDuplicates (1,1) logical = true
        options.NumStarts (1,1) double {mustBeInteger, mustBePositive} = 10
        options.Stream (1,1) RandStream = RandStream('mt19937ar', 'Seed', 2300)
        options.Starts (:,:) double {mustBeInteger, mustBePositive} = []
        options.RankTolerance (1,1) double {mustBeNonnegative, mustBeFinite} = 0
        options.MaxPasses (1,1) double {mustBeInteger, mustBePositive} = 100
        options.ProgressFcn = []
        options.Trace (1,1) logical = false
    end
    limits = struct( ...
        'Accept', 1e-9, ...            % smallest relative improvement worth an exchange
        'Tie', 1e-9, ...               % candidates this close to the best are tied
        'Ridge', 1e-2, ...             % added while M is poorly conditioned
        'ConditionLimit', 1e-4, ...    % reciprocal condition at which the ridge goes off
        'Singular', 1e-12, ...         % reciprocal condition of an unusable design
        'MinRatio', 1e-8, ...          % smallest determinant ratio of an I exchange
        'MaxPasses', options.MaxPasses);
    [numCandidates, numTerms] = size(candidateMatrix);
    fixed = options.FixedRows;
    if isempty(fixed), fixed = zeros(0, numTerms); end
    avoid = options.AvoidDuplicates;
    checkInputs(fixed, numRuns, numCandidates, numTerms, options);

    % Whitening. M in raw coordinates is R'*Mw*R/numRows, so log det(M) and
    % log det(Mw) differ by a constant and the I-criterion is unchanged.
    stacked = [candidateMatrix; fixed];
    numRows = size(stacked, 1);
    [~, R] = qr(stacked, "econ");
    singular = svd(R);                      % those of [C;F]
    if size(R, 1) < numTerms || singular(end) <= ...
            max(options.RankTolerance, max(size(stacked))*eps(singular(1)))
        error('patworks:doe:RankDeficient', ...
            'The candidate and fixed runs cannot estimate all %d model terms.', numTerms);
    end
    scale = sqrt(numRows);
    candidates = scale*(candidateMatrix/R);
    fixed = scale*(fixed/R);
    logDetOffset = 2*sum(log(abs(diag(R)))) - numTerms*log(numRows);
    moments = whitenedMoments(options.RegionRows, options.Moments, R, scale);
    momentRank = NaN;
    if ~isempty(moments)
        % Averaging many region rows leaves rounding above numTerms*eps. The
        % limit suits whitened coordinates only: the raw moments of a narrow
        % mixture region fall below it although they have full rank.
        spectrum = eig(moments);
        momentRank = sum(spectrum > limits.Singular*max(spectrum));
    end

    starts = options.Starts;
    if isempty(starts)
        starts = drawStarts(options.Stream, numCandidates, numRuns, options.NumStarts, avoid);
    end
    numStarts = size(starts, 1);

    logDets = NaN(numStarts, 1);
    iValues = NaN(numStarts, 1);
    tracked = NaN(numStarts, 1);
    status = strings(numStarts, 1);
    passes = zeros(numStarts, 1);
    exchanges = zeros(numStarts, 1);
    usedRidge = false(numStarts, 1);
    traces = cell(numStarts, 1);
    best = 0;
    bestValue = -Inf;
    selected = zeros(numRuns, 1);
    for k = 1:numStarts
        afterPass = @(pass, phase) patworks.doe.internal.reportPass( ...
            options.ProgressFcn, k, numStarts, pass, phase);
        design = reshape(starts(k, :), [], 1);
        [design, status(k), passes(k), steps, usedRidge(k)] = ...
            searchD(candidates, fixed, design, avoid, limits, afterPass);
        if options.Criterion == "i" && status(k) ~= "failed"
            [design, statusI, passesI, stepsI, tracked(k)] = ...
                searchI(candidates, fixed, moments, design, avoid, limits, afterPass);
            passes(k) = passes(k) + passesI;
            steps = [steps; stepsI]; %#ok<AGROW> two parts of one start
            if status(k) == "converged" || statusI == "failed"
                status(k) = statusI;
            end
        end
        exchanges(k) = size(steps, 1);
        traces{k} = steps;
        if status(k) ~= "failed"
            % Judge the design itself, not the value carried by the updates.
            [logDet, iValue] = evaluate([candidates(design, :); fixed], moments, limits);
            if isnan(logDet)
                status(k) = "failed";
            else
                logDets(k) = logDet + logDetOffset;
                iValues(k) = iValue;
            end
        end
        if status(k) == "failed"
            tracked(k) = NaN;
            continue
        end
        if options.Criterion == "i", value = -iValues(k); else, value = logDets(k); end
        % The earliest of equally good starts wins.
        if best == 0 || value > bestValue + limits.Tie*max(1, abs(bestValue))
            best = k;
            bestValue = value;
            selected = sort(design);
        end
    end
    if best == 0
        error('patworks:doe:RankDeficient', ...
            'No start reached a design that can estimate the model.');
    end
    if status(best) == "max-passes"
        warning('patworks:doe:SearchNotConverged', ...
            ['The best design comes from a start that was stopped after %d passes. ' ...
            'It is valid, but further exchanges may improve it.'], options.MaxPasses);
    end

    if options.Criterion == "i"
        startCriterion = iValues;
        startEfficiency = iValues(best)./iValues;
    else
        startCriterion = logDets;
        startEfficiency = exp((logDets - logDets(best))/numTerms);
    end
    % A tied later start can be better by rounding. MIN would turn NaN into 1.
    startEfficiency(startEfficiency > 1) = 1;
    if ~options.Trace, traces = {}; end
    info = struct( ...
        'Algorithm', "modified-fedorov", ...
        'Criterion', options.Criterion, ...
        'NumStarts', numStarts, ...
        'BestStart', best, ...
        'Starts', starts, ...
        'LogDet', logDets(best), ...
        'ICriterion', iValues(best), ...
        'StartCriterion', startCriterion, ...
        'StartEfficiency', startEfficiency, ...
        'TrackedCriterion', tracked, ...
        'Status', status, ...
        'Converged', status == "converged", ...
        'Passes', passes, ...
        'Exchanges', exchanges, ...
        'UsedRidge', usedRidge, ...
        'RidgeStarts', sum(usedRidge), ...
        'FailedStarts', sum(status == "failed"), ...
        'CandidateCondition', singular(1)/singular(end), ...
        'MomentRank', momentRank, ...
        'Tolerances', limits, ...
        'Trace', {traces});
end

function checkInputs(fixed, numRuns, numCandidates, numTerms, options)
    % Mistakes of the calling code; the public functions check user input.
    region = options.RegionRows;
    moments = options.Moments;
    starts = options.Starts;
    if size(fixed, 2) ~= numTerms || (~isempty(region) && size(region, 2) ~= numTerms) || ...
            (~isempty(moments) && ~isequal(size(moments), [numTerms numTerms]))
        error('patworks:doe:ExchangeInput', ...
            'FixedRows, RegionRows and Moments need one column per model term (%d).', numTerms);
    end
    if options.Criterion == "i" && isempty(region) && isempty(moments)
        error('patworks:doe:ExchangeInput', ...
            'The I-criterion needs RegionRows or Moments.');
    end
    if options.AvoidDuplicates && numRuns > numCandidates
        error('patworks:doe:RunBudget', ...
            '%d distinct runs cannot be chosen from %d candidates.', numRuns, numCandidates);
    end
    if isempty(starts), return, end
    if size(starts, 2) ~= numRuns || max(starts, [], 'all') > numCandidates
        error('patworks:doe:ExchangeInput', ...
            'Starts needs one row of %d candidate indices per start.', numRuns);
    end
    if options.AvoidDuplicates && any(diff(sort(starts, 2), 1, 2) == 0, 'all')
        error('patworks:doe:ExchangeInput', ...
            'A start repeats a candidate although AvoidDuplicates is true.');
    end
end

function moments = whitenedMoments(regionRows, rawMoments, R, scale)
    % Moment matrix in whitened coordinates. Region rows are whitened one by
    % one: a moment matrix formed first loses cond(C)^2*eps.
    if ~isempty(regionRows)
        rows = scale*(regionRows/R);
        moments = rows'*rows/size(rows, 1);
    elseif ~isempty(rawMoments)
        moments = scale^2*((R'\rawMoments)/R);
    else
        moments = [];
        return
    end
    moments = (moments + moments')/2;
end

function starts = drawStarts(stream, numCandidates, numRuns, numStarts, avoid)
    % Uniform doubles only: RANDPERM and RANDI are not documented well enough
    % for another implementation to reproduce the starts of a seed.
    starts = zeros(numStarts, numRuns);
    for k = 1:numStarts
        if avoid
            [~, order] = sort(rand(stream, numCandidates, 1));
            starts(k, :) = order(1:numRuns);
        else
            draws = floor(numCandidates*rand(stream, numRuns, 1));
            starts(k, :) = min(draws, numCandidates - 1) + 1;
        end
    end
end

function [design, status, passes, steps, usedRidge] = searchD(candidates, fixed, design, avoid, limits, afterPass)
    % Exchanges that raise det(M), with a ridge while M is poorly conditioned.
    [numCandidates, numTerms] = size(candidates);
    numRuns = numel(design);
    taken = false(numCandidates, 1);
    taken(design) = true;
    usedRidge = reciprocalCondition(information(candidates, fixed, design)) <= limits.ConditionLimit;
    ridge = limits.Ridge*usedRidge;
    status = "max-passes";
    passes = 0;
    steps = zeros(0, 6);
    while passes < limits.MaxPasses
        passes = passes + 1;
        M = information(candidates, fixed, design) + ridge*eye(numTerms);
        [Minv, d, flag] = refresh(candidates, M);
        if flag ~= 0
            status = "failed";
            break
        end
        passSteps = zeros(numRuns, 6);
        changed = 0;
        for position = 1:numRuns
            old = design(position);
            x = candidates(old, :);
            zx = Minv*x';
            dx = x*zx;
            v = candidates*zx;
            ratio = (1 + d)*(1 - dx) + v.^2;      % det(M_new)/det(M), Fedorov (1972)
            if avoid, ratio(taken) = -Inf; end
            top = max(ratio);
            if ~(top > 1 + limits.Accept), continue, end
            new = find(ratio >= top*(1 - limits.Tie), 1);
            [Minv, d] = exchange(candidates, Minv, d, new, zx, dx, v, ratio(new));
            changed = changed + 1;
            passSteps(changed, :) = [1, position, old, new, ratio(new), ridge > 0];
            design(position) = new;
            taken(old) = any(design == old);
            taken(new) = true;
        end
        steps = [steps; passSteps(1:changed, :)]; %#ok<AGROW> a few passes
        afterPass(passes, "d");
        if ridge > 0
            rc = reciprocalCondition(information(candidates, fixed, design));
            if rc > limits.ConditionLimit
                ridge = 0;
            elseif changed == 0
                % Nothing left to gain with the ridge.
                if rc <= limits.Singular
                    status = "failed";
                    break
                end
                ridge = 0;
            end
        elseif changed == 0
            status = "converged";
            break
        end
    end
    if status == "max-passes" && ridge > 0
        status = "failed";                        % stopped before M became usable
    end
end

function [design, status, passes, steps, tracked] = searchI( ...
        candidates, fixed, moments, design, avoid, limits, afterPass)
    % Exchanges that lower trace(inv(M)*B).
    numCandidates = size(candidates, 1);
    numRuns = numel(design);
    taken = false(numCandidates, 1);
    taken(design) = true;
    status = "max-passes";
    passes = 0;
    steps = zeros(0, 6);
    tracked = NaN;
    while passes < limits.MaxPasses
        passes = passes + 1;
        M = information(candidates, fixed, design);
        if reciprocalCondition(M) <= limits.Singular
            status = "failed";
            break
        end
        [Minv, d, flag] = refresh(candidates, M);
        if flag ~= 0
            status = "failed";
            break
        end
        Z = candidates*Minv;
        phi = sum((Z*moments).*Z, 2);             % c*inv(M)*B*inv(M)*c' of every candidate
        criterion = sum(Minv.*moments, 'all');
        if passes == 1, tracked = criterion; end
        passSteps = zeros(numRuns, 6);
        changed = 0;
        for position = 1:numRuns
            old = design(position);
            x = candidates(old, :);
            zx = Minv*x';
            dx = x*zx;
            v = candidates*zx;
            bz = moments*zx;
            pxx = zx'*bz;
            w = candidates*(Minv*bz);
            ratio = (1 + d)*(1 - dx) + v.^2;
            gain = ((1 - dx)*phi + 2*v.*w - (1 + d)*pxx)./ratio;
            gain(ratio < limits.MinRatio) = -Inf; % would make M numerically singular
            if avoid, gain(taken) = -Inf; end
            top = max(gain);
            if ~(top > limits.Accept*criterion), continue, end
            new = find(gain >= top - limits.Tie*criterion, 1);
            zy = Minv*candidates(new, :)';
            by = moments*zy;
            pyy = zy'*by;
            pxy = zy'*bz;
            a = candidates*(Minv*by);
            [Minv, d, g1, g2] = exchange(candidates, Minv, d, new, zx, dx, v, ratio(new));
            phi = phi - 2*(g1.*a + g2.*w) + g1.^2*pyy + 2*pxy*(g1.*g2) + g2.^2*pxx;
            criterion = criterion - gain(new);
            tracked = tracked - gain(new);
            changed = changed + 1;
            passSteps(changed, :) = [2, position, old, new, gain(new), 0];
            design(position) = new;
            taken(old) = any(design == old);
            taken(new) = true;
        end
        steps = [steps; passSteps(1:changed, :)]; %#ok<AGROW> a few passes
        afterPass(passes, "i");
        if changed == 0
            status = "converged";
            break
        end
    end
end

function M = information(candidates, fixed, design)
    X = candidates(design, :);
    M = fixed'*fixed + X'*X;
end

function value = reciprocalCondition(M)
    % From the eigenvalues, not RCOND: an estimate could switch the ridge at
    % different designs on different systems.
    spectrum = eig((M + M')/2);
    value = 0;
    if max(spectrum) > 0
        value = max(min(spectrum), 0)/max(spectrum);
    end
end

function [Minv, d, flag] = refresh(candidates, M)
    % Inverse and prediction variance of every candidate from a new factor.
    Minv = [];
    d = [];
    [L, flag] = chol(M, 'lower');
    if flag ~= 0, return, end
    Minv = L'\(L\eye(size(M, 1)));
    d = sum((candidates/L').^2, 2);
end

function [Minv, d, g1, g2] = exchange(candidates, Minv, d, new, zx, dx, v, ratio)
    % Update inv(M) and the variances for M + y'*y - x'*x (Sherman, Morrison
    % and Woodbury), where y is candidate NEW and ZX = inv(M)*x'.
    zy = Minv*candidates(new, :)';
    u = candidates*zy;
    g11 = (1 - dx)/ratio;
    g12 = v(new)/ratio;
    g22 = -(1 + d(new))/ratio;
    g1 = g11*u + g12*v;
    g2 = g12*u + g22*v;
    Minv = Minv - (g11*(zy*zy') + g12*(zy*zx' + zx*zy') + g22*(zx*zx'));
    Minv = (Minv + Minv')/2;
    d = d - (g1.*u + g2.*v);
end

function [logDet, iValue] = evaluate(rows, moments, limits)
    % Criteria of one design from a QR factor of its rows; NaN when singular.
    logDet = NaN;
    iValue = NaN;
    if reciprocalCondition(rows'*rows) <= limits.Singular, return, end
    [~, R] = qr(rows, "econ");
    logDet = 2*sum(log(abs(diag(R))));
    if ~isempty(moments)
        T = R'\eye(size(R, 1));
        iValue = sum((T'*T).*moments, 'all');
    end
end
