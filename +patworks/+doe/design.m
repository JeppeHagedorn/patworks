function plan=design(schema,options)
    %design - Plan experiments (factorial, composite, Box-Behnken, LHS, mixture, D/I-optimal)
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
    %       Family        - "full-factorial" (default; numeric Levels or the
    %                       two bounds, crossed with all category labels),
    %                       "latin-hypercube" (continuous factors, needs
    %                       NumRuns), "mixture" (simplex lattice per mixture
    %                       group), "fractional-factorial" (two levels,
    %                       needs Generators), "central-composite" (inside
    %                       the bounds, see CompositeType; 2 or more
    %                       factors), "box-behnken" (3 or more factors; add
    %                       CenterPoints for a quadratic model), "d-optimal"
    %                       (the runs that estimate the model terms best) or
    %                       "i-optimal" (the runs with the lowest prediction
    %                       variance, averaged over the feasible region); both
    %                       optimal families need NumRuns
    %       NumRuns       - total number of runs, including ForcedRuns,
    %                       replicates and CenterPoints (default [] = the size
    %                       the family gives; a fixed-size family must match)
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
    %       Model         - "linear" (default), "interactions" or "quadratic":
    %                       the model used for the optimal families and the
    %                       diagnostics
    %       Terms         - explicit exponent matrix over the basis (see
    %                       modelMatrix) instead of Model
    %       Candidates    - table of physical candidate runs for the optimal
    %                       families (default: 3 levels per continuous factor
    %                       crossed with category levels and mixture lattices)
    %       AvoidDuplicates - optimal families: pick each setting at most once,
    %                       and none that is already in the forced or center
    %                       runs (default true)
    %       NumStarts     - optimal families: random starts of the search
    %                       (default 10); more starts can find a better plan
    %       MixtureDegree - simplex-lattice resolution (default 3)
    %       Generators    - fractional-factorial generators, one word per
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
    %                       Resolution; for an optimal plan also Search (see
    %                       Notes)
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
    %       Scheffe, H. (1958). Experiments with mixtures. J. R. Stat. Soc. B
    %         20, 344-360 (simplex lattice).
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
    %   See also FactorSchema, planRunSheet, diagnostics, fitResponseSurface, patworks.plot.designSpace
    arguments
        schema (1,1) patworks.doe.FactorSchema
        options.Family {mustBeTextScalar,mustBeMember(options.Family, ...
            ["full-factorial","fractional-factorial","central-composite", ...
            "box-behnken","latin-hypercube","d-optimal","i-optimal","mixture"])} = "full-factorial"
        options.NumRuns = []
        options.Replicates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
        options.CenterPoints (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = 0
        options.ForcedRuns {mustBeA(options.ForcedRuns,'table')} = table()
        options.Candidates {mustBeA(options.Candidates,'table')} = table()
        options.ConstraintFcn = []
        options.PredictionRuns {mustBeA(options.PredictionRuns,'table')} = table()
        options.Model {mustBeTextScalar,mustBeMember(options.Model,["linear","interactions","quadratic"])} = "linear"
        options.Terms = []
        options.Generators {mustBeTextScalar} = ""
        options.CompositeType {mustBeTextScalar,mustBeMember(options.CompositeType,["faced","inscribed"])} = "faced"
        options.MixtureDegree (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 3
        options.NumStarts (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 10
        options.AvoidDuplicates (1,1) {mustBeA(options.AvoidDuplicates,'logical')} = true
        options.MaxCandidates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 50000
        options.Randomize (1,1) {mustBeA(options.Randomize,'logical')} = true
        options.Blocks = []
        options.HardToChange = strings(1,0)
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
    end
    family=string(options.Family); p=numel(schema.Names);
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
    stream=RandStream('mt19937ar','Seed',double(options.Seed));
    forced=physicalRuns(schema,options.ForcedRuns);
    center=centerRuns(schema,double(options.CenterPoints));
    checkFixed(options.ConstraintFcn,[forced;center]);
    predictionRuns=physicalRuns(schema,options.PredictionRuns);
    checkPrediction(options.ConstraintFcn,predictionRuns,double(options.MaxCandidates));
    % What defines the prediction region: name-value arguments of
    % predictionRegion, stored in the plan so that diagnostics repeats them.
    definition=struct('ConstraintFcn',{options.ConstraintFcn}, ...
        'PredictionRuns',predictionRuns,'MixtureDegree',double(options.MixtureDegree), ...
        'FallbackRuns',emptyRuns(schema));
    replicates=double(options.Replicates);
    details=struct();                    % provenance only this family has
    if optimal
        if isempty(budget)
            error('patworks:doe:RunBudget','Optimal designs require a total NumRuns.');
        end
        additional=(double(budget)-height(forced)-height(center))/replicates;
        if additional<0 || additional~=fix(additional)
            error('patworks:doe:RunBudget','Budget cannot accommodate forced, replicated and center runs.');
        end
        candidates=options.Candidates;
        if isempty(candidates)
            candidates=gridRuns(schema,double(options.MixtureDegree),true,double(options.MaxCandidates));
        else
            candidates=physicalRuns(schema,candidates);
            if height(candidates)>options.MaxCandidates
                error('patworks:doe:CandidateBudget','Explicit candidate count exceeds MaxCandidates.');
            end
        end
        original=(1:height(candidates)).';
        mask=feasible(options.ConstraintFcn,candidates);
        removed=sum(~mask); candidates=candidates(mask,:); original=original(mask);
        if isempty(candidates) && additional>0
            error('patworks:doe:NoFeasibleRuns','No feasible candidate settings remain.');
        end
        coded=schema.encode(candidates);
        [~,uniqueRows]=unique(coded{:,:},'rows','stable');
        candidates=candidates(uniqueRows,:); original=original(uniqueRows);
        feasibleCandidates=candidates;
        fixed=[forced;center];
        [candidateMatrix,modelInfo]=patworks.doe.modelMatrix(schema,candidates, ...
            Model=options.Model,Terms=options.Terms);
        fixedMatrix=patworks.doe.modelMatrix(schema,fixed, ...
            Model=options.Model,Terms=modelInfo.Terms);
        q=size(candidateMatrix,2);
        [termRank,tolerance]=patworks.doe.internal.modelRank([candidateMatrix;fixedMatrix],schema);
        if termRank<q
            error('patworks:doe:RankDeficient','Feasible candidates cannot identify the stated model terms.');
        end
        if double(budget)<q
            error('patworks:doe:RunBudget','Total runs cannot be fewer than model terms.');
        end
        if additional>0 && additional+patworks.doe.internal.modelRank(fixedMatrix,schema)<q
            error('patworks:doe:RankDeficient', ...
                ['%d distinct design settings and %d fixed runs cannot estimate %d model terms; ' ...
                'lower Replicates or raise NumRuns.'],additional,height(fixed),q);
        end
        if options.AvoidDuplicates && ~isempty(fixed)
            candidateCodes=schema.encode(candidates); fixedCodes=schema.encode(fixed);
            keep=~ismember(candidateCodes{:,:},fixedCodes{:,:},'rows');
            candidates=candidates(keep,:); candidateMatrix=candidateMatrix(keep,:);
            original=original(keep);
        end
        candidateCount=height(candidates);
        if options.AvoidDuplicates && additional>candidateCount
            error('patworks:doe:RunBudget','Not enough unique feasible candidates for the requested runs.');
        end
        [region,definition]=describeRegion(schema,modelInfo,definition,feasibleCandidates);
        candidateIndices=[];
        if additional==0
            base=emptyRuns(schema);
            engine="native:fixed-runs";
        else
            criterion=extractBefore(family,2);      % "d" or "i"
            [selected,info]=patworks.doe.internal.exchangeDesign(candidateMatrix,additional, ...
                FixedRows=fixedMatrix/sqrt(replicates),Criterion=criterion, ...
                RegionRows=region.Rows,Moments=region.Moments, ...
                AvoidDuplicates=options.AvoidDuplicates,NumStarts=double(options.NumStarts), ...
                Stream=stream,RankTolerance=tolerance);
            if criterion=="i", checkRegion(region,q); end
            base=candidates(selected,:); candidateIndices=original(selected);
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
                base=gridRuns(schema,double(options.MixtureDegree),false,double(options.MaxCandidates));
            case "mixture"
                if ~any(schema.Types=="mixture")
                    error('patworks:doe:UnsupportedFamily','A mixture design requires mixture factors.');
                end
                base=gridRuns(schema,double(options.MixtureDegree),false,double(options.MaxCandidates));
            case "latin-hypercube"
                continuousOnly(schema);
                if isempty(budget)
                    error('patworks:doe:RunBudget','Latin hypercube planning requires a total NumRuns.');
                end
                count=(double(budget)-height(forced)-height(center))/replicates;
                if count<1 || count~=fix(count)
                    error('patworks:doe:RunBudget','The LHS budget must accommodate the fixed and replicated rows.');
                end
                if count>options.MaxCandidates
                    error('patworks:doe:CandidateBudget','LHS count exceeds MaxCandidates.');
                end
                values=zeros(count,p);
                for k=1:p
                    values(:,k)=2*((randperm(stream,count).'-1+rand(stream,count,1))/count)-1;
                end
                base=schema.decode(array2table(values,VariableNames=cellstr(schema.Names)));
            case "fractional-factorial"
                continuousOnly(schema);
                generators=patworks.doe.internal.parseGenerators(options.Generators);
                checkCount(generators.NumRuns,double(options.MaxCandidates));
                if numel(generators.Signs)~=p
                    error('patworks:doe:Generators', ...
                        'Generators has %d words but the schema has %d factors; give one word per factor.', ...
                        numel(generators.Signs),p);
                end
                values=patworks.doe.internal.fractionalFactorial(generators);
                base=schema.decode(array2table(values,VariableNames=cellstr(schema.Names)));
                engine="native:fractional-factorial";
                details=fractionDetails(generators,schema.Names);
            case "central-composite"
                continuousOnly(schema);
                if p<2
                    error('patworks:doe:UnsupportedFamily', ...
                        'A central composite design needs two or more continuous factors.');
                end
                checkCount(2^p+2*p,double(options.MaxCandidates));
                type=string(options.CompositeType);
                values=patworks.doe.internal.centralComposite(p,type);
                base=schema.decode(array2table(values,VariableNames=cellstr(schema.Names)));
                engine="native:central-composite:"+type;
                placement="face centered";
                if type=="inscribed"
                    placement=sprintf("inscribed (cube at +-%.4g, rotatable)",2^(-p/4));
                end
                details.Construction=sprintf("2^%d factorial and %d axial points, %s",p,2*p,placement);
            case "box-behnken"
                continuousOnly(schema);
                if p<3
                    error('patworks:doe:UnsupportedFamily', ...
                        'A Box-Behnken design needs three or more continuous factors.');
                end
                if p>16      % no table above 16 factors: count the pairs before listing them
                    checkCount(2*p*(p-1),double(options.MaxCandidates));
                end
                [pattern,halfFraction,construction]=patworks.doe.internal.boxBehnkenBlocks(p);
                checkCount(size(pattern,1)*2^(size(pattern,2)-double(halfFraction)), ...
                    double(options.MaxCandidates));
                values=patworks.doe.internal.boxBehnken(p);
                base=schema.decode(array2table(values,VariableNames=cellstr(schema.Names)));
                engine="native:box-behnken";
                details.Construction=construction;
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
        'MixtureDegree',double(options.MixtureDegree),'NumTries',double(options.NumStarts),'NumStarts',double(options.NumStarts), ...
        'AvoidDuplicates',options.AvoidDuplicates,'MaxCandidates',double(options.MaxCandidates));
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

function runs=gridRuns(schema,degree,threeLevels,limit)
    [runs,~,status]=patworks.doe.internal.candidateGrid(schema,degree,threeLevels,limit);
    switch status
        case "empty"
            error('patworks:doe:NoFeasibleRuns','The selected mixture lattice has no feasible settings.');
        case "lattice-too-large"
            error('patworks:doe:CandidateBudget','Mixture lattice exceeds MaxCandidates.');
        case "too-large"
            error('patworks:doe:CandidateBudget','Cartesian candidate grid exceeds MaxCandidates.');
    end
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
