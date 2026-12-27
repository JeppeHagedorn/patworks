function found=optimalRuns(schema,options,request,stream)
    %optimalRuns - Choose the runs of a D-optimal or I-optimal plan
    %   FOUND = optimalRuns(SCHEMA,OPTIONS,REQUEST,STREAM) prepares the
    %   candidates and the prediction region, and searches for the runs that
    %   patworks.doe.design adds to the forced and center runs. OPTIONS are the
    %   options of design, checked and with AvoidDuplicates decided. The search
    %   takes its random starts from STREAM.
    %
    %   REQUEST is a scalar struct with
    %       Family       - "d-optimal" or "i-optimal"
    %       Forced, Center - tables of the runs that are always in the plan
    %       NumSearched  - runs to choose, before replicates; it must come out
    %                      as a whole number, [] without NumRuns
    %       Points, Degree - which mixture settings are candidates
    %       Hard         - names of the hard-to-change factors
    %       Structured   - the plan has whole plots or block effects
    %       Region       - definition of the prediction region: name-value
    %                      arguments of predictionRegion as a struct
    %
    %   FOUND is a scalar struct with
    %       Runs         - table of the chosen runs, one replicate
    %       Engine       - text for Provenance
    %       Details      - fields for Provenance that only this family has
    %       CandidateCount, RejectedCount, CandidateIndices - see design
    %       Region       - output of predictionRegion
    %       RegionDefinition - REQUEST.Region, with the candidates as
    %                      FallbackRuns when the region had to be taken from them
    %       Layout       - output of structuredLayout, [] without structure
    %       Potential    - the potential terms, [] without that option
    %
    %   The steps are in this order: potential terms, budget, blocks and whole
    %   plots, candidates, what the runs can estimate, region, search.
    %
    %   See also exchangeDesign, exchangeStructured, structuredCandidates,
    %   predictionRegion, potentialRows, tableRuns
    potential=[]; effects=[];            % terms that are only possible
    if ~isempty(options.PotentialTerms)
        [~,stated]=patworks.doe.modelMatrix(schema,request.Forced([],:), ...
            Model=options.Model,Terms=options.Terms);
        [potential,effects]=patworks.doe.internal.potentialTerms(schema,stated,options.PotentialTerms);
        potential.PriorSD=double(options.PriorSD);
    end

    forced=request.Forced; center=request.Center; fixed=[forced;center];
    requested=request.NumSearched; hard=request.Hard;
    if isempty(options.NumRuns)
        error('patworks:doe:RunBudget','Optimal designs require a total NumRuns.');
    end
    if requested<0 || requested~=fix(requested)
        error('patworks:doe:RunBudget','Budget cannot accommodate forced, replicated and center runs.');
    end
    n=double(options.NumRuns); layout=[];
    if request.Structured
        % Forced runs lead the standard order and center runs end it.
        rows=[1:height(forced),n-height(center)+1:n].';
        layout=patworks.doe.internal.structuredLayout(schema,fixed,rows,n,hard,options);
    end

    candidates=optimalCandidates(schema,options,request.Points,request.Degree,fixed,requested);
    q=size(candidates.Matrix,2); groups=[];
    if request.Structured
        groups=groupedCandidates(schema,candidates,forced,center,layout,hard,options.ConstraintFcn);
        checkEstimable(n,q,groups.NumHardTerms,layout,options.BlockEffects);
    elseif n<q
        error('patworks:doe:RunBudget','Total runs cannot be fewer than model terms.');
    end
    if requested>0 && requested+patworks.doe.internal.modelRank(candidates.FixedMatrix,schema)<q
        error('patworks:doe:RankDeficient', ...
            ['%d distinct design settings and %d fixed runs cannot estimate %d model terms; ' ...
            'lower Replicates or raise NumRuns.'],requested,height(fixed),q);
    end
    details=struct();
    if ~isempty(candidates.MixturePoints), details.MixturePoints=candidates.MixturePoints; end
    [region,definition]=describeRegion(schema,candidates.ModelInfo,request.Region,candidates.Feasible);

    if requested==0
        base=forced([],:); indices=[];
        engine="native:fixed-runs";
    else
        criterion=extractBefore(request.Family,2);      % "d" or "i"
        if request.Structured
            engine="native:structured-exchange";
            [base,indices,info]=structuredSearch(groups,candidates.FixedMatrix, ...
                layout,region,options,criterion,stream);
        else
            engine="native:modified-fedorov";
            if ~isempty(potential), engine=engine+":bayesian"; end
            [base,indices,info]=plainSearch(schema,candidates,fixed,requested, ...
                region,options,criterion,effects,potential,stream);
        end
        if criterion=="i", checkRegion(region,q); end
        details.Search=searchRecord(info);
    end
    found=struct('Runs',base,'Engine',engine,'Details',details, ...
        'CandidateCount',height(candidates.Runs),'RejectedCount',candidates.RejectedCount, ...
        'CandidateIndices',indices,'Region',region,'RegionDefinition',definition, ...
        'Layout',layout,'Potential',potential);
end

