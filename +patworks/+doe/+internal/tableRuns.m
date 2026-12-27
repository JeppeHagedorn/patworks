function [settings,reason,details,problem]=tableRuns(schema,family,generators,options)
    %tableRuns - Runs of a design family that follow from the factors
    %   SETTINGS = tableRuns(SCHEMA,FAMILY,GENERATORS) returns the physical
    %   settings of a family whose runs are written down, not drawn or searched:
    %   "full-factorial", "mixture", "plackett-burman", "definitive-screening",
    %   "fractional-factorial" (needs GENERATORS), "central-composite" or
    %   "box-behnken". It is a table with one row per run in standard order: one
    %   replicate, before ConstraintFcn, without forced and center runs. Use it
    %   to count the runs of a family, or to test which model they can
    %   estimate, without making a plan.
    %
    %   [SETTINGS,REASON] = tableRuns(...) returns no rows and says why in
    %   REASON when the family cannot take these factors or options. REASON is
    %   "" otherwise. With one output the reason is raised as an error.
    %
    %   [SETTINGS,REASON,DETAILS,PROBLEM] = tableRuns(...) also returns the
    %   fields that patworks.doe.design adds to Provenance for this family, and
    %   the exception behind REASON ([] without one).
    %
    %   Options (defaults as in design):
    %       NumRuns       - "plackett-burman": number of runs (default [] =
    %                       the smallest that fits)
    %       FoldOver      - "plackett-burman" (default false)
    %       FakeFactors   - "definitive-screening" (default 2)
    %       CompositeType - "central-composite" (default "faced")
    %       MixturePoints - "mixture" (default "lattice")
    %       MixtureDegree - "mixture" (default 3)
    %       MaxCandidates - largest number of runs (default 50000)
    %
    %   See also patworks.doe.design, gridRuns
    arguments
        schema (1,1) patworks.doe.FactorSchema
        family (1,1) string
        generators {mustBeTextScalar} = ""
        options.NumRuns = []
        options.FoldOver (1,1) logical = false
        options.FakeFactors (1,1) double = 2
        options.CompositeType (1,1) string = "faced"
        options.MixturePoints (1,1) string = "lattice"
        options.MixtureDegree (1,1) double = 3
        options.MaxCandidates (1,1) double = 50000
    end
    reason=""; problem=[];
    try
        [settings,details]=familyRuns(schema,family,generators,options);
    catch problem
        if nargout<2 || ~startsWith(problem.identifier,'patworks:doe:'), rethrow(problem); end
        reason=string(problem.message); details=struct();
        settings=schema.decode(array2table(zeros(0,numel(schema.Names)), ...
            VariableNames=cellstr(schema.Names)));
    end
end

function [runs,details]=familyRuns(schema,family,generators,options)
    limit=options.MaxCandidates; degree=options.MixtureDegree; details=struct();
    switch family
        case "full-factorial"
            if any(schema.Types=="mixture")
                error('patworks:doe:UnsupportedFamily','Use mixture, d-optimal or i-optimal for compositional factors.');
            end
            runs=patworks.doe.internal.gridRuns(schema,degree,false,limit,"lattice");
        case "mixture"
            if ~any(schema.Types=="mixture")
                error('patworks:doe:UnsupportedFamily','A mixture design requires mixture factors.');
            end
            [runs,details.MixturePoints]=patworks.doe.internal.gridRuns( ...
                schema,degree,false,limit,options.MixturePoints);
        case "plackett-burman"
            [runs,details]=plackettBurmanRuns(schema,options.NumRuns,options.FoldOver,limit);
        case "definitive-screening"
            [runs,details]=definitiveRuns(schema,options.FakeFactors,limit);
        case "fractional-factorial"
            [runs,details]=fractionRuns(schema,generators,limit);
        case "central-composite"
            [runs,details]=compositeRuns(schema,options.CompositeType,limit);
        case "box-behnken"
            [runs,details]=boxBehnkenRuns(schema,limit);
        otherwise
            error('patworks:doe:UnsupportedFamily','The runs of a %s plan do not follow from the factors.',family);
    end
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

function runs=decodeRuns(schema,values)
    % Physical runs of coded settings; -1 and +1 are the labels of a category.
    category=schema.Types=="categorical";
    values(:,category)=(values(:,category)+3)/2;
    runs=schema.decode(array2table(values,VariableNames=cellstr(schema.Names)));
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
