function plan=design(schema,options)
    %design - Plan experiments (factorial, composite, Box-Behnken, LHS, mixture, D-optimal)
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
    %                       CenterPoints for a quadratic model), and, with the
    %                       Statistics toolbox: "d-optimal" (needs NumRuns)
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
    %       ConstraintFcn - @(runs) logical column; keeps feasible candidates
    %       Model         - "linear" (default), "interactions" or "quadratic":
    %                       the model used for D-optimal selection and the
    %                       diagnostics
    %       Terms         - explicit exponent matrix over the basis (see
    %                       modelMatrix) instead of Model
    %       Candidates    - table of physical candidate runs for "d-optimal"
    %                       (default: 3 levels per continuous factor crossed
    %                       with category levels and mixture lattices)
    %       AvoidDuplicates - D-optimal: do not pick settings already in the
    %                       forced or center runs (default true)
    %       NumStarts     - D-optimal exchange restarts (default 10)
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
    %       Provenance    - family, engine, seed, rejected candidate count, ...;
    %                       for a fractional factorial also Confounding
    %                       (table: alias chain of every main effect and
    %                       two-factor interaction), DefiningRelation and
    %                       Resolution
    %
    %   Notes:
    %       ConstraintFcn can remove factorial corners and destroy balance;
    %       check Provenance.RejectedCandidateCount and Diagnostics. D-optimal
    %       selection is an exchange search, not a certified optimum. Blocks
    %       are not fitted as model effects.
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
    %         (D-optimal exchange).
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
            "box-behnken","latin-hypercube","d-optimal","mixture"])} = "full-factorial"
        options.NumRuns = []
        options.Replicates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
        options.CenterPoints (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = 0
        options.ForcedRuns {mustBeA(options.ForcedRuns,'table')} = table()
        options.Candidates {mustBeA(options.Candidates,'table')} = table()
        options.ConstraintFcn = []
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
    budget=options.NumRuns;
    if ~isempty(budget) && (~isnumeric(budget) || ~isreal(budget) || ...
            ~isscalar(budget) || ~isfinite(budget) || budget<1 || budget~=fix(budget))
        error('patworks:doe:RunBudget','NumRuns must be a positive integer total budget.');
    end
    if ~isempty(options.ConstraintFcn) && ~isa(options.ConstraintFcn,'function_handle')
        error('patworks:doe:Constraint','ConstraintFcn must be a function handle or empty.');
    end
    if family~="d-optimal" && ~isempty(options.Candidates)
        error('patworks:doe:Candidates','Candidates is supported only for d-optimal designs.');
    end
    stream=RandStream('mt19937ar','Seed',double(options.Seed));
    forced=physicalRuns(schema,options.ForcedRuns);
    center=centerRuns(schema,double(options.CenterPoints));
    checkFixed(options.ConstraintFcn,[forced;center]);
    replicates=double(options.Replicates);
    details=struct();                    % provenance only this family has
    if family=="d-optimal"
        if isempty(budget)
            error('patworks:doe:RunBudget','D-optimal planning requires a total NumRuns.');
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
        fixed=[forced;center];
        [candidateMatrix,modelInfo]=patworks.doe.modelMatrix(schema,candidates, ...
            Model=options.Model,Terms=options.Terms);
        fixedMatrix=patworks.doe.modelMatrix(schema,fixed, ...
            Model=options.Model,Terms=modelInfo.Terms);
        q=size(candidateMatrix,2);
        if patworks.doe.internal.modelRank([candidateMatrix;fixedMatrix],schema)<q
            error('patworks:doe:RankDeficient','Feasible candidates cannot identify the stated model terms.');
        end
        if double(budget)<q
            error('patworks:doe:RunBudget','Total runs cannot be fewer than model terms.');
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
        candidateIndices=[];
        if additional==0
            base=emptyRuns(schema);
            engine="native:fixed-runs";
        else
            requireEngine('candexch');
            settings=statset('Streams',stream,'UseParallel',false);
            selected=candexch(candidateMatrix,additional, ...
                'FixedRows',fixedMatrix/sqrt(replicates),'NumTries',double(options.NumStarts), ...
                'AvoidDuplicates',options.AvoidDuplicates,'Display','off','Options',settings);
            base=candidates(selected,:); candidateIndices=original(selected);
            engine="Statistics:candexch";
        end
    else
        engine="native"; candidateIndices=[];
        switch family
            case "full-factorial"
                if any(schema.Types=="mixture")
                    error('patworks:doe:UnsupportedFamily','Use mixture or d-optimal for compositional factors.');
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
    hard=string(options.HardToChange);
    if any(ismissing(hard)) || ~all(ismember(hard,schema.Names)) || numel(unique(hard))~=numel(hard)
        error('patworks:doe:HardToChange','Declare unique known hard-to-change factor names.');
    end
    order=(1:n).';
    if options.Randomize
        order=randomizedOrder(codes,blocks,hard,stream);
    end
    [~,modelInfo]=patworks.doe.modelMatrix(schema,physical, ...
        Model=options.Model,Terms=options.Terms);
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
        'Terms',modelInfo.Terms,'ModelInfo',modelInfo,'Provenance',provenance);
    plan.Diagnostics=patworks.doe.diagnostics(plan);
    if family=="d-optimal" && ~plan.Diagnostics.IsFullRank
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
    p=numel(schema.Names); units={}; columns={};
    handled=false(1,p);
    for k=1:p
        if handled(k), continue; end
        if schema.Types(k)=="mixture"
            mask=schema.MixtureGroups==schema.MixtureGroups(k);
            members=find(mask); handled(mask)=true;
            expected=exp(gammaln(degree+numel(members))-gammaln(degree+1)-gammaln(numel(members)));
            if expected>limit+1e-6
                error('patworks:doe:CandidateBudget','Mixture lattice exceeds MaxCandidates.');
            end
            lattice=compositions(degree,numel(members))/degree;
            keep=all(lattice>=schema.Bounds(members,1).'-1e-12 & ...
                lattice<=schema.Bounds(members,2).'+1e-12,2);
            units{end+1}=lattice(keep,:); columns{end+1}=members; %#ok<AGROW>
        else
            handled(k)=true; columns{end+1}=k; %#ok<AGROW>
            if schema.Types(k)=="categorical"
                values=(1:numel(schema.Levels{k})).';
            else
                physical=schema.Levels{k};
                if isempty(physical)
                    count=2+double(threeLevels);
                    physical=linspace(schema.Bounds(k,1),schema.Bounds(k,2),count);
                end
                values=2*(physical(:)-schema.Bounds(k,1))/diff(schema.Bounds(k,:))-1;
            end
            units{end+1}=values; %#ok<AGROW>
        end
    end
    count=prod(cellfun(@(x)size(x,1),units));
    if count<1
        error('patworks:doe:NoFeasibleRuns','The selected mixture lattice has no feasible settings.');
    elseif count>limit
        error('patworks:doe:CandidateBudget','Cartesian candidate grid exceeds MaxCandidates.');
    end
    coded=zeros(1,p);
    for unit=1:numel(units)
        values=units{unit}; previous=size(coded,1);
        coded=repmat(coded,size(values,1),1);
        coded(:,columns{unit})=repelem(values,previous,1);
    end
    runs=schema.decode(array2table(coded,VariableNames=cellstr(schema.Names)));
end

function values=compositions(total,parts)
    if parts==1, values=total; return; end
    blocks=cell(total+1,1);
    for first=0:total
        rest=compositions(total-first,parts-1);
        blocks{first+1}=[repmat(first,size(rest,1),1),rest];
    end
    values=vertcat(blocks{:});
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

function continuousOnly(schema)
    if any(schema.Types~="continuous")
        error('patworks:doe:UnsupportedFamily','This family supports continuous process factors only.');
    end
end

function requireEngine(name)
    if isempty(which(name)) || ~license('test','Statistics_Toolbox')
        error('patworks:doe:MissingStatisticsToolbox', ...
            'This design family requires %s and a licensed Statistics and Machine Learning Toolbox.',name);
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
