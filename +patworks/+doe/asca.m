function result = asca(X,design,options)
    %ASCA - Decompose a balanced factorial spectral experiment
    %   R = patworks.doe.asca(X,DESIGN) separates measured variation into
    %   factor main effects, their interaction for a two-factor design,
    %   and residuals. DESIGN is a table with one or two discrete factors
    %   and one row per spectrum. Each cell must have equal replication.
    %   Each effect has its own PCA loadings, scores and sum of squares.
    %
    %   ASCA(...,Scale=true) standardizes each variable before analysis.
    %   NumComponents limits retained scores and loadings per effect.
    %   Effect matrices retain all components for exact reconstruction.
    %
    %   See also patworks.doe.design, patworks.decomposition.PCA
    arguments
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        design table
        options.NumComponents (1,1) double {mustBeInteger,mustBePositive,mustBeFinite} = 2
        options.Scale (1,1) logical = false
    end
    X=patworks.internal.matrix(X);
    [n,p]=size(X);
    nf=width(design);
    if height(design)~=n || ~ismember(nf,[1 2])
        error('patworks:doe:ASCADesign','Supply one or two factor columns and one design row per spectrum.');
    end
    names=string(design.Properties.VariableNames);
    codes=zeros(n,nf);
    levels=cell(1,nf);
    for f=1:nf
        ids=design.(names(f));
        if ~iscolumn(ids) || ~(isnumeric(ids) || islogical(ids) || isstring(ids) || ...
                iscategorical(ids) || iscellstr(ids)) || any(ismissing(ids)) || ...
                (isnumeric(ids) && (~isreal(ids) || any(~isfinite(ids))))
            error('patworks:doe:ASCAFactor','Each factor must contain one valid discrete level per row.');
        end
        [levels{f},~,codes(:,f)]=unique(ids,'stable');
        if numel(levels{f})<2
            error('patworks:doe:ASCAFactor','Factor %s needs at least two levels.',names(f));
        end
    end
    nLevels=cellfun(@numel,levels);
    cells=codes(:,1);
    if nf==2
        cells=sub2ind(nLevels,codes(:,1),codes(:,2));
    end
    counts=accumarray(cells,1,[prod(nLevels) 1]);
    if any(counts~=counts(1)) || any(counts==0)
        error('patworks:doe:ASCABalance','Classical ASCA requires all cells with equal replication.');
    end
    grandMean=mean(X,1);
    constant=all(X==X(1,:),1);
    grandMean(constant)=X(1,constant);
    scale=ones(1,p);
    if options.Scale
        scale=std(X,0,1);
        scale(constant | scale==0)=1;
    end
    centered=(X-grandMean)./scale;
    totalSS=sum(centered.^2,'all');
    tolerance=max(n,p)*eps(norm(centered,'fro'));
    residual=centered;
    effects=cell(1,nf+1+(nf==2));
    for f=1:nf
        matrix=levelMeans(centered,codes(:,f),nLevels(f));
        effects{f}=describe(names(f),"main",nLevels(f)-1,matrix);
        residual=residual-matrix;
    end
    if nf==2
        matrix=levelMeans(residual,cells,prod(nLevels));
        effects{nf+1}=describe(strjoin(names," × "),"interaction",prod(nLevels-1),matrix);
        residual=residual-matrix;
    end
    effects{end}=describe("Residual","residual",n-prod(nLevels),residual);
    effects=[effects{:}];
    summary=table([effects.Name]',[effects.Term]',[effects.DF]',[effects.SumSquares]', ...
        [effects.FractionOfTotal]',[effects.NumComponents]', ...
        'VariableNames',{'Name','Term','DF','SumSquares','FractionOfTotal','NumComponents'});
    result=struct('Summary',summary,'Effects',effects,'GrandMean',grandMean,'Scale',scale, ...
        'FactorNames',names,'Levels',{levels},'CellIndex',cells,'ReplicatesPerCell',counts(1), ...
        'TotalSumSquares',totalSS);

    function effect=describe(name,term,df,matrix)
        [u,s,v]=svd(matrix,'econ','vector');
        components=min(options.NumComponents,nnz(s>tolerance));
        keep=1:components;
        ss=sum(matrix.^2,'all');
        fraction=NaN;
        if totalSS>0, fraction=ss/totalSS; end
        effect=struct('Name',name,'Term',term,'DF',df,'Matrix',matrix,'SumSquares',ss, ...
            'FractionOfTotal',fraction,'NumComponents',components, ...
            'Scores',u(:,keep).*reshape(s(keep),1,[]),'Loadings',v(:,keep), ...
            'SingularValues',s(keep));
    end
end

function matrix=levelMeans(X,codes,count)
    % Multiply by a sparse incidence matrix to accumulate spectra by cell.
    membership=sparse((1:size(X,1))',codes,1,size(X,1),count);
    means=(membership'*X)./full(sum(membership,1)');
    matrix=means(codes,:);
end
