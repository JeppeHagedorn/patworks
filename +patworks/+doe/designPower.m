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
    %       DF, DFE          - degrees of freedom of the term and of the
    %                          residual
    %       EffectSize       - effect the power is computed for (NaN with
    %                          Coefficients)
    %       Noncentrality    - noncentrality of the F test
    %       Power            - probability of detecting the effect; NaN when
    %                          the plan leaves no residual degrees of freedom
    %       DetectableEffect - smallest effect detected with probability
    %                          TargetPower; NaN without residual degrees of
    %                          freedom, with Coefficients, or when the
    %                          noncentrality it needs is above 1e6
    %
    %   Notes:
    %       The test is the partial F test of each term given the others, with
    %       effect coding of categorical factors. Runs are assumed independent
    %       with equal variance. If factors are hard to change or runs fall
    %       into blocks, a warning says that this does not hold; the power is
    %       then too high for the hard-to-change factors.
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
    [always, dfe] = errorStructure(plan, matrix);
    groups = patworks.doe.internal.termGroups(plan.Schema, info);
    sums = patworks.doe.internal.termSumsOfSquares(testMatrix, groups, ...
        zeros(size(matrix, 1), 0), "partial", always);
    rows = reshape(find(any(groups.Signature > 0, 2)), [], 1);
    numTerms = numel(rows);
    df = sums.DF(rows);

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
            noncentrality(k) = sum((sums.U{rows(k)}.'*expected).^2);
        end
        noncentrality(noncentrality <= 1e-24*sum(expected.^2)) = 0;    % rounding
    else
        effect = effectColumn(double(options.EffectSize), sd, groups.Label(rows));
        patterns = patworks.doe.internal.effectPatterns(plan.Schema, ...
            plan.PhysicalRuns, groups, matrix);
        unit = NaN(numTerms, 1);       % noncentrality of an effect of one standard deviation
        for k = 1:numTerms
            % The least favorable pair of labels, part or pair of parts.
            each = sum((sums.U{rows(k)}.'*patterns{rows(k)}).^2, 1);
            if ~isempty(each), unit(k) = min(each); end
        end
        noncentrality = (effect/sd).^2.*unit;
    end

    power = NaN(numTerms, 1);
    detectable = NaN(numTerms, 1);
    if dfe > 0
        for numerator = reshape(unique(df), 1, [])
            critical = criticalF(alpha, numerator, dfe);
            same = reshape(find(df == numerator), 1, []);
            for k = same
                power(k) = patworks.doe.internal.noncentralFUpperTail( ...
                    critical, numerator, dfe, noncentrality(k));
            end
            if ~planned
                detectable(same) = sd*sqrt(requiredNoncentrality( ...
                    target, critical, numerator, dfe)./unit(same));
            end
        end
    end
    result = table(groups.Label(rows), df, repmat(dfe, numTerms, 1), effect, ...
        noncentrality, power, detectable, VariableNames=["Term","DF","DFE", ...
        "EffectSize","Noncentrality","Power","DetectableEffect"]);
    result.Properties.Description = "Power of the partial F test of every term; " + ...
        "assumes independent runs with equal variance.";
end

function [always, dfe] = errorStructure(plan, matrix)
    % Columns that every comparison model holds and the residual degrees of
    % freedom. All assumptions on the errors of the runs are made here.
    if isfield(plan, 'ErrorStructure') && plan.ErrorStructure.Structured
        error('patworks:doe:StructuredPlan', ...
            'Power for plans with whole plots or block effects is not available.');
    end
    hard = isfield(plan, 'Provenance') && isfield(plan.Provenance, 'HardToChange') && ...
        ~isempty(plan.Provenance.HardToChange);
    blocked = isfield(plan, 'Blocks') && numel(unique(plan.Blocks)) > 1;
    if hard || blocked
        warning('patworks:doe:PowerAssumption', ...
            ['The plan has hard-to-change factors or blocks; this power assumes fully ' ...
            'independent runs and is too high for hard-to-change factors.']);
    end
    always = zeros(size(matrix, 1), 0);
    dfe = size(matrix, 1) - size(matrix, 2);
end

function [matrix, testMatrix, info] = modelMatrices(plan)
    % Model matrix of the fit (treatment coding) and the one whose columns the
    % partial tests compare: effect coding when it describes the same model.
    [matrix, info] = patworks.doe.modelMatrix(plan.Schema, plan.PhysicalRuns, ...
        Model=plan.Model, Terms=plan.Terms, CategoryCoding="treatment");
    if ~hasFullColumnRank(matrix)
        error('patworks:doe:RankDeficient', ...
            'The plan cannot estimate its stated model; power is not defined.');
    end
    testMatrix = matrix;
    if any(plan.Schema.Types == "categorical")
        effectCoded = patworks.doe.modelMatrix(plan.Schema, plan.PhysicalRuns, ...
            Model=plan.Model, Terms=plan.Terms, CategoryCoding="effect");
        [basis, ~] = qr(matrix, "econ");
        outside = effectCoded - basis*(basis.'*effectCoded);
        if hasFullColumnRank(effectCoded) && ...
                norm(outside, "fro") <= 1e-8*norm(effectCoded, "fro")
            testMatrix = effectCoded;
        end
    end
end

function full = hasFullColumnRank(matrix)
    singular = svd(matrix);
    full = sum(singular > max(size(matrix))*eps(max([singular; 1]))) == size(matrix, 2);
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
