function [selected, info] = exchangeStructured(candidateMatrix, precision, options)
    %exchangeStructured - Exchange search for optimal split-plot and blocked designs
    %   SELECTED = exchangeStructured(C,P) chooses one row of the candidate
    %   model matrix C (candidates by model terms) for each of the N runs of an
    %   experiment, so that det(X'*P*X) is as large as possible, where
    %   X = C(SELECTED,:). P is the N-by-N precision matrix of the runs: the
    %   inverse of their covariance matrix, with fixed block effects projected
    %   out. SELECTED is a column of candidate indices in the order of the rows
    %   of P. P has to treat the runs that share a whole plot and a block alike,
    %   as every covariance built from these two groupings does.
    %
    %   [SELECTED,INFO] = exchangeStructured(C,P,Name=Value) also describes the
    %   search. The information matrix is M = X'*P*X.
    %
    %   Name-value arguments:
    %       WholePlot - Whole plot 1..W of each run (default: one whole plot)
    %       Block - Block label of each run (default: one block). It is used
    %         only to order the result; P carries the block effects.
    %       HardGroup - Hard-to-change setting 1..H of each candidate (default:
    %         one). All runs of a whole plot share one setting.
    %       SoftSettings - Coded easy-to-change settings, one row per candidate
    %         (default: none). When a whole plot changes its hard-to-change
    %         setting, each run moves to the candidate with the closest row.
    %       EligibleGroups - Hard-to-change settings the search may give to a
    %         whole plot (default: all)
    %       FixedRows - N-by-(model terms) matrix with the model rows of runs
    %         that are already decided. A row of NaN is a run to choose
    %         (default: all are chosen).
    %       PinnedGroup - Hard-to-change setting each whole plot has to keep; 0
    %         leaves the choice to the search (default: all 0). A whole plot
    %         with both decided and free runs has to be pinned when there is
    %         more than one setting.
    %       Criterion - "d" (default): largest det(M). "i": smallest
    %         trace(inv(M)*B), the average prediction variance over a region;
    %         needs RegionRows or Moments.
    %       RegionRows - Model rows of points of the region; B is the average
    %         of z'*z over its rows z. Preferred over Moments when C is poorly
    %         conditioned.
    %       Moments - Moment matrix B of the model terms over the region.
    %         RegionRows wins when both are given.
    %       NumStarts - Number of random starts (default: 10)
    %       Stream - RandStream that supplies the starts (default: mt19937ar
    %         with seed 2300)
    %       Starts - Explicit starts, a structure array with the fields
    %         HardGroup (one setting per whole plot) and Selected (one candidate
    %         per run). They replace NumStarts and Stream.
    %       RankTolerance - Singular values of the candidate and decided rows up
    %         to this one count as zero, for candidates whose rounding is larger
    %         than that of the matrix itself (default: 0)
    %       MaxPasses - Largest number of passes over the design in each phase
    %         of one start (default: 100)
    %       ProgressFcn - Function called after every pass, STOP = F(INFO), see
    %         reportPass. It can stop the search with an error and does not
    %         change the result otherwise (default: [], none)
    %       Trace - Record every accepted move (default: false)
    %
    %   SELECTED is 0 for the runs given in FixedRows. The other runs are in
    %   ascending order within each combination of whole plot and block.
    %
    %   INFO has the fields that exchangeDesign returns, with these differences.
    %   LogDet and ICriterion are those of M, in units of one run-to-run
    %   variance. Starts is a structure column as described above, with Selected
    %   0 for decided runs. Exchanges counts both kinds of move. Trace is a cell
    %   column with one matrix per start and one row per accepted move: phase (1
    %   D, 2 I), kind (1 whole plot, 2 run), number of the whole plot or run, old
    %   and new hard-to-change setting or candidate, improvement, and 1 when the
    %   ridge was on. The improvement of a whole-plot move is the increase of
    %   log det(M) (phase 1) or the decrease of the logarithm of the I-criterion
    %   (phase 2). That of a run is the determinant ratio (phase 1) or the
    %   relative decrease of the I-criterion (phase 2).
    %
    %   Algorithm: point exchange with two kinds of move, after the split-plot
    %   searches of Goos and Vandebroek (2001, 2003). One pass visits the whole
    %   plots. Each first takes the hard-to-change setting that
    %   improves the criterion most, then each of its runs takes the best
    %   candidate with that setting. Exchanging one run is the exchange of
    %   Fedorov (1972) on shifted rows: with a = P(i,i) and
    %   b = -(sum of P(i,j)*x_j over j other than i)/a,
    %       M = (a matrix free of x_i) + a*(x_i-b)'*(x_i-b),
    %   where b is free of x_i too. A run with a = 0 carries no information and
    %   is left as it is. The I search runs from the design the D search ends
    %   with. Neither certifies a global optimum.
    %
    %   Whitening, ridge, tie rule, acceptance limits and the choice of the best
    %   start are those of exchangeDesign, and with P = eye(N) and one whole
    %   plot the search is that of exchangeDesign with repeats allowed.
    %
    %   Reproducibility: the starts use only RAND on STREAM, all drawn before
    %   the search. Each start takes one number per whole plot (its setting),
    %   then one per run (its candidate among those with that setting), also
    %   for pinned plots and decided runs.
    %
    %   Errors: patworks:doe:RankDeficient when the candidates and decided runs
    %   cannot estimate the model or no start reaches a design that can.
    %   patworks:doe:ExchangeInput when the inputs do not fit together.
    %   patworks:doe:SearchStopped when ProgressFcn stops the search. Warning:
    %   patworks:doe:SearchNotConverged when the result comes from a start that
    %   MaxPasses stopped.
    %
    %   References:
    %       Fedorov, V.V. (1972). Theory of Optimal Experiments. Academic Press.
    %       Goos, P. and Vandebroek, M. (2001). Optimal split-plot designs.
    %         Journal of Quality Technology 33, 436-450.
    %       Goos, P. and Vandebroek, M. (2003). D-optimal split-plot designs
    %         with given numbers and sizes of whole plots. Technometrics 45,
    %         235-245.
    %       Jones, B. and Goos, P. (2012). I-optimal versus D-optimal split-plot
    %         response surface designs. Journal of Quality Technology 44, 85-101.
    %
    %   See also patworks.doe.design, patworks.doe.internal.exchangeDesign
    arguments
        candidateMatrix (:,:) double {mustBeNonempty, mustBeReal, mustBeFinite}
        precision (:,:) double {mustBeNonempty, mustBeReal, mustBeFinite}
        options.WholePlot (:,:) double {mustBeInteger, mustBePositive} = []
        options.Block (:,:) double {mustBeReal, mustBeFinite} = []
        options.HardGroup (:,:) double {mustBeInteger, mustBePositive} = []
        options.SoftSettings (:,:) double {mustBeReal, mustBeFinite} = []
        options.EligibleGroups (:,:) double {mustBeInteger, mustBePositive} = []
        options.FixedRows (:,:) double {mustBeReal} = []
        options.PinnedGroup (:,:) double {mustBeInteger, mustBeNonnegative} = []
        options.Criterion (1,1) string {mustBeMember(options.Criterion, ["d", "i"])} = "d"
        options.RegionRows (:,:) double {mustBeReal, mustBeFinite} = []
        options.Moments (:,:) double {mustBeReal, mustBeFinite} = []
        options.NumStarts (1,1) double {mustBeInteger, mustBePositive} = 10
        options.Stream (1,1) RandStream = RandStream('mt19937ar', 'Seed', 2300)
        options.Starts struct = struct([])
        options.RankTolerance (1,1) double {mustBeNonnegative, mustBeFinite} = 0
        options.MaxPasses (1,1) double {mustBeInteger, mustBePositive} = 100
        options.ProgressFcn = []
        options.Trace (1,1) logical = false
    end
    limits = struct( ...
        'Accept', 1e-9, ...            % smallest relative improvement worth a move
        'Tie', 1e-9, ...               % alternatives this close to the best are tied
        'Ridge', 1e-2, ...             % added while M is poorly conditioned
        'ConditionLimit', 1e-4, ...    % reciprocal condition at which the ridge goes off
        'Singular', 1e-12, ...         % reciprocal condition of an unusable design
        'MinRatio', 1e-8, ...          % smallest determinant ratio of a whole-plot or I move
        'NoInformation', 1e-12, ...    % P(i,i) of a run that carries no information
        'MaxPasses', options.MaxPasses);
    numTerms = size(candidateMatrix, 2);
    layout = checkedLayout(candidateMatrix, precision, options);
    [precision, factor] = checkedPrecision(precision);
    numRuns = numel(layout.WholePlot);

    % Whitening. M in raw coordinates is R'*Mw*R/numRows, so log det(M) and
    % log det(Mw) differ by a constant and the I-criterion is unchanged.
    fixed = layout.FixedRows;
    stacked = [candidateMatrix; fixed];
    numRows = size(stacked, 1);
    [~, R] = qr(stacked, "econ");
    singular = svd(R);                      % those of the stacked rows
    if size(R, 1) < numTerms || singular(end) <= ...
            max(options.RankTolerance, max(size(stacked))*eps(singular(1)))
        error('patworks:doe:RankDeficient', ...
            'The candidate and fixed runs cannot estimate all %d model terms.', numTerms);
    end
    scale = sqrt(numRows);
    candidates = scale*(candidateMatrix/R);
    decided = zeros(numRuns, numTerms);
    decided(~layout.Free, :) = scale*(fixed/R);
    logDetOffset = 2*sum(log(abs(diag(R)))) - numTerms*log(numRows);
    moments = whitenedMoments(options.RegionRows, options.Moments, R, scale);
    momentRank = NaN;
    if ~isempty(moments)
        spectrum = eig(moments);
        momentRank = sum(spectrum > limits.Singular*max(spectrum));
    end

    problem = layout;
    problem.Precision = precision;
    problem.Moments = moments;
    problem.Candidates = candidates;
    numGroups = numel(layout.Members);
    problem.GroupRows = cell(numGroups, 1);
    problem.GroupSoft = cell(numGroups, 1);
    for h = 1:numGroups
        problem.GroupRows{h} = candidates(layout.Members{h}, :);
        problem.GroupSoft{h} = layout.Soft(layout.Members{h}, :);
    end

    if isempty(options.Starts)
        starts = drawStarts(options.Stream, layout, options.NumStarts);
    else
        starts = checkedStarts(options.Starts, layout);
    end
    numStarts = numel(starts);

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
        design = starts(k).Selected;
        X = decided;
        X(layout.Free, :) = candidates(design(layout.Free), :);
        state = struct('Group', starts(k).HardGroup, 'Selected', design, 'X', X);
        [state, status(k), passes(k), steps, usedRidge(k)] = search(problem, state, 1, limits, afterPass);
        if options.Criterion == "i" && status(k) ~= "failed"
            [state, statusI, passesI, stepsI, ~, tracked(k)] = search( ...
                problem, state, 2, limits, afterPass);
            passes(k) = passes(k) + passesI;
            steps = [steps; stepsI]; %#ok<AGROW> two parts of one start
            if status(k) == "converged" || statusI == "failed"
                status(k) = statusI;
            end
        end
        exchanges(k) = size(steps, 1);
        traces{k} = steps;
        if status(k) ~= "failed"
            % Judge the design itself, not the values carried by the updates.
            design = sortedWithinCells(state.Selected, layout);
            X(layout.Free, :) = candidates(design(layout.Free), :);
            [logDet, iValue] = evaluate(factor*X, moments, limits);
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
            selected = design;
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
        'Algorithm', "structured-exchange", ...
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

function layout = checkedLayout(candidateMatrix, precision, options)
    % Shapes, defaults and index lists. The errors are mistakes of the calling
    % code; the public functions check user input.
    [numCandidates, numTerms] = size(candidateMatrix);
    numRuns = size(precision, 1);
    wholePlot = columnOr(options.WholePlot, ones(numRuns, 1));
    block = columnOr(options.Block, ones(numRuns, 1));
    hard = columnOr(options.HardGroup, ones(numCandidates, 1));
    soft = options.SoftSettings;
    if isempty(soft), soft = zeros(numCandidates, 0); end
    if size(precision, 2) ~= numRuns || numel(wholePlot) ~= numRuns || numel(block) ~= numRuns
        error('patworks:doe:ExchangeInput', ...
            'The precision matrix must be square, and WholePlot and Block need one entry per run.');
    end
    if numel(hard) ~= numCandidates || size(soft, 1) ~= numCandidates
        error('patworks:doe:ExchangeInput', ...
            'HardGroup and SoftSettings need one row per candidate (%d).', numCandidates);
    end
    numPlots = max(wholePlot);
    numGroups = max(hard);
    if numel(unique(wholePlot)) ~= numPlots || numel(unique(hard)) ~= numGroups
        error('patworks:doe:ExchangeInput', ...
            'WholePlot and HardGroup must number their groups 1, 2, 3 and so on without gaps.');
    end

    fixed = options.FixedRows;
    if isempty(fixed), fixed = NaN(numRuns, numTerms); end
    region = options.RegionRows;
    moments = options.Moments;
    if ~isequal(size(fixed), [numRuns numTerms]) || ...
            (~isempty(region) && size(region, 2) ~= numTerms) || ...
            (~isempty(moments) && ~isequal(size(moments), [numTerms numTerms]))
        error('patworks:doe:ExchangeInput', ...
            ['FixedRows needs one row per run, and FixedRows, RegionRows and Moments need ' ...
            'one column per model term (%d).'], numTerms);
    end
    free = all(isnan(fixed), 2);
    if ~all(isfinite(fixed(~free, :)), 'all')
        error('patworks:doe:ExchangeInput', ...
            'A row of FixedRows is either finite or all NaN.');
    end
    if options.Criterion == "i" && isempty(region) && isempty(moments)
        error('patworks:doe:ExchangeInput', ...
            'The I-criterion needs RegionRows or Moments.');
    end

    eligible = unique(columnOr(options.EligibleGroups, (1:numGroups)'));
    pinned = columnOr(options.PinnedGroup, zeros(numPlots, 1));
    if numel(pinned) ~= numPlots || max(pinned) > numGroups || max(eligible) > numGroups
        error('patworks:doe:ExchangeInput', ...
            ['PinnedGroup needs one entry per whole plot (%d), and it and EligibleGroups ' ...
            'number the %d settings in HardGroup.'], numPlots, numGroups);
    end
    units = cell(numPlots, 1);
    for w = 1:numPlots
        units{w} = find(wholePlot == w & free);
        if numGroups > 1 && pinned(w) == 0 && ~isempty(units{w}) && any(wholePlot == w & ~free)
            error('patworks:doe:ExchangeInput', ...
                'Whole plot %d has decided runs, so PinnedGroup must name its setting.', w);
        end
    end
    members = cell(numGroups, 1);
    for h = 1:numGroups
        members{h} = find(hard == h);
    end
    [~, ~, cells] = unique([wholePlot, block], 'rows');
    layout = struct('WholePlot', wholePlot, 'Cell', cells, 'Free', free, ...
        'FixedRows', fixed(~free, :), 'HardGroup', hard, 'Soft', soft, ...
        'Eligible', eligible, 'Pinned', pinned, 'Units', {units}, 'Members', {members});
end

function value = columnOr(value, default)
    if isempty(value), value = default; else, value = value(:); end
end

function [precision, factor] = checkedPrecision(precision)
    % A factor with factor'*factor = P, also when fixed blocks make P singular.
    asymmetry = max(abs(precision - precision'), [], 'all');
    precision = (precision + precision')/2;
    [vectors, spectrum] = eig(precision, 'vector');
    top = max(spectrum);
    if ~(top > 0) || asymmetry > 1e-8*top || min(spectrum) < -1e-8*top
        error('patworks:doe:ExchangeInput', ...
            'The precision matrix must be symmetric and positive semidefinite.');
    end
    spectrum(spectrum <= numel(spectrum)*eps(top)) = 0;
    factor = sqrt(spectrum).*vectors';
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

function starts = drawStarts(stream, layout, numStarts)
    % Uniform doubles only, so that another implementation can reproduce the
    % starts of a seed.
    numPlots = numel(layout.Units);
    numRuns = numel(layout.WholePlot);
    numEligible = numel(layout.Eligible);
    starts = struct('HardGroup', cell(numStarts, 1), 'Selected', cell(numStarts, 1));
    for k = 1:numStarts
        plotDraws = floor(numEligible*rand(stream, numPlots, 1));
        runDraws = rand(stream, numRuns, 1);
        group = reshape(layout.Eligible(min(plotDraws, numEligible - 1) + 1), [], 1);
        isPinned = layout.Pinned > 0;
        group(isPinned) = layout.Pinned(isPinned);
        chosen = zeros(numRuns, 1);
        for i = 1:numRuns
            if ~layout.Free(i), continue, end
            members = layout.Members{group(layout.WholePlot(i))};
            count = numel(members);
            chosen(i) = members(min(floor(count*runDraws(i)), count - 1) + 1);
        end
        starts(k).HardGroup = group;
        starts(k).Selected = chosen;
    end
end

function starts = checkedStarts(given, layout)
    if ~all(isfield(given, {'HardGroup', 'Selected'}))
        error('patworks:doe:ExchangeInput', ...
            'Starts needs the fields HardGroup and Selected.');
    end
    numStarts = numel(given);
    numPlots = numel(layout.Units);
    numRuns = numel(layout.WholePlot);
    starts = struct('HardGroup', cell(numStarts, 1), 'Selected', cell(numStarts, 1));
    for k = 1:numStarts
        group = double(given(k).HardGroup(:));
        chosen = double(given(k).Selected(:));
        valid = numel(group) == numPlots && numel(chosen) == numRuns;
        if valid
            chosen(~layout.Free) = 0;
            candidate = chosen(layout.Free);
            isPinned = layout.Pinned > 0;
            valid = all(ismember(candidate, 1:numel(layout.HardGroup))) && ...
                isequal(group(isPinned), layout.Pinned(isPinned)) && ...
                all(ismember(group(~isPinned), layout.Eligible));
            if valid
                needed = reshape(group(layout.WholePlot(layout.Free)), [], 1);
                valid = all(reshape(layout.HardGroup(candidate), [], 1) == needed);
            end
        end
        if ~valid
            error('patworks:doe:ExchangeInput', ...
                ['Start %d needs one allowed setting per whole plot and, for each run, ' ...
                'a candidate with the setting of its whole plot.'], k);
        end
        starts(k).HardGroup = group;
        starts(k).Selected = chosen;
    end
end

function [state, status, passes, steps, usedRidge, tracked] = search(problem, state, phase, limits, afterPass)
    % Moves that raise det(M) (phase 1, with a ridge while M is poorly
    % conditioned) or lower trace(inv(M)*B) (phase 2).
    numTerms = size(state.X, 2);
    numPlots = numel(problem.Units);
    numRuns = numel(problem.WholePlot);
    M = information(problem, state.X);
    usedRidge = phase == 1 && reciprocalCondition(M) <= limits.ConditionLimit;
    ridge = limits.Ridge*usedRidge;
    phases = ["d", "i"];
    status = "max-passes";
    passes = 0;
    steps = zeros(0, 7);
    tracked = NaN;
    if phase == 2, [~, tracked] = criteria(M, problem.Moments); end
    while passes < limits.MaxPasses
        passes = passes + 1;
        if phase == 2 && reciprocalCondition(information(problem, state.X)) <= limits.Singular
            status = "failed";
            break
        end
        passSteps = zeros(numPlots + numRuns, 7);
        changed = 0;
        for w = 1:numPlots
            unit = problem.Units{w};
            if isempty(unit), continue, end
            if problem.Pinned(w) == 0 && numel(problem.Eligible) > 1
                [new, chosen, gain, decrease] = plotMove(problem, state, w, ridge, phase, limits);
                if new > 0
                    changed = changed + 1;
                    passSteps(changed, :) = [phase, 1, w, state.Group(w), new, gain, ridge > 0];
                    state.Group(w) = new;
                    state.Selected(unit) = chosen;
                    state.X(unit, :) = problem.Candidates(chosen, :);
                    tracked = tracked - decrease;
                end
            end
            M = information(problem, state.X) + ridge*eye(numTerms);
            [state, moves, decrease, flag] = runMoves(problem, state, w, M, phase, limits);
            if flag ~= 0
                status = "failed";
                break
            end
            numMoves = size(moves, 1);
            passSteps(changed+1:changed+numMoves, :) = [moves, repmat(ridge > 0, numMoves, 1)];
            changed = changed + numMoves;
            tracked = tracked - decrease;
        end
        steps = [steps; passSteps(1:changed, :)]; %#ok<AGROW> a few passes
        if status == "failed", break, end
        afterPass(passes, phases(phase));
        if ridge > 0
            rc = reciprocalCondition(information(problem, state.X));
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

function [new, chosen, gain, decrease] = plotMove(problem, state, w, ridge, phase, limits)
    % The best other hard-to-change setting of whole plot W, or 0. DECREASE is
    % the change of the I-criterion (NaN in phase 1).
    unit = problem.Units{w};
    numGroups = numel(problem.Members);
    gains = -Inf(numGroups, 1);
    averages = NaN(numGroups, 1);
    choices = cell(numGroups, 1);
    ridge = ridge*eye(size(state.X, 2));
    moments = problem.Moments;
    if phase == 1, moments = []; end
    [logDet, average] = criteria(information(problem, state.X) + ridge, moments);
    for h = reshape(problem.Eligible, 1, [])
        if h == state.Group(w), continue, end
        choices{h} = nearest(problem, h, state.Selected(unit));
        X = state.X;
        X(unit, :) = problem.Candidates(choices{h}, :);
        [logDetNew, averages(h)] = criteria(information(problem, X) + ridge, moments);
        if ~(logDetNew - logDet >= log(limits.MinRatio)), continue, end
        if phase == 1
            gains(h) = logDetNew - logDet;
        else
            gains(h) = log(average) - log(averages(h));
        end
    end
    new = 0;
    chosen = [];
    decrease = NaN;
    gain = max(gains);
    if ~(gain > limits.Accept), return, end
    new = find(gains >= gain - limits.Tie, 1);
    gain = gains(new);
    chosen = choices{new};
    if phase == 2, decrease = average - averages(new); end
end

function chosen = nearest(problem, group, current)
    % For each candidate in CURRENT, the one of GROUP with the closest
    % easy-to-change settings (ties: the lowest index).
    soft = problem.GroupSoft{group};
    members = problem.Members{group};
    chosen = zeros(numel(current), 1);
    for r = 1:numel(current)
        distance = sum((soft - problem.Soft(current(r), :)).^2, 2);
        chosen(r) = members(find(distance <= min(distance) + 1e-9, 1));
    end
end

function [state, steps, decrease, flag] = runMoves(problem, state, w, M, phase, limits)
    % Exchange each free run of whole plot W for the best candidate with the
    % setting of the plot.
    unit = problem.Units{w};
    group = state.Group(w);
    rows = problem.GroupRows{group};
    members = problem.Members{group};
    steps = zeros(numel(unit), 6);
    changed = 0;
    decrease = 0;
    [Minv, d, flag] = refresh(rows, M);
    if flag ~= 0
        steps = zeros(0, 6);
        return
    end
    moments = problem.Moments;
    if phase == 2
        phi = momentVariance(rows, Minv, moments);
        average = sum(Minv.*moments, 'all');
    end
    for r = 1:numel(unit)
        i = unit(r);
        a = problem.Precision(i, i);
        if a <= limits.NoInformation, continue, end
        current = state.X(i, :);
        b = -(problem.Precision(i, :)*state.X - a*current)/a;
        root = sqrt(a);
        zx = Minv*(root*(current - b))';
        dx = root*((current - b)*zx);
        Mb = Minv*b';
        v0 = rows*zx;
        v = root*(v0 - b*zx);
        s = a*(d - 2*(rows*Mb) + b*Mb);           % variances of the shifted candidates
        ratio = (1 + s)*(1 - dx) + v.^2;          % det(M_new)/det(M), Fedorov (1972)
        if phase == 1
            top = max(ratio);
            if ~(top > 1 + limits.Accept), continue, end
            new = find(ratio >= top*(1 - limits.Tie), 1);
            improvement = ratio(new);
        else
            BMb = moments*Mb;
            ps = a*(phi - 2*(rows*(Minv*BMb)) + Mb'*BMb);
            bz = moments*zx;
            Mbz = Minv*bz;
            q = root*(rows*Mbz - b*Mbz);
            gain = ((1 - dx)*ps + 2*v.*q - (1 + s)*(zx'*bz))./ratio;
            gain(ratio < limits.MinRatio) = -Inf; % would make M numerically singular
            top = max(gain);
            if ~(top > limits.Accept*average), continue, end
            new = find(gain >= top - limits.Tie*average, 1);
            improvement = gain(new)/average;
        end
        % inv(M) for M + y'*y - x'*x (Sherman, Morrison and Woodbury), where x
        % and y are the shifted rows of the old and the new candidate.
        zy = Minv*(root*(rows(new, :) - b))';
        g11 = (1 - dx)/ratio(new);
        g12 = v(new)/ratio(new);
        g22 = -(1 + s(new))/ratio(new);
        Minv = Minv - (g11*(zy*zy') + g12*(zy*zx' + zx*zy') + g22*(zx*zx'));
        Minv = (Minv + Minv')/2;
        u = rows*zy;
        d = d - (g11*u.^2 + 2*g12*(u.*v0) + g22*v0.^2);
        if phase == 2
            phi = momentVariance(rows, Minv, moments);
            average = average - gain(new);
            decrease = decrease + gain(new);
        end
        changed = changed + 1;
        steps(changed, :) = [phase, 2, i, state.Selected(i), members(new), improvement];
        state.Selected(i) = members(new);
        state.X(i, :) = rows(new, :);
    end
    steps = steps(1:changed, :);
end

function M = information(problem, X)
    M = X'*problem.Precision*X;
    M = (M + M')/2;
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

function [logDet, average] = criteria(M, moments)
    % Both criteria of an information matrix; -Inf and NaN when singular.
    logDet = -Inf;
    average = NaN;
    [L, flag] = chol(M, 'lower');
    if flag ~= 0, return, end
    logDet = 2*sum(log(diag(L)));
    if ~isempty(moments)
        T = L\eye(size(M, 1));
        average = sum((T'*T).*moments, 'all');
    end
end

function [Minv, d, flag] = refresh(rows, M)
    % Inverse and prediction variance of every row from a new factor.
    Minv = [];
    d = [];
    [L, flag] = chol(M, 'lower');
    if flag ~= 0, return, end
    Minv = L'\(L\eye(size(M, 1)));
    d = sum((rows/L').^2, 2);
end

function phi = momentVariance(rows, Minv, moments)
    % c*inv(M)*B*inv(M)*c' of every row c.
    Z = rows*Minv;
    phi = sum((Z*moments).*Z, 2);
end

function design = sortedWithinCells(design, layout)
    % Runs of one whole plot and block are interchangeable; runs of different
    % ones are not.
    free = find(layout.Free);
    cells = layout.Cell(free);
    chosen = design(free);
    [~, place] = sort(cells);                     % stable: ascending runs in each cell
    [~, order] = sortrows([cells, chosen]);
    design(free(place)) = chosen(order);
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
