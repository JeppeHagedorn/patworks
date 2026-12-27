function plan=design(schema,options)
    %design - Plan experiments (factorial, screening, response surface, mixture, optimal)
    %   PLAN = patworks.doe.design(SCHEMA, Family=F) generates the runs of a
    %   designed experiment for the factors in the FactorSchema SCHEMA and
    %   returns them with stable run IDs and a randomized execution order. Use
    %   it to plan new experiments; use patworks.modelSelection.selectSamples
    %   to choose rows from samples you already have.
    %
    %   Inputs:
    %       SCHEMA - patworks.doe.FactorSchema
    %
    %   Options:
    %       Family        - how the runs are chosen (default "full-factorial"):
    %                       "full-factorial": numeric Levels or the two bounds,
    %                         crossed with all category labels
    %                       "plackett-burman": two levels in 8, 12, ..., 48
    %                         runs for up to 47 factors; finds main effects
    %                       "definitive-screening": three levels in about twice
    %                         as many runs as factors, 3 to 50 factors; finds
    %                         main effects and curvature
    %                       "fractional-factorial": two levels, needs
    %                         Generators
    %                       "central-composite": inside the bounds, see
    %                         CompositeType; 2 or more factors
    %                       "box-behnken": 3 or more factors; add CenterPoints
    %                         for a quadratic model
    %                       "mixture": the settings of each mixture group, see
    %                         MixturePoints, crossed with the other factors
    %                       "latin-hypercube": spreads NumRuns runs over the
    %                         ranges of continuous factors
    %                       "d-optimal": the NumRuns runs that estimate the
    %                         model terms best
    %                       "i-optimal": the NumRuns runs with the lowest
    %                         prediction variance, averaged over the feasible
    %                         region
    %       NumRuns       - total number of runs, including ForcedRuns,
    %                       replicates and CenterPoints (default [] = the size
    %                       the family gives; a fixed-size family must match).
    %                       "plackett-burman" takes the size that is left
    %       Replicates    - repeat the generated runs K times (default 1);
    %                       forced and center runs are not repeated
    %       CenterPoints  - number of center runs added (default 0)
    %       ForcedRuns    - table of physical runs that must be included
    %       Randomize     - randomize the execution order (default true)
    %       Seed          - seed of the local random stream (default 2300);
    %                       the global RNG is not touched
    %       Blocks        - one block label per run in standard order (default
    %                       one block); randomization stays inside each block
    %       HardToChange  - factor names kept contiguous (whole plots) within
    %                       each block
    %       ConstraintFcn - @(runs) logical column; keeps feasible candidates.
    %                       Also called on tables of sampled settings, see
    %                       Notes
    %       PredictionRuns - table of physical settings at which the plan should
    %                       predict well (default: the whole feasible region).
    %                       "i-optimal" averages the prediction variance over
    %                       them, and Diagnostics reports it there for every
    %                       family. A repeated row counts as often as it is
    %                       listed; at most MaxCandidates rows
    %       Model         - "linear" (default), "interactions", "quadratic" or
    %                       "purequadratic" (linear terms and squares): the
    %                       model used for the optimal families and the
    %                       diagnostics
    %       Terms         - explicit exponent matrix over the basis (see
    %                       modelMatrix) instead of Model
    %       Candidates    - table of physical candidate runs for the optimal
    %                       families (default: 3 levels per continuous factor
    %                       crossed with category levels and the settings of
    %                       MixturePoints)
    %       AvoidDuplicates - optimal families: pick each setting at most once,
    %                       and none that is already in the forced or center
    %                       runs (default true)
    %       NumStarts     - optimal families and maximin hypercubes: random
    %                       starts of the search (default 10); more starts can
    %                       find a better plan
    %       MixturePoints - settings of each mixture group for "mixture" and
    %                       the optimal families. "lattice": fractions that are
    %                       multiples of 1/MixtureDegree, inside the bounds.
    %                       "vertices": the corners of the bounded region, the
    %                       centroids of its edges and two-dimensional faces,
    %                       and the overall centroid (at most 14 parts).
    %                       "simplex-centroid": all equal blends of one, two,
    %                       ... parts, when no upper bound cuts the simplex.
    %                       "auto" (default): the lattice for "mixture"; for
    %                       the optimal families the vertices of groups with
    %                       bounds, and the lattice for free parts or when
    %                       MixtureDegree is given
    %       MixtureDegree - resolution of the simplex lattice (default [] = 3)
    %       FakeFactors   - "definitive-screening": columns left free in the
    %                       construction (default [] = 2). They give degrees of
    %                       freedom for the error next to linear terms and
    %                       squares; 0 gives the smallest plan
    %       FoldOver      - "plackett-burman": also run every setting with all
    %                       factors reversed (default false). It doubles the
    %                       runs and clears main effects of two-factor
    %                       interactions
    %       HypercubeCriterion - "latin-hypercube": "random" (default) or
    %                       "maximin", which spreads the runs so that the
    %                       closest two are far apart (up to 300 runs)
    %       Generators    - "fractional-factorial": generators, one word per
    %                       factor, e.g. "a b ab": letters name the base
    %                       factors (a-z, then A-Z), a word is the product of
    %                       its letters, a leading "-" changes its sign
    %       CompositeType - "faced" (default; axial points on the faces of the
    %                       cube) or "inscribed" (axial points on the bounds,
    %                       cube shrunk by 2^(p/4) for p factors; rotatable).
    %                       With 2 or 4 factors "inscribed" needs at least one
    %                       center point (CenterPoints) for a quadratic model
    %       MaxCandidates - cap on generated or supplied candidates
    %                       (default 50000)
    %
    %   Result (struct):
    %       PhysicalRuns, CodedRuns - one row per run, in standard order
    %       RunIDs        - "RUN-000001", ... identifying each row
    %       RunOrder      - execution order (permutation of the rows)
    %       Blocks, RunTypes ("forced", "design", "center"),
    %       ReplicateGroup, ReplicateIndex
    %       Model, Terms, ModelInfo - the stated model (see modelMatrix)
    %       Diagnostics   - patworks.doe.diagnostics of the plan
    %       Region        - what defines the region the plan should predict
    %                       well in: ConstraintFcn, PredictionRuns,
    %                       MixtureDegree and FallbackRuns (candidates, stored
    %                       only when the region cannot be described otherwise)
    %       Provenance    - family, engine, seed, rejected candidate count, ...;
    %                       for a fractional factorial also Confounding
    %                       (table: alias chain of every main effect and
    %                       two-factor interaction), DefiningRelation and
    %                       Resolution; for an optimal plan Search, for
    %                       "plackett-burman" and "definitive-screening"
    %                       Screening, for mixtures MixturePoints and for a
    %                       maximin hypercube MinDistance (see Notes)
    %
    %   Notes:
    %       ConstraintFcn can remove factorial corners and destroy balance;
    %       check Provenance.RejectedCandidateCount and Diagnostics. Blocks are
    %       not fitted as model effects.
    %
    %       The optimal families use a modified Fedorov exchange: from NumStarts
    %       random starts it swaps runs for better candidates until no swap
    %       helps. "d-optimal" makes det(X'*X) large; "i-optimal" continues
    %       from that plan and lowers Diagnostics.AveragePredictionVariance.
    %       Neither result is a certified optimum. Provenance.Search holds the
    %       criterion and its value for the selected runs (before Replicates),
    %       what each start reached relative to the best (StartEfficiency; if
    %       few are near 1, raise NumStarts), Passes, Exchanges, Converged,
    %       RidgeStarts, FailedStarts and CandidateCondition. It is absent when
    %       forced and center runs fill the budget. The same Seed gives the
    %       same plan within one version of PATworks.
    %
    %       With a ConstraintFcn or bounded mixture parts the feasible region is
    %       described by a sample (see diagnostics): ConstraintFcn is then
    %       called on tables of at most 20000 rows, fewer than 240000 rows in
    %       all. PredictionRuns avoids those calls. For "i-optimal" the warning
    %       patworks:doe:PredictionRegion says when the region could only be
    %       described by discrete settings, or spans fewer terms than the model.
    %
    %       Screening families, fractional factorials included, take continuous
    %       factors and categorical factors with two labels. A
    %       definitive-screening plan keeps main effects clear of all squares
    %       and two-factor interactions. Fit it with Model="purequadratic";
    %       "quadratic" can be fitted for few factors only. Its
    %       Provenance.Screening holds the Order of the construction, the
    %       SpareColumns and the largest correlations between factors and
    %       between squares, over all runs of the plan. For "plackett-burman"
    %       it holds BaseRuns, FoldOver, SpareColumns, MaxAliasCoefficient (the
    %       largest share of a two-factor interaction in a main effect) and
    %       AliasStatement, the same in words. Both describe the generated runs,
    %       before ConstraintFcn removes any and before forced and center runs
    %       are added. aliasMatrix gives the full table for the final plan and
    %       designPower the effects a plan can detect.
    %
    %       The "auto" vertices leave out face centroids, then edge centroids,
    %       when the candidates would exceed MaxCandidates. When a ConstraintFcn
    %       or the model rules them out, the lattice is used.
    %       Provenance.MixturePoints says what each mixture group got:
    %       "lattice", "simplex-centroid", "vertices", "vertices+edges" or
    %       "vertices+edges+faces". ConstraintFcn removes settings; it adds none
    %       on its own boundary.
    %
    %       MinDistance is the smallest distance between two generated runs on
    %       the coded scale. A maximin hypercube of more than 100 runs can take
    %       a minute.
    %
    %       FoldOver, FakeFactors, HypercubeCriterion="maximin" and
    %       MixturePoints raise patworks:doe:FamilyOption with a family that
    %       does not use them.
    %
    %       Fractional-factorial, central-composite and Box-Behnken rows are in
    %       standard order with the first factor changing slowest. A
    %       Box-Behnken plan, and an inscribed composite with 2 or 4 factors,
    %       need at least one center point to fit a quadratic model: all their
    %       other runs lie at one distance from the center. Confounding,
    %       DefiningRelation and Resolution describe the generated fraction,
    %       before constraints and forced runs (see RejectedCandidateCount and
    %       ForcedRunCount).
    %
    %   References:
    %       McKay, M.D., Beckman, R.J. and Conover, W.J. (1979). A comparison of
    %         three methods for selecting values of input variables in the
    %         analysis of output from a computer code. Technometrics 21, 239-245
    %         (Latin hypercube).
    %       Johnson, M.E., Moore, L.M. and Ylvisaker, D. (1990). Minimax and
    %         maximin distance designs. J. Stat. Planning and Inference 26,
    %         131-148.
    %       Morris, M.D. and Mitchell, T.J. (1995). Exploratory designs for
    %         computational experiments. J. Stat. Planning and Inference 43,
    %         381-402 (maximin search).
    %       Scheffe, H. (1958). Experiments with mixtures. J. R. Stat. Soc. B
    %         20, 344-360 (simplex lattice).
    %       Scheffe, H. (1963). The simplex-centroid design for experiments with
    %         mixtures. J. R. Stat. Soc. B 25, 235-263.
    %       McLean, R.A. and Anderson, V.L. (1966). Extreme vertices design of
    %         mixture experiments. Technometrics 8, 447-454.
    %       Plackett, R.L. and Burman, J.P. (1946). The design of optimum
    %         multifactorial experiments. Biometrika 33, 305-325.
    %       Jones, B. and Nachtsheim, C.J. (2011). A class of three-level
    %         designs for definitive screening in the presence of second-order
    %         effects. J. Quality Technology 43, 1-15.
    %       Jones, B. and Nachtsheim, C.J. (2013). Definitive screening designs
    %         with added two-level categorical factors. J. Quality Technology
    %         45, 121-129.
    %       Finney, D.J. (1945). The fractional replication of factorial
    %         arrangements. Annals of Eugenics 12, 291-301.
    %       Box, G.E.P. and Hunter, J.S. (1961). The 2^(k-p) fractional
    %         factorial designs. Technometrics 3, 311-351 and 449-458.
    %       Box, G.E.P. and Wilson, K.B. (1951). On the experimental attainment
    %         of optimum conditions. J. R. Stat. Soc. B 13, 1-45 (central
    %         composite).
    %       Box, G.E.P. and Hunter, J.S. (1957). Multi-factor experimental
    %         designs for exploring response surfaces. Ann. Math. Statist. 28,
    %         195-241 (rotatable, inscribed composite).
    %       Box, G.E.P. and Behnken, D.W. (1960). Some new three level designs
    %         for the study of quantitative variables. Technometrics 2, 455-475.
    %       Fedorov, V.V. (1972). Theory of Optimal Experiments. Academic Press
    %         (exchange of runs).
    %       Cook, R.D. and Nachtsheim, C.J. (1980). A comparison of algorithms
    %         for constructing exact D-optimal designs. Technometrics 22,
    %         315-324 (modified Fedorov exchange).
    %       Hardin, R.H. and Sloane, N.J.A. (1993). A new approach to the
    %         construction of optimal designs. J. Stat. Planning and Inference
    %         37, 339-369 (I-optimal designs).
    %       Goos, P. and Jones, B. (2011). Optimal Design of Experiments. Wiley
    %         (when to choose D- or I-optimal).
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8], Units=["degC",""]);
    %       plan = patworks.doe.design(factors, Family="full-factorial", Replicates=2, Seed=42);
    %       sheet = patworks.doe.planRunSheet(plan)
    %       patworks.plot.designSpace(plan);
    %
    %       % Six factors in 17 runs, main effects and curvature
    %       factors = patworks.doe.FactorSchema("X" + (1:6));
    %       plan = patworks.doe.design(factors, Family="definitive-screening", Model="purequadratic");
    %       plan.Diagnostics.ResidualDegreesOfFreedom
    %
    %   See also FactorSchema, planRunSheet, diagnostics, aliasMatrix, designPower, fitResponseSurface, patworks.plot.designSpace
    arguments
        schema (1,1) patworks.doe.FactorSchema
        options.Family {mustBeTextScalar,mustBeMember(options.Family, ...
            ["full-factorial","fractional-factorial","plackett-burman", ...
            "definitive-screening","central-composite","box-behnken", ...
            "latin-hypercube","d-optimal","i-optimal","mixture"])} = "full-factorial"
        options.NumRuns = []
        options.Replicates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
        options.CenterPoints (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = 0
        options.ForcedRuns {mustBeA(options.ForcedRuns,'table')} = table()
        options.Candidates {mustBeA(options.Candidates,'table')} = table()
        options.ConstraintFcn = []
        options.PredictionRuns {mustBeA(options.PredictionRuns,'table')} = table()
        options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
            ["linear","interactions","quadratic","purequadratic"])} = "linear"
        options.Terms = []
        options.Generators {mustBeTextScalar} = ""
        options.CompositeType {mustBeTextScalar,mustBeMember(options.CompositeType,["faced","inscribed"])} = "faced"
        options.MixturePoints {mustBeTextScalar,mustBeMember(options.MixturePoints, ...
            ["auto","lattice","simplex-centroid","vertices"])} = "auto"
        options.MixtureDegree {mustBeWholeOrEmpty(options.MixtureDegree,1)} = []
        options.FakeFactors {mustBeWholeOrEmpty(options.FakeFactors,0)} = []
        options.FoldOver (1,1) {mustBeA(options.FoldOver,'logical')} = false
        options.HypercubeCriterion {mustBeTextScalar,mustBeMember(options.HypercubeCriterion, ...
            ["random","maximin"])} = "random"
        options.NumStarts (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 10
        options.AvoidDuplicates (1,1) {mustBeA(options.AvoidDuplicates,'logical')} = true
        options.MaxCandidates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 50000
        options.Randomize (1,1) {mustBeA(options.Randomize,'logical')} = true
        options.Blocks = []
        options.HardToChange = strings(1,0)
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
    end
    family=string(options.Family);
    optimal=any(family==["d-optimal","i-optimal"]);
    budget=options.NumRuns;
    if ~isempty(budget) && (~isnumeric(budget) || ~isreal(budget) || ...
            ~isscalar(budget) || ~isfinite(budget) || budget<1 || budget~=fix(budget))
        error('patworks:doe:RunBudget','NumRuns must be a positive integer total budget.');
    end
    if ~isempty(options.ConstraintFcn) && ~isa(options.ConstraintFcn,'function_handle')
        error('patworks:doe:Constraint','ConstraintFcn must be a function handle or empty.');
    end
    if ~optimal && ~isempty(options.Candidates)
        error('patworks:doe:Candidates','Candidates is supported only for d-optimal and i-optimal designs.');
    end
    checkFamilyOptions(family,schema,options);
    points=string(options.MixturePoints);
    if points=="auto" && (family=="mixture" || ~isempty(options.MixtureDegree))
        points="lattice";                % an explicit degree asks for the lattice
    end
    degree=valueOr(options.MixtureDegree,3); fake=valueOr(options.FakeFactors,2);
    limit=double(options.MaxCandidates);
    stream=RandStream('mt19937ar','Seed',double(options.Seed));
    forced=physicalRuns(schema,options.ForcedRuns);
    center=centerRuns(schema,double(options.CenterPoints));
    checkFixed(options.ConstraintFcn,[forced;center]);
    predictionRuns=physicalRuns(schema,options.PredictionRuns);
    checkPrediction(options.ConstraintFcn,predictionRuns,limit);
    % What defines the prediction region: name-value arguments of
    % predictionRegion, stored in the plan so that diagnostics repeats them.
    definition=struct('ConstraintFcn',{options.ConstraintFcn}, ...
        'PredictionRuns',predictionRuns,'MixtureDegree',degree, ...
        'FallbackRuns',emptyRuns(schema));
    replicates=double(options.Replicates);
    requested=[];                        % runs the family may give, before replicates
    if ~isempty(budget)
        requested=(double(budget)-height(forced)-height(center))/replicates;
    end
    details=struct();                    % provenance only this family has
    if optimal
        if isempty(budget)
            error('patworks:doe:RunBudget','Optimal designs require a total NumRuns.');
        end
        if requested<0 || requested~=fix(requested)
            error('patworks:doe:RunBudget','Budget cannot accommodate forced, replicated and center runs.');
        end
        fixed=[forced;center];
        candidates=optimalCandidates(schema,options,points,degree,fixed,requested);
        q=size(candidates.Matrix,2);
        if double(budget)<q
            error('patworks:doe:RunBudget','Total runs cannot be fewer than model terms.');
        end
        if requested>0 && requested+patworks.doe.internal.modelRank(candidates.FixedMatrix,schema)<q
            error('patworks:doe:RankDeficient', ...
                ['%d distinct design settings and %d fixed runs cannot estimate %d model terms; ' ...
                'lower Replicates or raise NumRuns.'],requested,height(fixed),q);
        end
        candidateCount=height(candidates.Runs); removed=candidates.RejectedCount;
        if ~isempty(candidates.MixturePoints), details.MixturePoints=candidates.MixturePoints; end
        [region,definition]=describeRegion(schema,candidates.ModelInfo,definition,candidates.Feasible);
        candidateIndices=[];
        if requested==0
            base=emptyRuns(schema);
            engine="native:fixed-runs";
        else
            criterion=extractBefore(family,2);      % "d" or "i"
            [selected,info]=patworks.doe.internal.exchangeDesign(candidates.Matrix,requested, ...
                FixedRows=candidates.FixedMatrix/sqrt(replicates),Criterion=criterion, ...
                RegionRows=region.Rows,Moments=region.Moments, ...
                AvoidDuplicates=options.AvoidDuplicates,NumStarts=double(options.NumStarts), ...
                Stream=stream,RankTolerance=candidates.RankTolerance);
            if criterion=="i", checkRegion(region,q); end
            base=candidates.Runs(selected,:); candidateIndices=candidates.Index(selected);
            engine="native:modified-fedorov";
            details.Search=searchRecord(info);
        end
    else
        engine="native"; candidateIndices=[];
        switch family
            case "full-factorial"
                if any(schema.Types=="mixture")
                    error('patworks:doe:UnsupportedFamily','Use mixture, d-optimal or i-optimal for compositional factors.');
                end
                base=gridRuns(schema,degree,false,limit,"lattice");
            case "mixture"
                if ~any(schema.Types=="mixture")
                    error('patworks:doe:UnsupportedFamily','A mixture design requires mixture factors.');
                end
                [base,details.MixturePoints]=gridRuns(schema,degree,false,limit,points);
            case "latin-hypercube"
                if options.HypercubeCriterion=="maximin", engine="native:maximin-latin-hypercube"; end
                [base,details]=hypercubeRuns(schema,requested,options,stream);
            case "plackett-burman"
                engine="native:plackett-burman";
                [base,details]=plackettBurmanRuns(schema,requested,options.FoldOver,limit);
            case "definitive-screening"
                engine="native:definitive-screening";
                [base,details]=definitiveRuns(schema,fake,limit);
            case "fractional-factorial"
                engine="native:fractional-factorial";
                [base,details]=fractionRuns(schema,options.Generators,limit);
            case "central-composite"
                engine="native:central-composite:"+string(options.CompositeType);
                [base,details]=compositeRuns(schema,string(options.CompositeType),limit);
            case "box-behnken"
                engine="native:box-behnken";
                [base,details]=boxBehnkenRuns(schema,limit);
        end
        candidateCount=height(base); mask=feasible(options.ConstraintFcn,base);
        removed=sum(~mask); base=base(mask,:);
        if isempty(base)
            error('patworks:doe:NoFeasibleRuns','No feasible generated settings remain.');
        end
    end
    physical=[forced;repmat(base,replicates,1);center];
    n=height(physical);
    if ~isempty(budget) && n~=budget
        error('patworks:doe:RunBudget','Feasible design size differs from the explicit total budget.');
    end
    codes=schema.encode(physical);
    if family=="definitive-screening"
        details.Screening=addCorrelations(details.Screening,codes{:,:},schema.Types=="continuous");
    end
    runTypes=[repmat("forced",height(forced),1); ...
        repmat("design",height(base)*replicates,1);repmat("center",height(center),1)];
    [~,~,replicateGroup]=unique(codes{:,:},'rows');
    replicateIndex=zeros(n,1); seen=zeros(max(replicateGroup),1);
    for row=1:n
        group=replicateGroup(row); seen(group)=seen(group)+1;
        replicateIndex(row)=seen(group);
    end
    blocks=options.Blocks;
    if isempty(blocks), blocks=ones(n,1); end
    if ~(isnumeric(blocks) || islogical(blocks) || isstring(blocks) || iscellstr(blocks) || iscategorical(blocks)) || ...
            ~isvector(blocks) || numel(blocks)~=n || any(ismissing(blocks)) || ...
            isnumeric(blocks) && (~isreal(blocks) || any(~isfinite(blocks)))
        error('patworks:doe:Blocks','Blocks requires one finite/nonmissing label per standard-order run.');
    end
    blocks=reshape(blocks,[],1);
    hard=options.HardToChange;
    if ~(isstring(hard) || ischar(hard) || iscellstr(hard) || iscategorical(hard) || ...
            isnumeric(hard) && isempty(hard))
        error('patworks:doe:HardToChange','HardToChange must be a list of factor names.');
    end
    hard=reshape(string(hard),1,[]);
    if any(ismissing(hard)) || ~all(ismember(hard,schema.Names)) || numel(unique(hard))~=numel(hard)
        error('patworks:doe:HardToChange','Declare unique known hard-to-change factor names.');
    end
    order=(1:n).';
    if options.Randomize
        order=randomizedOrder(codes,blocks,hard,stream);
    end
    [~,modelInfo]=patworks.doe.modelMatrix(schema,physical, ...
        Model=options.Model,Terms=options.Terms);
    if ~optimal
        [region,definition]=describeRegion(schema,modelInfo,definition,emptyRuns(schema));
    end
    provenance=struct('Family',family,'Engine',engine,'Seed',double(options.Seed), ...
        'Randomized',options.Randomize,'HardToChange',hard, ...
        'Replicates',replicates,'CenterPoints',double(options.CenterPoints), ...
        'ForcedRunCount',height(forced),'CandidateCount',candidateCount, ...
        'RejectedCandidateCount',removed,'ConstraintApplied',~isempty(options.ConstraintFcn), ...
        'SelectedCandidateIndices',candidateIndices, ...
        'GlobalOptimumCertified',false, ...
        'RandomizationScope',"Within fixed blocks; whole-plot settings contiguous; block effects not automatically fitted");
    provenance.AlgorithmSettings=struct('Generators',string(options.Generators), ...
        'CompositeType',string(options.CompositeType), ...
        'MixturePoints',string(options.MixturePoints),'MixtureDegree',degree, ...
        'FakeFactors',fake,'FoldOver',options.FoldOver, ...
        'HypercubeCriterion',string(options.HypercubeCriterion), ...
        'NumTries',double(options.NumStarts),'NumStarts',double(options.NumStarts), ...
        'AvoidDuplicates',options.AvoidDuplicates,'MaxCandidates',limit);
    provenance.ConstraintFunction="";
    if ~isempty(options.ConstraintFcn)
        provenance.ConstraintFunction=string(func2str(options.ConstraintFcn));
    end
    for name=reshape(string(fieldnames(details)),1,[])
        provenance.(name)=details.(name);
    end
    plan=struct('Schema',schema,'PhysicalRuns',physical,'CodedRuns',codes, ...
        'RunIDs',"RUN-"+compose('%06d',(1:n).'),'RunOrder',order, ...
        'Blocks',{blocks},'RunTypes',runTypes,'ReplicateGroup',replicateGroup, ...
        'ReplicateIndex',replicateIndex,'Model',string(options.Model), ...
        'Terms',modelInfo.Terms,'ModelInfo',modelInfo,'Provenance',provenance, ...
        'Region',definition);
    plan.Diagnostics=patworks.doe.internal.planDiagnostics(plan,region);
    if optimal && ~plan.Diagnostics.IsFullRank
        error('patworks:doe:RankDeficient','The selected design cannot estimate the stated model.');
    end
end

function runs=physicalRuns(schema,runs)
    if isempty(runs), runs=emptyRuns(schema); return; end
    runs=schema.decode(schema.encode(runs));
end

function runs=emptyRuns(schema)
    runs=schema.decode(array2table(zeros(0,numel(schema.Names)), ...
        VariableNames=cellstr(schema.Names)));
end

function runs=centerRuns(schema,count)
    if count==0, runs=emptyRuns(schema); return; end
    if any(schema.Types=="categorical")
        error('patworks:doe:CenterPoints','Categorical factors have no unique center; supply explicit ForcedRuns.');
    end
    values=zeros(1,numel(schema.Names));
    groups=reshape(unique(schema.MixtureGroups(schema.Types=="mixture"),'stable'),1,[]);
    for group=groups
        mask=schema.MixtureGroups==group;
        lower=schema.Bounds(mask,1).'; capacity=diff(schema.Bounds(mask,:),1,2).';
        values(mask)=lower+(1-sum(lower))*capacity/sum(capacity);
    end
    runs=schema.decode(array2table(repmat(values,count,1), ...
        VariableNames=cellstr(schema.Names)));
end

function runs=decodeRuns(schema,values)
    % Physical runs of coded settings; -1 and +1 are the labels of a category.
    category=schema.Types=="categorical";
    values(:,category)=(values(:,category)+3)/2;
    runs=schema.decode(array2table(values,VariableNames=cellstr(schema.Names)));
end

function mustBeWholeOrEmpty(value,lowest)
    %mustBeWholeOrEmpty - [] or one integer of at least LOWEST
    if isempty(value), return; end
    mustBeNumeric(value); mustBeReal(value); mustBeScalarOrEmpty(value);
    mustBeFinite(value); mustBeInteger(value); mustBeGreaterThanOrEqual(value,lowest);
end

function value=valueOr(value,default)
    if isempty(value), value=default; end
    value=double(value);
end

function checkFamilyOptions(family,schema,options)
    % An option that would change nothing is refused, not ignored.
    if options.FoldOver && family~="plackett-burman"
        error('patworks:doe:FamilyOption','FoldOver applies to Family="plackett-burman" only.');
    end
    if ~isempty(options.FakeFactors) && family~="definitive-screening"
        error('patworks:doe:FamilyOption','FakeFactors applies to Family="definitive-screening" only.');
    end
    if options.HypercubeCriterion=="maximin" && family~="latin-hypercube"
        error('patworks:doe:FamilyOption', ...
            'HypercubeCriterion="maximin" applies to Family="latin-hypercube" only.');
    end
    if options.MixturePoints~="auto" && (~any(family==["mixture","d-optimal","i-optimal"]) || ...
            ~any(schema.Types=="mixture") || ~isempty(options.Candidates))
        error('patworks:doe:FamilyOption', ...
            ['MixturePoints applies to "mixture", "d-optimal" and "i-optimal" designs with ' ...
            'mixture factors and without Candidates.']);
    end
end

function candidates=optimalCandidates(schema,options,points,degree,fixed,additional)
    % Candidates of an optimal design. When "auto" chose the vertices of a
    % bounded mixture and they cannot be used, the lattice is tried, so that
    % the vertices never make a call fail.
    mixture=schema.Types=="mixture";
    bounded=any(schema.Bounds(mixture,:)~=[0 1],'all');
    if points~="auto" || ~bounded || ~isempty(options.Candidates)
        candidates=candidateSet(schema,options,points,degree,fixed,additional);
        return
    end
    try
        candidates=candidateSet(schema,options,"auto",degree,fixed,additional);
    catch problem
        try
            candidates=candidateSet(schema,options,"lattice",degree,fixed,additional);
        catch
            rethrow(problem);
        end
    end
end

function candidates=candidateSet(schema,options,points,degree,fixed,additional)
    % The different feasible candidates and what the search needs to know of
    % them. An error says why they cannot be used.
    limit=double(options.MaxCandidates); used=strings(1,0);
    if isempty(options.Candidates)
        [runs,used]=gridRuns(schema,degree,true,limit,points);
    else
        runs=physicalRuns(schema,options.Candidates);
        if height(runs)>limit
            error('patworks:doe:CandidateBudget','Explicit candidate count exceeds MaxCandidates.');
        end
    end
    index=(1:height(runs)).';
    mask=feasible(options.ConstraintFcn,runs);
    runs=runs(mask,:); index=index(mask);
    if isempty(runs) && additional>0
        error('patworks:doe:NoFeasibleRuns','No feasible candidate settings remain.');
    end
    coded=schema.encode(runs);
    [~,uniqueRows]=unique(coded{:,:},'rows','stable');
    runs=runs(uniqueRows,:); index=index(uniqueRows);
    [matrix,modelInfo]=patworks.doe.modelMatrix(schema,runs, ...
        Model=options.Model,Terms=options.Terms);
    fixedMatrix=patworks.doe.modelMatrix(schema,fixed, ...
        Model=options.Model,Terms=modelInfo.Terms);
    [termRank,tolerance]=patworks.doe.internal.modelRank([matrix;fixedMatrix],schema);
    if termRank<size(matrix,2)
        error('patworks:doe:RankDeficient','Feasible candidates cannot identify the stated model terms.');
    end
    keep=true(height(runs),1);
    if options.AvoidDuplicates && ~isempty(fixed)
        candidateCodes=schema.encode(runs); fixedCodes=schema.encode(fixed);
        keep=~ismember(candidateCodes{:,:},fixedCodes{:,:},'rows');
    end
    if options.AvoidDuplicates && additional>nnz(keep)
        error('patworks:doe:RunBudget','Not enough unique feasible candidates for the requested runs.');
    end
    candidates=struct('Runs',runs(keep,:),'Index',index(keep),'Matrix',matrix(keep,:), ...
        'FixedMatrix',fixedMatrix,'ModelInfo',modelInfo,'RankTolerance',tolerance, ...
        'Feasible',runs,'RejectedCount',nnz(~mask),'MixturePoints',used);
end

function [runs,used]=gridRuns(schema,degree,threeLevels,limit,points)
    % USED says which settings every mixture group got (see candidateGrid).
    [runs,count,status,used]=patworks.doe.internal.candidateGrid( ...
        schema,degree,threeLevels,limit,points);
    switch status
        case "empty"
            error('patworks:doe:NoFeasibleRuns', ...
                ['The selected mixture lattice has no feasible settings. ' ...
                'Try MixturePoints="vertices".']);
        case "not-a-simplex"
            error('patworks:doe:MixtureBounds', ...
                'Upper bounds cut this simplex; use MixturePoints="vertices".');
        case "lattice-too-large"
            error('patworks:doe:CandidateBudget','Mixture lattice exceeds MaxCandidates.');
        case "too-large"
            if isnan(count)
                error('patworks:doe:CandidateBudget', ...
                    ['The vertices of a mixture group cannot be listed: it has more than 14 ' ...
                    'parts, or they exceed MaxCandidates.']);
            end
            error('patworks:doe:CandidateBudget','Cartesian candidate grid exceeds MaxCandidates.');
    end
end

function [runs,details]=hypercubeRuns(schema,count,options,stream)
    continuousOnly(schema);
    if isempty(count)
        error('patworks:doe:RunBudget','Latin hypercube planning requires a total NumRuns.');
    end
    if count<1 || count~=fix(count)
        error('patworks:doe:RunBudget','The LHS budget must accommodate the fixed and replicated rows.');
    end
    if count>options.MaxCandidates
        error('patworks:doe:CandidateBudget','LHS count exceeds MaxCandidates.');
    end
    p=numel(schema.Names); details=struct();
    if options.HypercubeCriterion=="maximin"
        [values,found]=patworks.doe.internal.maximinLatinHypercube( ...
            count,p,stream,double(options.NumStarts));
        details.MinDistance=found.MinDistance;
    else
        values=zeros(count,p);
        for k=1:p
            values(:,k)=2*((randperm(stream,count).'-1+rand(stream,count,1))/count)-1;
        end
    end
    runs=decodeRuns(schema,values);
end

function [runs,details]=plackettBurmanRuns(schema,count,foldOver,limit)
    twoLevelFactors(schema);
    p=numel(schema.Names); sizes=8:4:48; copies=1+double(foldOver);
    if p>47
        error('patworks:doe:UnsupportedFamily','A Plackett-Burman design has at most 47 factors.');
    end
    if isempty(count), count=copies*sizes(find(sizes>p,1)); end
    baseRuns=count/copies;
    if ~any(sizes==baseRuns) || baseRuns<=p
        error('patworks:doe:RunBudget', ...
            ['A Plackett-Burman design has 8, 12, ..., 48 runs (twice that with FoldOver) and ' ...
            'at least one more run than factors.']);
    end
    checkCount(count,limit);
    values=patworks.doe.internal.plackettBurman(baseRuns);
    values=values(:,1:p);
    if foldOver, values=[values;-values]; end
    runs=decodeRuns(schema,values);
    largest=largestAlias(values);
    if largest==0
        statement="Main effects are clear of two-factor interactions.";
    elseif largest==1
        statement="At least one main effect is fully aliased with a two-factor interaction.";
    else
        statement=sprintf("Main effects are partly aliased with two-factor interactions; " + ...
            "the largest alias coefficient is %.2f.",largest);
    end
    construction=sprintf("Plackett and Burman (1946), %d runs",baseRuns);
    if foldOver, construction=construction+", folded over"; end
    details=struct('Construction',construction,'Screening',struct('BaseRuns',baseRuns, ...
        'FoldOver',foldOver,'SpareColumns',baseRuns-1-p, ...
        'MaxAliasCoefficient',largest,'AliasStatement',statement));
end

function largest=largestAlias(values)
    % Largest |x_j'*(x_k.*x_l)|/N over the factors j and the pairs k < l. For
    % j = k or j = l it is the sum of a column, which is 0.
    largest=0;
    for k=1:size(values,2)-1
        products=values.'*(values(:,k).*values(:,k+1:end));
        largest=max(largest,max(abs(products),[],'all'));
    end
    largest=largest/size(values,1);
end

function [runs,details]=definitiveRuns(schema,fake,limit)
    twoLevelFactors(schema);
    p=numel(schema.Names); category=schema.Types=="categorical";
    if p<3 || p+fake>50
        error('patworks:doe:UnsupportedFamily', ...
            ['A definitive screening design needs 3 or more factors, at most 50 with the ' ...
            'fake factors.']);
    end
    if all(category)
        error('patworks:doe:UnsupportedFamily', ...
            'All factors have two levels; use plackett-burman or fractional-factorial.');
    end
    [values,order]=patworks.doe.internal.definitiveScreening(p,fake,category);
    checkCount(size(values,1),limit);
    runs=decodeRuns(schema,values);
    ending="one center run";
    if any(category), ending="two center runs with opposite labels"; end
    details=struct('Construction', ...
        sprintf("Conference matrix of order %d, folded over, %s",order,ending), ...
        'Screening',struct('Order',order,'SpareColumns',order-p));
end

function screening=addCorrelations(screening,codes,continuous)
    % Largest correlations between factors and between squares of a plan.
    screening.MaxMainEffectCorrelation=largestCorrelation(codes);
    screening.MaxQuadraticCorrelation=largestCorrelation(codes(:,continuous).^2);
end

function largest=largestCorrelation(columns)
    % NaN with fewer than two columns or runs, or when a column is constant.
    largest=NaN;
    if min(size(columns))<2, return; end
    correlation=corrcoef(columns);
    values=abs(correlation(~eye(size(correlation,1))));
    if any(isnan(values)), return; end
    largest=max(values);
    if largest<1e-12, largest=0; end               % rounding
end

function [runs,details]=fractionRuns(schema,words,limit)
    twoLevelFactors(schema);
    p=numel(schema.Names);
    generators=patworks.doe.internal.parseGenerators(words);
    checkCount(generators.NumRuns,limit);
    if numel(generators.Signs)~=p
        error('patworks:doe:Generators', ...
            'Generators has %d words but the schema has %d factors; give one word per factor.', ...
            numel(generators.Signs),p);
    end
    runs=decodeRuns(schema,patworks.doe.internal.fractionalFactorial(generators));
    details=fractionDetails(generators,schema.Names);
end

function [runs,details]=compositeRuns(schema,type,limit)
    continuousOnly(schema);
    p=numel(schema.Names);
    if p<2
        error('patworks:doe:UnsupportedFamily', ...
            'A central composite design needs two or more continuous factors.');
    end
    checkCount(2^p+2*p,limit);
    runs=decodeRuns(schema,patworks.doe.internal.centralComposite(p,type));
    placement="face centered";
    if type=="inscribed"
        placement=sprintf("inscribed (cube at +-%.4g, rotatable)",2^(-p/4));
    end
    details=struct('Construction', ...
        sprintf("2^%d factorial and %d axial points, %s",p,2*p,placement));
end

function [runs,details]=boxBehnkenRuns(schema,limit)
    continuousOnly(schema);
    p=numel(schema.Names);
    if p<3
        error('patworks:doe:UnsupportedFamily', ...
            'A Box-Behnken design needs three or more continuous factors.');
    end
    if p>16      % no table above 16 factors: count the pairs before listing them
        checkCount(2*p*(p-1),limit);
    end
    [pattern,halfFraction,construction]=patworks.doe.internal.boxBehnkenBlocks(p);
    checkCount(size(pattern,1)*2^(size(pattern,2)-double(halfFraction)),limit);
    runs=decodeRuns(schema,patworks.doe.internal.boxBehnken(p));
    details=struct('Construction',construction);
end

function mask=feasible(callback,runs)
    mask=true(height(runs),1);
    if isempty(callback) || isempty(runs), return; end
    mask=callback(runs);
    if ~islogical(mask) || ~isequal(size(mask),[height(runs),1])
        error('patworks:doe:Constraint','ConstraintFcn must return one logical column per run.');
    end
end

function checkFixed(callback,runs)
    if any(~feasible(callback,runs))
        error('patworks:doe:InfeasibleForcedRun','A forced or center setting violates ConstraintFcn.');
    end
end

function checkPrediction(callback,runs,limit)
    if height(runs)>limit
        error('patworks:doe:PredictionRuns', ...
            'PredictionRuns has %d rows, more than MaxCandidates (%d).',height(runs),limit);
    end
    if any(~feasible(callback,runs))
        error('patworks:doe:PredictionRuns','A prediction run violates ConstraintFcn.');
    end
end

function [region,definition]=describeRegion(schema,modelInfo,definition,fallback)
    % FALLBACK is stored only when the region had to be taken from it.
    trial=definition; trial.FallbackRuns=fallback;
    settings=namedargs2cell(trial);
    region=patworks.doe.internal.predictionRegion(schema,modelInfo,settings{:});
    if region.Source=="candidates", definition=trial; end
end

function checkRegion(region,numTerms)
    % What the user of an I-optimal plan should know about its region.
    if any(region.Source==["candidate-grid","candidates"])
        warning('patworks:doe:PredictionRegion', ...
            ['The feasible region could not be sampled; the plan minimises the ' ...
            'average variance over %d discrete settings.'],region.NumPoints);
    end
    if region.MomentRank<numTerms
        warning('patworks:doe:PredictionRegion', ...
            ['The prediction region spans %d of %d model terms. The I-criterion puts no ' ...
            'weight on the others, so the plan may estimate them poorly; see ' ...
            'Diagnostics.DEfficiency.'],region.MomentRank,numTerms);
    end
end

function record=searchRecord(info)
    % What the exchange search did, for Provenance.
    value=info.LogDet;
    if info.Criterion=="i", value=info.ICriterion; end
    record=struct('Algorithm',info.Algorithm,'Criterion',info.Criterion, ...
        'NumStarts',info.NumStarts,'BestStart',info.BestStart,'CriterionValue',value, ...
        'StartEfficiency',info.StartEfficiency,'Passes',info.Passes, ...
        'Exchanges',info.Exchanges,'Converged',info.Converged, ...
        'RidgeStarts',info.RidgeStarts,'FailedStarts',info.FailedStarts, ...
        'CandidateCondition',info.CandidateCondition);
end

function continuousOnly(schema)
    if any(schema.Types~="continuous")
        error('patworks:doe:UnsupportedFamily','This family supports continuous process factors only.');
    end
end

function twoLevelFactors(schema)
    category=schema.Types=="categorical";
    if any(schema.Types=="mixture") || any(cellfun(@numel,schema.Levels(category))~=2)
        error('patworks:doe:UnsupportedFamily', ...
            'This family supports continuous factors and categorical factors with two labels.');
    end
end

function checkCount(count,limit)
    if count>limit
        error('patworks:doe:CandidateBudget', ...
            'The requested design has %d runs, more than MaxCandidates (%d).',count,limit);
    end
end

function details=fractionDetails(generators,names)
    % Alias structure and construction of a two-level fraction for Provenance.
    aliases=patworks.doe.internal.aliasStructure(generators,names);
    p=numel(names);
    if aliases.Rank==p
        construction=sprintf("2^%d two-level full factorial",p);
    else
        construction=sprintf("2^(%d-%d) two-level fractional factorial",p,p-aliases.Rank);
    end
    details=struct('Construction',construction,'Confounding',aliases.Confounding, ...
        'DefiningRelation',aliases.DefiningRelation,'Resolution',aliases.Resolution);
    details.FractionInfo=struct('NumBaseFactors',generators.NumBaseFactors, ...
        'Rank',aliases.Rank,'Replication',aliases.Replication, ...
        'DefiningRelationComplete',aliases.DefiningRelationComplete, ...
        'ResolutionIsLowerBound',aliases.ResolutionIsLowerBound, ...
        'WordLengthPattern',aliases.WordLengthPattern);
end

function order=randomizedOrder(codes,blocks,hard,stream)
    labels=unique(blocks,'stable'); order=zeros(0,1);
    for block=1:numel(labels)
        rows=find(ismember(blocks,labels(block)));
        if isempty(hard)
            order=[order;rows(randperm(stream,numel(rows)))]; %#ok<AGROW>
        else
            settings=codes{rows,cellstr(hard)};
            [~,~,group]=unique(settings,'rows');
            groups=randperm(stream,max(group));
            for unit=groups
                members=rows(group==unit);
                order=[order;members(randperm(stream,numel(members)))]; %#ok<AGROW>
            end
        end
    end
end
