function result = designPower(plan, options)
    %designPower - Chance that a plan detects an effect of a given size
    %   RESULT = patworks.doe.designPower(PLAN, ResidualSD=S, EffectSize=E)
    %   returns, for every term of the plan's model, the probability that the
    %   analysis of the experiment finds the term significant when it changes
    %   the response by E and single runs scatter with standard deviation S.
    %   Use it before the experiment to judge whether the plan has enough runs,
    %   and to see the smallest effect that it finds reliably.
    %
    %   Inputs:
    %       PLAN - struct from patworks.doe.design
    %
    %   Options:
    %       ResidualSD   - standard deviation of the response between repeated
    %                      runs at the same settings, in response units
    %                      (default 1). With the default, effect sizes are in
    %                      units of this standard deviation
    %       EffectSize   - size of the effect to detect, in response units: the
    %                      largest change of the response over the declared
    %                      bounds that the term causes beyond its lower-order
    %                      terms. One value, or one per row of RESULT (default
    %                      [] = 2*ResidualSD)
    %       Coefficients - planned model coefficients instead of EffectSize, one
    %                      per term in the order of PLAN.ModelInfo.TermNames and
    %                      on the scale of ResponseSurfaceModel.Coefficients
    %                      (default [] = use EffectSize)
    %       Alpha        - significance level of the test (default 0.05)
    %       TargetPower  - power that defines DetectableEffect; larger than
    %                      Alpha (default 0.8)
    %
    %   Result (table, one row per model term, without the intercept):
    %       Term             - term name; the labels of a categorical factor and
    %                          the parts of a mixture form one term
    %       DF, DFE          - degrees of freedom of the term and of the error
    %                          it is compared with, after fixed block effects.
    %                          DFE is one number for independent runs. With
    %                          whole plots or random blocks every term has its
    %                          own, usually not a whole number
    %       EffectSize       - effect the power is computed for (NaN with
    %                          Coefficients)
    %       Noncentrality    - noncentrality of the F test; with whole plots or
    %                          random blocks after the scale factor of Kenward
    %                          and Roger, which is 1 for one degree of freedom
    %       Power            - probability of detecting the effect; NaN when
    %                          the plan leaves no residual degrees of freedom,
    %                          or none for one of its variances
    %       DetectableEffect - smallest effect detected with probability
    %                          TargetPower; NaN without residual degrees of
    %                          freedom, with Coefficients, or when the
    %                          noncentrality it needs is above 1e6
    %
    %   Notes:
    %       The test is the partial F test of each term given the others, with
    %       effect coding of categorical factors. Runs are assumed independent
    %       with equal variance, unless the plan was made with whole plots or
    %       with block effects.
    %
    %       A plan made with BlockEffects="fixed" is judged as fitResponseSurface
    %       fits it with Blocks: every term is adjusted for the block effects,
    %       which also cost degrees of freedom, and ResidualSD is the scatter
    %       inside a block.
    %
    %       A plan with whole plots or random blocks is judged with the
    %       Kenward-Roger tests of fitResponseSurface, at the variance ratios
    %       that the plan assumes (WholePlotVarianceRatio and
    %       BlockVarianceRatio of design). ResidualSD is then the scatter
    %       between runs of one whole plot. Terms of hard-to-change factors are
    %       compared with the scatter between whole plots: more whole plots
    %       raise their power, more runs per whole plot hardly do. The real
    %       analysis estimates the variances, so the power is approximate when
    %       there are few whole plots or blocks.
    %
    %       If the plan names hard-to-change factors or blocks but does not
    %       allow for them, a warning says that the assumption does not hold;
    %       the power is then too high for the hard-to-change factors.
    %
    %       What an effect of size E means:
    %         "X1"        the response changes by E between the two bounds
    %         "X1:X2"     the effect of X1 is E larger at the upper bound of X2
    %                     than its average, and E smaller at the lower bound
    %         "X1^2"      the middle lies E above or below the mean of the two
    %                     bounds
    %         "Catalyst"  two labels differ by E and the others lie midway
    %         "mixture"   the response changes by E between the attainable
    %                     bounds of one part
    %         "X1:mixture" as "X1:X2", with one part in the place of X2
    %         "mixture^2" blending of two parts bends the response by E away
    %                     from linear blending. In a narrow region even strong
    %                     blending bends the response only a little
    %       A term with several labels or parts reports the least favorable
    %       pair or part; the power for any other one is at least as high.
    %       Constraints on the region (ConstraintFcn) do not change the meaning
    %       of E. A model without the lower-order terms of a term cannot
    %       represent these shapes; E is then the range of the plain product.
    %       Mixture terms above the second degree, and "mixture^2" with more
    %       than 14 parts, give NaN with EffectSize; use Coefficients.
    %
    %       A saturated plan has no residual degrees of freedom: add
    %       replicates or center points.
    %
    %   References:
    %       Cohen, J. (1988). Statistical Power Analysis for the Behavioral
    %         Sciences, 2nd ed. Lawrence Erlbaum.
    %       Johnson, N.L., Kotz, S. and Balakrishnan, N. (1995). Continuous
    %         Univariate Distributions, vol. 2, 2nd ed. Wiley (noncentral F).
    %       Kenward, M.G. and Roger, J.H. (1997). Small sample inference for
    %         fixed effects from restricted maximum likelihood. Biometrics 53,
    %         983-997.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       result = patworks.doe.designPower(plan, ResidualSD=0.4, EffectSize=1)
    %
    %   See also design, diagnostics, aliasMatrix, fitResponseSurface
    arguments
        plan (1,1) struct
        options.ResidualSD (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1
        options.EffectSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = []
        options.Coefficients {mustBeNumeric,mustBeReal,mustBeFinite} = []
        options.Alpha (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
            mustBeGreaterThan(options.Alpha,0),mustBeLessThan(options.Alpha,1)} = 0.05
        options.TargetPower (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
            mustBeGreaterThan(options.TargetPower,0),mustBeLessThan(options.TargetPower,1)} = 0.8
    end
    sd = double(options.ResidualSD);
    alpha = double(options.Alpha);
    target = double(options.TargetPower);
    if target <= alpha
        error('patworks:doe:TargetPower', 'TargetPower must be larger than Alpha.');
    end
    planned = ~isempty(options.Coefficients);
    if planned && ~isempty(options.EffectSize)
        error('patworks:doe:EffectSize', 'Supply EffectSize or Coefficients, not both.');
    end

    [matrix, testMatrix, info] = modelMatrices(plan);
    [always, errors, assumption] = errorAssumptions(plan, matrix);
    groups = patworks.doe.internal.termGroups(plan.Schema, info);
    sums = patworks.doe.internal.termSumsOfSquares(testMatrix, groups, ...
        zeros(size(matrix, 1), 0), "partial", always);
    rows = reshape(find(any(groups.Signature > 0, 2)), [], 1);
    numTerms = numel(rows);
    df = sums.DF(rows);
    bases = sums.U(rows);
    [dfe, scale, factors] = errorTerms(errors, matrix, always, bases);

    if planned
        coefficients = double(reshape(options.Coefficients, [], 1));
        if ~isvector(options.Coefficients) || numel(coefficients) ~= size(matrix, 2)
            error('patworks:doe:EffectSize', ...
                'Coefficients needs %d values, one per model term: %s.', ...
                size(matrix, 2), strjoin(info.TermNames, ", "));
        end
        effect = NaN(numTerms, 1);
        unit = NaN(numTerms, 1);
        noncentrality = zeros(numTerms, 1);
        expected = matrix*coefficients/sd;
        for k = 1:numTerms
            noncentrality(k) = scale(k)*sum(standardized(bases{k}, factors{k}, expected).^2);
        end
        noncentrality(noncentrality <= 1e-24*sum(expected.^2)) = 0;    % rounding
    else
        effect = effectColumn(double(options.EffectSize), sd, groups.Label(rows));
        patterns = patworks.doe.internal.effectPatterns(plan.Schema, ...
            plan.PhysicalRuns, groups, matrix);
        unit = NaN(numTerms, 1);       % noncentrality of an effect of one standard deviation
        for k = 1:numTerms
            % The least favorable pair of labels, part or pair of parts.
            each = sum(standardized(bases{k}, factors{k}, patterns{rows(k)}).^2, 1);
            if ~isempty(each), unit(k) = scale(k)*min(each); end
        end
        noncentrality = (effect/sd).^2.*unit;
    end

    power = NaN(numTerms, 1);
    detectable = NaN(numTerms, 1);
    tests = unique([df, dfe], 'rows');       % terms with the same F distribution
    for test = tests(tests(:, 2) > 0, :).'
        numerator = test(1); denominator = test(2);
        critical = criticalF(alpha, numerator, denominator);
        same = reshape(find(df == numerator & dfe == denominator), 1, []);
        for k = same
            power(k) = patworks.doe.internal.noncentralFUpperTail( ...
                critical, numerator, denominator, noncentrality(k));
        end
        if ~planned
            detectable(same) = sd*sqrt(requiredNoncentrality( ...
                target, critical, numerator, denominator)./unit(same));
        end
    end
    result = table(groups.Label(rows), df, dfe, effect, ...
        noncentrality, power, detectable, VariableNames=["Term","DF","DFE", ...
        "EffectSize","Noncentrality","Power","DetectableEffect"]);
    result.Properties.Description = "Power of the partial F test of every term; " + ...
        "assumes " + assumption + ".";
end

function [always, errors, assumption] = errorAssumptions(plan, matrix)
    % All assumptions on the errors of the runs are made here: the columns that
    % every comparison model holds (fixed block effects), the covariance of the
    % runs ([] when they are independent) and the sentence for the result.
    always = zeros(size(matrix, 1), 0);
    assumption = "independent runs with equal variance";
    [structure, errors] = patworks.doe.internal.planErrors(plan);
    hasPlots = false; hasBlocks = false;     % shared errors
    if structure.Structured
        always = errors.BlockColumns;        % none unless the blocks are fixed
        if ~isempty(always)
            degrees = patworks.doe.internal.errorDegreesOfFreedom(matrix, {always});
            if degrees(1) < size(always, 2)
                error('patworks:doe:RankDeficient', ...
                    ['Model terms are confounded with the blocks of the plan; power is not ' ...
                    'defined.']);
            end
        end
        hasPlots = ~isempty(errors.PlotIndicator);
        hasBlocks = ~isempty(errors.BlockIndicator);
        shared = strings(1, 0);
        if hasPlots
            shared(end+1) = sprintf("whole plots with %g", structure.WholePlotVarianceRatio);
        end
        if hasBlocks
            shared(end+1) = sprintf("random blocks with %g", structure.BlockVarianceRatio);
        end
        if isempty(shared)
            errors = [];
        else
            errors.VarianceRatios = [structure.BlockVarianceRatio, structure.WholePlotVarianceRatio];
            assumption = strjoin(shared, " and ") + ...
                " times the run-to-run variance (Kenward-Roger tests)";
        end
        if ~isempty(always), assumption = assumption + " inside the fixed blocks"; end
    end
    hard = ~hasPlots && isfield(plan, 'Provenance') && ...
        isfield(plan.Provenance, 'HardToChange') && ~isempty(plan.Provenance.HardToChange);
    blocked = ~hasBlocks && isempty(always) && isfield(plan, 'Blocks') && ...
        numel(unique(plan.Blocks)) > 1;
    if hard || blocked
        warning('patworks:doe:PowerAssumption', ...
            ['The plan has hard-to-change factors or blocks that it does not allow for. This ' ...
            'power ignores them and is too high for hard-to-change factors. Give design ' ...
            'NumWholePlots or WholePlots for these factors, and BlockEffects="fixed" for blocks.']);
    end
end

function [dfe, scale, factors] = errorTerms(errors, matrix, always, bases)
    % What the test of every term compares it with: the error degrees of
    % freedom, the scale factor of the F statistic and, for runs with shared
    % errors, the FACTORS that standardized needs. For independent runs the
    % bases themselves are the test and FACTORS holds [].
    numTerms = numel(bases);
    [numRuns, numColumns] = size(matrix);
    scale = ones(numTerms, 1);
    factors = cell(numTerms, 1);
    if isempty(errors)
        dfe = repmat(numRuns - numColumns - size(always, 2), numTerms, 1);
        return
    end
    dfe = NaN(numTerms, 1);
    indicators = {errors.BlockIndicator, errors.PlotIndicator};
    present = ~cellfun(@isempty, indicators);
    fixed = [matrix, always];
    degrees = patworks.doe.internal.errorDegreesOfFreedom(fixed, indicators(present));
    estimable = all(degrees >= 1);           % else fitResponseSurface refuses the plan
    if estimable
        variances = [errors.VarianceRatios(present), 1];
        fit = patworks.doe.internal.kenwardRoger(fixed, zeros(numRuns, 1), ...
            [indicators(present), {eye(numRuns)}], variances);
        fit.Defined = true;                  % the variances are given
    end
    [~, R] = qr(errors.Factor*matrix, 0);    % inv(R'*R) is the covariance at SD 1
    for k = 1:numTerms
        contrast = bases{k}.'*matrix;        % the test of fitResponseSurface
        [~, factors{k}] = qr((contrast/R).', 0);
        if estimable
            [~, ~, dfe(k), scale(k)] = patworks.doe.internal.mixedContrastTest(fit, ...
                [contrast, zeros(size(contrast, 1), size(always, 2))]);
        end
    end
end

function values = standardized(basis, factor, response)
    % The part of RESPONSE that belongs to the term of BASIS, in units of its
    % standard error. The sum of squares is the noncentrality of the test.
    values = basis.'*response;
    if ~isempty(factor), values = factor.'\values; end
end

function [matrix, testMatrix, info] = modelMatrices(plan)
    % Model matrix of the fit (treatment coding) and the one whose columns the
    % partial tests compare: effect coding when it describes the same model.
    [matrix, info] = patworks.doe.modelMatrix(plan.Schema, plan.PhysicalRuns, ...
        Model=plan.Model, Terms=plan.Terms, CategoryCoding="treatment");
    if patworks.doe.internal.modelRank(matrix, plan.Schema) < size(matrix, 2)
        error('patworks:doe:RankDeficient', ...
            'The plan cannot estimate its stated model; power is not defined.');
    end
    testMatrix = patworks.doe.internal.effectCoding(plan.Schema, plan.PhysicalRuns, ...
        plan.Model, plan.Terms, matrix);
end

function effect = effectColumn(effect, sd, labels)
    % One effect size per term.
    if isempty(effect), effect = 2*sd; end
    if isscalar(effect)
        effect = repmat(effect, numel(labels), 1);
    elseif ~isvector(effect) || numel(effect) ~= numel(labels)
        error('patworks:doe:EffectSize', ...
            'EffectSize needs one value, or %d values for the terms: %s.', ...
            numel(labels), strjoin(reshape(labels, 1, []), ", "));
    end
    effect = reshape(effect, [], 1);
end

function critical = criticalF(alpha, df1, df2)
    % Value that a central F variable exceeds with probability ALPHA.
    tail = betaincinv(alpha, df2/2, df1/2);
    critical = df2*(1/tail - 1)/df1;
end

function lambda = requiredNoncentrality(target, critical, df1, df2)
    % Smallest noncentrality with power TARGET, by bisection: the power grows
    % with the noncentrality. NaN above the limit of noncentralFUpperTail.
    low = 0; high = 1;
    while patworks.doe.internal.noncentralFUpperTail(critical, df1, df2, high) < target
        if high >= 1e6
            lambda = NaN;
            return
        end
        low = high; high = min(2*high, 1e6);
    end
    for step = 1:60
        middle = (low + high)/2;
        if patworks.doe.internal.noncentralFUpperTail(critical, df1, df2, middle) < target
            low = middle;
        else
            high = middle;
        end
    end
    lambda = high;
end
