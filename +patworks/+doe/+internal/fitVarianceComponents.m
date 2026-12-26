function [fits, df] = fitVarianceComponents(X, Y, indicators, names)
    %fitVarianceComponents - REML variances and fixed effects of a mixed model
    %   FITS = fitVarianceComponents(X, Y, INDICATORS, NAMES) fits, separately
    %   to every column y of Y,
    %       y = X*b + INDICATORS{1}*u1 + ... + e
    %   with independent normal effects u and errors e. X (runs by terms) holds
    %   all fixed effects, block contrasts included, and has full column rank.
    %   INDICATORS is a cell row with one or two indicator matrices, the
    %   outermost first: random blocks, then whole plots inside them. NAMES is
    %   a string row with their names, "Block" and "WholePlot".
    %
    %   FITS is a struct row with one element per response: the fields of
    %   kenwardRoger with Theta = the variances [u1 ... e], and
    %       AtZero  - true for a variance that is estimated as zero. It stays
    %                 in the degrees of freedom of the fixed effects: with a
    %                 whole-plot variance of zero, whole-plot factors are still
    %                 compared between whole plots
    %       Defined - false when X explains the response exactly. The variances
    %                 are then zero, standard errors are zero and degrees of
    %                 freedom are NaN
    %   DF holds the degrees of freedom behind each variance.
    %
    %   The restricted likelihood is maximised over the ratios of the variances
    %   to that of e: from a grid, by a one-dimensional search for each
    %   variance with the other at zero, and for two variances also by a
    %   simplex search. Fisher scoring then removes the tolerance of the search,
    %   as long as the likelihood does not drop. A variance of zero wins ties.
    %
    %   Errors: patworks:doe:VarianceComponents when a variance has no degrees
    %   of freedom, or when the runs of a group do not vary.
    %
    %   References:
    %       Patterson, H.D. and Thompson, R. (1971). Recovery of inter-block
    %         information when block sizes are unequal. Biometrika 58, 545-554.
    %
    %   See also kenwardRoger, errorStructure, errorDegreesOfFreedom
    [df, basis] = patworks.doe.internal.errorDegreesOfFreedom(X, indicators);
    if any(df < 1), noDegreesOfFreedom(names, df < 1); end
    [n, p] = size(X);
    parts = numel(names) + 1;
    [Q, R] = qr(X, 0);
    identity = eye(n);
    Z = [reshape(indicators, 1, []), {identity}];
    fits = cell(1, size(Y, 2));
    for column = 1:size(Y, 2)
        y = Y(:, column);
        residual = y - Q*(Q.'*y);
        within = y - basis*(basis.'*y);
        if norm(residual) <= 1e-12*norm(y)
            fit = struct('Coefficients', R\(Q.'*y), 'R', R, 'Slope', zeros(p, p, parts), ...
                'Adjusted', zeros(p), 'W', NaN(parts), 'Score', NaN(parts, 1), ...
                'Theta', zeros(1, parts));
            fit.Defined = false;
        elseif norm(within) <= 1e-12*norm(y)
            noVariation(names(end), column);
        else
            unit = norm(residual)/sqrt(n - p);
            theta = estimate(X, residual/unit, Z);
            if max(theta) > 1e8*theta(end)
                noVariation(names(end), column);
            end
            fit = patworks.doe.internal.kenwardRoger(X, y, Z, theta*unit^2);
            fit.Defined = true;
        end
        fit.AtZero = fit.Theta == 0;
        fits{column} = fit;
    end
    fits = [fits{:}];
end

function theta = estimate(X, y, Z)
    % Y is the least-squares residual, scaled to variance one.
    count = numel(Z) - 1;
    products = cellfun(@(z) z*z.', Z(1:count), 'UniformOutput', false);
    objective = @(eta) criterion(eta, X, y, products);
    ratio = @(share) share./(1 - share);         % share = eta/(1+eta)
    best = zeros(1, count);
    lowest = objective(best);

    shares = linspace(0, 1, 42);
    shares(end) = 1 - 1e-9;
    settings = optimset('Display', 'off', 'TolX', 1e-10);
    for k = 1:count
        unitVector = double((1:count) == k);
        alone = @(share) objective(ratio(share)*unitVector);
        values = arrayfun(alone, shares(1:end-1));
        [~, i] = min(values);
        share = fminbnd(alone, shares(max(i - 1, 1)), shares(i + 1), settings);
        [best, lowest] = better(best, lowest, ratio(share)*unitVector, objective);
    end
    if count == 2
        shares = linspace(0.04, 0.96, 12);
        start = [0, 0];
        startValue = Inf;
        for a = shares
            for b = shares
                value = objective(ratio([a, b]));
                if value < startValue
                    startValue = value;
                    start = ratio([a, b]);
                end
            end
        end
        fromLog = @(s) exp(min(max(s, -20), 20));
        settings = optimset('Display', 'off', 'TolX', 1e-10, 'TolFun', 1e-12, ...
            'MaxIter', 2000, 'MaxFunEvals', 4000);
        found = fminsearch(@(s) objective(fromLog(s)), log(start), settings);
        best = better(best, lowest, fromLog(found), objective);
    end

    [theta, lowest] = polished(best, X, y, Z, objective);
    % The simplex search cannot reach zero. Try it only now: before scoring, a
    % search that stopped early can look like a tie.
    for k = find(theta(1:count) > 0)
        trial = theta(1:count)/theta(end);
        trial(k) = 0;
        if objective(trial) <= lowest + 1e-10*max(1, abs(lowest))
            theta = polished(trial, X, y, Z, objective);
        end
    end
end

function [theta, value] = polished(eta, X, y, Z, objective)
    % Variances and criterion after Fisher scoring from the variance ratios
    % ETA. Zeros stay zero. The start is kept when the likelihood drops.
    [value, variance] = objective(eta);
    theta = [eta, 1]*variance;
    active = theta > 0;
    refined = zeros(size(theta));
    refined(active) = scoring(X, y, Z(active), theta(active));
    refinedValue = objective(refined(1:end-1)/refined(end));
    if refinedValue <= value + 1e-9*max(1, abs(value))
        theta = refined;
        value = refinedValue;
    end
end

function [best, lowest] = better(best, lowest, trial, objective)
    value = objective(trial);
    if value < lowest - 1e-10*max(1, abs(lowest))
        best = trial;
        lowest = value;
    end
end

function [value, variance] = criterion(eta, X, y, products)
    % -2 times the log restricted likelihood at the variance ratios ETA, up to
    % a constant, and the run-to-run variance that maximises it.
    [n, p] = size(X);
    H = eye(n);
    for k = 1:numel(products)
        H = H + eta(k)*products{k};
    end
    L = chol(H, 'lower');
    [Q, R] = qr(L\X, 0);
    rest = L\y;
    rest = rest - Q*(Q.'*rest);
    rss = rest.'*rest;
    variance = rss/(n - p);
    value = 2*sum(log(diag(L))) + 2*sum(log(abs(diag(R)))) + (n - p)*log(rss);
end

function theta = scoring(X, y, Z, theta)
    % Fixed point of Fisher scoring; stops before a variance reaches zero.
    previous = Inf;
    for step = 1:100
        at = patworks.doe.internal.kenwardRoger(X, y, Z, theta);
        next = (at.W*at.Score).'/2;
        if ~all(next > 0), return; end           % also when NaN
        change = max(abs(next - theta)./theta);
        theta = next;
        if change < 1e-13 || (change < 1e-10 && change >= previous), return; end
        previous = change;
    end
end

function group = groupName(name)
    if name == "Block", group = "random block"; else, group = "whole plot"; end
end

function noVariation(name, column)
    group = groupName(name);
    error('patworks:doe:VarianceComponents', ...
        ['Response %d hardly varies between the runs of one %s, so the variances cannot ' ...
        'be estimated. Give every run its own measured value, not the mean of its %s.'], ...
        column, group, group);
end

function noDegreesOfFreedom(names, missing)
    % What cannot be compared, and what would allow it. MISSING has one
    % element per name and a last one for the runs.
    inner = groupName(names(end));
    groups = [names, "Run"];
    remedies = groups;
    for k = 1:numel(groups)
        switch groups(k)
            case "Block"
                groups(k) = "blocks";
                remedies(k) = "Add blocks, or fit fewer terms in the factors that only " + ...
                    "change between blocks.";
            case "WholePlot"
                groups(k) = "whole plots";
                remedies(k) = "A plan with one whole plot per setting never has any. Repeat " + ...
                    "settings in new whole plots (NumWholePlots or WholePlots in " + ...
                    "patworks.doe.design), or fit fewer terms in the hard-to-change factors.";
            otherwise
                groups(k) = "the runs of one " + inner;
                remedies(k) = "Make more runs per " + inner + ", or fit fewer terms.";
        end
    end
    error('patworks:doe:VarianceComponents', ...
        ['The model leaves no degrees of freedom between %s, so their variance cannot be ' ...
        'estimated. %s'], strjoin(groups(missing), " or between "), ...
        strjoin(remedies(missing), " "));
end