function [base,indices,info]=plainSearch(schema,candidates,fixed,requested, ...
        region,options,criterion,effects,potential,stream)
    % Independent runs: the modified Fedorov exchange. Replicates multiply the
    % information of the chosen runs, so the fixed rows are divided instead.
    matrix=candidates.Matrix; fixedMatrix=candidates.FixedMatrix;
    regionRows=region.Rows; moments=region.Moments;
    if ~isempty(potential)
        % The prior is information that is always there, like a run.
        % The region describes the stated model and is not needed.
        [matrix,fixedMatrix,prior]=patworks.doe.internal.potentialRows(schema, ...
            candidates,fixed,effects,potential.PriorSD);
        fixedMatrix=[fixedMatrix;prior]; regionRows=[]; moments=[];
    end
    [selected,info]=patworks.doe.internal.exchangeDesign(matrix,requested, ...
        FixedRows=fixedMatrix/sqrt(double(options.Replicates)),Criterion=criterion, ...
        RegionRows=regionRows,Moments=moments, ...
        AvoidDuplicates=options.AvoidDuplicates,NumStarts=double(options.NumStarts), ...
        Stream=stream,RankTolerance=candidates.RankTolerance,ProgressFcn=options.ProgressFcn);
    base=candidates.Runs(selected,:); indices=candidates.Index(selected);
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
        [runs,used]=patworks.doe.internal.gridRuns(schema,degree,true,limit,points);
    else
        runs=schema.decode(schema.encode(options.Candidates));
        if height(runs)>limit
            error('patworks:doe:CandidateBudget','Explicit candidate count exceeds MaxCandidates.');
        end
    end
    index=(1:height(runs)).';
    mask=patworks.doe.internal.feasibleRuns(options.ConstraintFcn,runs);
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
        error('patworks:doe:RunBudget', ...
            ['%d runs were asked for, but only %d different settings are left to choose from. ' ...
            'Use AvoidDuplicates=false to repeat settings, or give the factors more Levels.'], ...
            additional,nnz(keep));
    end
    candidates=struct('Runs',runs(keep,:),'Index',index(keep),'Matrix',matrix(keep,:), ...
        'FixedMatrix',fixedMatrix,'ModelInfo',modelInfo,'RankTolerance',tolerance, ...
        'Feasible',runs,'RejectedCount',nnz(~mask),'MixturePoints',used);
end

function groups=groupedCandidates(schema,candidates,forced,center,layout,hard,constraint)
    % Candidates by hard-to-change setting, with the settings of the whole
    % plots that hold forced or center runs.
    n=numel(layout.Blocks); plots=layout.WholePlots;
    if isempty(plots), plots=ones(n,1); end
    open=ones(n,1); open(layout.FixedRows)=0;
    names=[repmat("a forced run",height(forced),1);repmat("a center run",height(center),1)];
    fixed=struct('Runs',{[forced;center]},'WholePlot',plots(layout.FixedRows), ...
        'NumPlots',max(plots),'Open',accumarray(plots,open)>0,'Names',names);
    groups=patworks.doe.internal.structuredCandidates(schema,candidates,fixed,hard, ...
        @(runs) patworks.doe.internal.feasibleRuns(constraint,runs));
end

function checkEstimable(n,numTerms,numHardTerms,layout,blockEffects)
    % Fewer runs or whole plots than these make every plan singular.
    numContrasts=0;
    if blockEffects=="fixed", numContrasts=max(layout.Blocks)-1; end
    if n<numTerms+numContrasts
        if numContrasts==0
            error('patworks:doe:RunBudget','Total runs cannot be fewer than model terms.');
        end
        error('patworks:doe:RunBudget', ...
            '%d runs cannot estimate %d model terms and %d block effects.',n,numTerms,numContrasts);
    end
    numPlots=max(layout.WholePlots);
    if numPlots<numHardTerms+numContrasts
        others="";
        if numContrasts>0, others=sprintf(" and %d block effects",numContrasts); end
        error('patworks:doe:WholePlots', ...
            ['The model has %d terms in the hard-to-change factors alone%s, which %d whole ' ...
            'plots cannot estimate.'],numHardTerms,others,numPlots);
    end
end

function [base,indices,info]=structuredSearch(groups,fixedMatrix,layout,region,options,criterion,stream)
    n=numel(layout.Blocks); plots=layout.WholePlots;
    errors=patworks.doe.internal.errorStructure(n,WholePlots=plots,Blocks=layout.Blocks, ...
        BlockEffects=options.BlockEffects, ...
        WholePlotVarianceRatio=options.WholePlotVarianceRatio, ...
        BlockVarianceRatio=options.BlockVarianceRatio);
    decided=NaN(n,size(groups.Matrix,2)); decided(layout.FixedRows,:)=fixedMatrix;
    try
        [selected,info]=patworks.doe.internal.exchangeStructured(groups.Matrix,errors.Precision, ...
            WholePlot=plots,Block=layout.Blocks,HardGroup=groups.HardGroup, ...
            SoftSettings=groups.SoftSettings,EligibleGroups=groups.EligibleGroups, ...
            FixedRows=decided,PinnedGroup=groups.PinnedGroup,Criterion=criterion, ...
            RegionRows=region.Rows,Moments=region.Moments,NumStarts=double(options.NumStarts), ...
            Stream=stream,RankTolerance=groups.RankTolerance,ProgressFcn=options.ProgressFcn);
    catch problem
        if isempty(plots) || problem.identifier~="patworks:doe:RankDeficient", rethrow(problem); end
        error('patworks:doe:RankDeficient', ...
            ['No start of the search reached a plan that can estimate the model. Raise ' ...
            'NumRuns or NumWholePlots, or give Candidates with more settings of the other ' ...
            'factors at every hard-to-change setting; the vertices of a mixture have few.']);
    end
    selected(layout.FixedRows)=[];
    base=groups.Runs(selected,:); indices=groups.Index(selected);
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
