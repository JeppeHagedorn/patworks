function [components,precision,notes] = precisionStudy(data,factors,condition,options,interrupt)
    %precisionStudy - Variance components and precision SDs from within-level pair contrasts
    %   [COMPONENTS,PRECISION,NOTES] = precisionStudy(DATA,FACTORS,CONDITION,OPTIONS)
    %   estimates the precision of patworks.validation.assessMethodPerformance
    %   for one condition. precisionStudy(..., INTERRUPT) calls the
    %   function handle INTERRUPT(B, NumSimulations) after bootstrap draw B
    %   and stops with patworks:validation:Interrupted when it returns true
    %   (checkInterrupt); [] or no INTERRUPT never stops.
    %
    %   Inputs:
    %       DATA      - table of the condition's validation rows (one row per
    %                   scan) with Result, Level (common material) and one ID
    %                   column per factor
    %       FACTORS   - string row of the factor columns present, a subset of
    %                   "Preparation","Day","Analyst","Instrument","Lab"
    %       CONDITION - condition label copied into the outputs and notes
    %       OPTIONS   - assessMethodPerformance options; uses ScansPerResult,
    %                   NumSimulations, Seed and Confidence
    %   Outputs:
    %       COMPONENTS - one row per source ("Scan", then FACTORS): Groups
    %                    (distinct IDs), Variance, SD and the bootstrap
    %                    Lower/Upper SD limits
    %       PRECISION  - one row per scope (scan, repeatability,
    %                    intermediate, reproducibility): SD, Lower, Upper and
    %                    the Reason a value is or is not estimable
    %       NOTES      - rows omitted and factors that cannot be separated
    %
    %   Model. Row i of level l is y_i = m_l + sum_f u_f(id_f(i)) + e_i, with
    %   fixed level means m_l, independent random effects u_f ~ (0, s2_f) per
    %   ID of factor f, and scan error e_i ~ (0, s2_scan). For two rows i, j of
    %   the same level, m_l cancels and
    %       E[(y_i - y_j)^2]/2 = s2_scan + sum over {f : id_f(i) ~= id_f(j)} s2_f.
    %   Pairs are grouped by the exact set of factors whose IDs they share
    %   (their "pattern"); the mean half squared difference of a pattern
    %   estimates the right-hand side for it. The variances are the
    %   nonnegative least-squares solution of these equations, each weighted
    %   by its number of pairs (method of moments; contrastDesign and
    %   fitVariances). Crossed, nested and unbalanced layouts need no special
    %   case. For a balanced nested layout the equations are exactly
    %   determined and give the classical ANOVA estimates of ISO 5725-2 and
    %   ISO 5725-3 (when none is negative; MethodPerformanceTest pins one
    %   such design); otherwise the estimator is a pair-weighted least-squares
    %   fit, comparable to but not identical with ANOVA or REML. NNLS sets a
    %   component that would be negative to zero (a boundary estimate).
    %
    %   Intervals. A parametric bootstrap conditional on the observed
    %   layout: NumSimulations data sets of normal scan errors and effects
    %   with the fitted variances, drawn from a private mt19937ar stream
    %   seeded with Seed (the global stream is untouched), each refitted
    %   with the same design; Lower and Upper are the (1-Confidence)/2 and
    %   (1+Confidence)/2 percentiles of the refitted variances, square-rooted.
    %   They are approximate percentile intervals, not exact ones.
    %
    %   References: ISO 5725-2:2019 and ISO 5725-3 (precision experiments
    %   and their ANOVA estimates); ICH Q2(R2) (2023), precision.
    %
    %   See also patworks.validation.assessMethodPerformance
    if nargin<5
        interrupt = [];
    end
    eligible = isfinite(data.Result) & ~ismissing(data.Level);
    for factor = factors
        eligible = eligible & ~ismissing(data.(factor));
    end
    omitted = nnz(~eligible);
    data = data(eligible,:);
    sources = ["Scan",factors];
    p = numel(sources);
    notes = strings(0,1);
    if omitted>0
        notes(end+1,1) = condition+": "+omitted+" validation rows omitted from precision (missing result, material level or factor ID).";
    end
    id = zeros(height(data),p-1);
    for j = 1:p-1
        id(:,j) = findgroups(data.(factors(j)));
    end
    level = findgroups(data.Level);
    % Pairs are only formed within a level, so the fixed level means
    % cancel from every contrast.
    design = contrastDesign(id,level);
    estimate = fitVariances(design,data.Result);
    nGroups = [height(data),arrayfun(@(j)numel(unique(id(:,j))),1:p-1)];
    varying = nGroups>1;
    % Scope targets: weights on [s2_scan, s2_factor...] whose sum is the
    % variance of one reported result at that scope.
    %   scan            = s2_scan/ScansPerResult (repeat acquisitions of one
    %                     prepared material, averaged as reported)
    %   repeatability   = scan + s2_Preparation (fresh preparations, same
    %                     conditions; ISO 5725 repeatability)
    %   intermediate    = repeatability + the Day, Analyst and Instrument
    %                     components that vary in the study (ISO 5725-3
    %                     intermediate precision)
    %   reproducibility = intermediate + s2_Lab (ISO 5725-2 reproducibility)
    perScan = zeros(1,p); perScan(1) = 1/options.ScansPerResult;
    sameDay = perScan + double(sources=="Preparation");
    withinLab = sameDay + ismember(sources,["Day","Analyst","Instrument"]).*varying;
    acrossLabs = withinLab + double(sources=="Lab");
    targets = [eye(p);perScan;sameDay;withinLab;acrossLabs];
    % An estimable contrast lies in the row space of the design, even
    % when individual columns (for example day and analyst) are aliased.
    % Targets are 0/1 (or 1/ScansPerResult) vectors, so a residual of
    % their projection above 1e-8 is not round-off of pinv: the target
    % has a part outside the row space and is not estimable.
    projector = pinv(design.A)*design.A;
    estimable = vecnorm(targets-targets*projector,2,2)<1e-8;
    hasPrep = ismember("Preparation",factors);
    hasPrepVariation = any(sources=="Preparation" & varying);
    hasWithin = any(ismember(sources,["Day","Analyst","Instrument"]) & varying);
    hasLabs = any(sources=="Lab" & varying);
    supported = [hasPrep;hasPrepVariation;hasPrepVariation && hasWithin;hasPrepVariation && hasLabs];
    estimable(p+1:end) = estimable(p+1:end) & supported;
    values = targets*estimate;
    values(~estimable) = NaN;
    aliased = sources(~estimable(1:p)' & varying);
    if ~isempty(aliased)
        notes(end+1,1) = condition + ": " + strjoin(aliased,", ") + ...
            " cannot be separated. Repeat preparations/scans or cross the affected factors on common material.";
    end
    bounds = nan(size(targets,1),2);
    if options.NumSimulations>0 && any(isfinite(values) & values>0)
        % Parametric bootstrap conditional on the observed study layout:
        % normal scan errors and one normal effect per factor ID with the
        % fitted (nonnegative) variances, without level means (they cancel
        % in the contrasts), refitted with the same design. Percentile
        % limits of the refitted variances; a private stream, so the
        % global random state is not used.
        stream = RandStream('mt19937ar','Seed',options.Seed);
        simulations = zeros(size(targets,1),options.NumSimulations);
        for b = 1:options.NumSimulations
            y = sqrt(estimate(1))*randn(stream,height(data),1);
            for j = 1:p-1
                effects = sqrt(estimate(j+1))*randn(stream,nGroups(j+1),1);
                y = y + effects(id(:,j));
            end
            simulations(:,b) = targets*fitVariances(design,y);
            patworks.validation.internal.checkInterrupt(interrupt,b,options.NumSimulations);
        end
        tail = (1-options.Confidence)/2;
        bounds = quantile(simulations,[tail,1-tail],2);
        bounds(~estimable | values<=0,:) = NaN;
    end
    components = table(repmat(condition,p,1),sources',nGroups',values(1:p), ...
        sqrt(values(1:p)),sqrt(bounds(1:p,1)),sqrt(bounds(1:p,2)), ...
        VariableNames=["Condition","Source","Groups","Variance","SD","Lower","Upper"]);
    scope = ["scan";"repeatability";"intermediate";"reproducibility"];
    reason = repmat("Estimated from independent random effects at a common material level.",4,1);
    reason(~estimable(p+1:end)) = "Required contrasts are confounded or lack independent replicates.";
    if ~hasPrep, reason(1:4) = "Supply Preparation IDs to separate rescans from fresh preparations."; end
    if ~hasWithin, reason(3) = "Vary day, analyst or instrument within a laboratory."; end
    if ~hasLabs, reason(4) = "Measure common materials in multiple independently identified laboratories."; end
    precision = table(repmat(condition,4,1),scope,repmat(options.ScansPerResult,4,1), ...
        sqrt(values(p+1:end)),sqrt(bounds(p+1:end,1)),sqrt(bounds(p+1:end,2)),reason, ...
        VariableNames=["Condition","Scope","ScansPerResult","SD","Lower","Upper","Reason"]);
end

function design = contrastDesign(id,level)
    %contrastDesign - Moment equations of the pair contrasts of one layout
    %   Mask k (bit j set = factor j shared) defines groups of rows with
    %   the same level and the same IDs on the factors of k; pairs(k)
    %   counts the within-group pairs, that is the pairs that agree on AT
    %   LEAST the factors of k (they may agree on others too). Grouping by
    %   subsets counts all pairs in O(2^f * n) storage/time apart from
    %   grouping sorts. No scan-by-scan distance matrix is built.
    [n,f] = size(id);
    masks = (0:2^f-1)';
    same = false(numel(masks),f);
    for j = 1:f, same(:,j) = bitget(masks,j)>0; end
    groups = cell(numel(masks),1);
    sizes = cell(numel(masks),1);
    pairs = zeros(numel(masks),1);
    for k = 1:numel(masks)
        if n==0, continue; end
        [~,~,g] = unique([level,id(:,same(k,:))],'rows');
        counts = accumarray(g,1);
        pairs(k) = sum(counts.*(counts-1)/2);
        groups{k} = g;
        sizes{k} = counts;
    end
    % Subset (Moebius) inversion turns "agree on at least the factors of
    % k" into "agree on exactly the factors of k": for each factor j, the
    % rows of masks without j subtract the rows of the same masks with j,
    % so exact(S) = sum over T containing S of (-1)^|T\S| * pairs(T).
    % It is linear, so the same matrix turns the summed squared
    % differences of fitVariances into exact-pattern sums.
    inversion = eye(numel(masks));
    for j = 1:f
        rows = find(~same(:,j));
        inversion(rows,:) = inversion(rows,:)-inversion(rows+2^(j-1),:);
    end
    exact = inversion*pairs;
    used = exact>0;
    % Row of A for a pattern: the expected half squared difference of its
    % pairs, 1*s2_scan + 1*s2_f for every factor f NOT shared.
    A = [ones(nnz(used),1),double(~same(used,:))];
    % Weighting by sqrt(pairs) makes the least squares count each pair.
    weight = sqrt(exact(used));
    design = struct('A',A,'WeightedA',A.*weight,'Groups',{groups}, ...
        'Sizes',{sizes},'Transform',inversion(used,:)./(2*weight));
end

function v = fitVariances(design,y)
    %fitVariances - Pair-weighted nonnegative least squares of the moment equations
    %   For one grouping, sum_g n_g * SS_g, with SS_g the sum of squares
    %   about the group mean, equals the sum over within-group pairs of
    %   (y_i - y_j)^2; distance(k) is that sum for mask k. Transform maps it
    %   to exact patterns and divides by 2*sqrt(pairs), so target is
    %   sqrt(pairs) times the mean half squared difference of each pattern;
    %   WeightedA is A times sqrt(pairs). lsqnonneg therefore minimises
    %   sum over patterns of pairs * (mean half squared difference - A*v)^2
    %   subject to v >= 0.
    p = size(design.A,2);
    if isempty(design.A), v = zeros(p,1); return; end
    distance = zeros(numel(design.Groups),1);
    for k = 1:numel(distance)
        g = design.Groups{k};
        n = design.Sizes{k};
        center = accumarray(g,y)./n;
        distance(k) = sum(n(g).*(y-center(g)).^2);
    end
    target = design.Transform*distance;
    v = lsqnonneg(design.WeightedA,target,optimset('Display','off'));
end
