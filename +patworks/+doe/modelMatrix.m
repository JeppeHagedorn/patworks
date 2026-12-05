function [matrix,info]=modelMatrix(schema,runs,options)
    %modelMatrix - Build explicit identifiable polynomial model terms
    %   MATRIX = modelMatrix(SCHEMA,RUNS) forms an intercept and linear
    %   terms from a physical factor table and a FactorSchema declaration.
    %
    %   MATRIX = modelMatrix(...,Model=M) uses linear, interactions or
    %   quadratic terms. Categories use treatment indicators, never ordinal
    %   codes. One mixture part per group is omitted with an intercept.
    %   Quadratic terms omit redundant indicator squares and products of
    %   indicators belonging to the same categorical factor.
    %
    %   MATRIX = modelMatrix(...,Terms=T) uses an explicit nonnegative
    %   integer exponent matrix over the independent basis coordinates.
    %
    %   [MATRIX,INFO] = modelMatrix(...) also returns basis/term names,
    %   exponent terms and omitted mixture-reference factors. These terms
    %   parameterize a polynomial; their scientific suitability is separate.
    %
    %   See also FactorSchema, diagnostics, fitResponseSurface
    arguments
        schema (1,1) patworks.doe.FactorSchema
        runs {mustBeA(runs,'table')}
        options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
            ["linear","interactions","quadratic"])} = "linear"
        options.Terms = []
    end
    coded=schema.encode(runs); n=height(runs);
    basis=zeros(n,0); names=strings(1,0); source=zeros(1,0);
    category=false(1,0); dropped=strings(1,0);
    groupNames=reshape(unique(schema.MixtureGroups(schema.Types=="mixture"),'stable'),1,[]);
    for group=groupNames
        members=find(schema.MixtureGroups==group);
        dropped(end+1)=schema.Names(members(end)); %#ok<AGROW>
    end
    for k=1:numel(schema.Names)
        if ismember(schema.Names(k),dropped), continue; end
        value=coded.(schema.Names(k));
        if schema.Types(k)=="categorical"
            for level=2:numel(schema.Levels{k})
                basis(:,end+1)=double(value==level); %#ok<AGROW>
                names(end+1)=schema.Names(k)+"="+schema.Levels{k}(level); %#ok<AGROW>
                source(end+1)=k; category(end+1)=true; %#ok<AGROW>
            end
        else
            basis(:,end+1)=value; names(end+1)=schema.Names(k); %#ok<AGROW>
            source(end+1)=k; category(end+1)=false; %#ok<AGROW>
        end
    end
    d=size(basis,2); terms=options.Terms;
    if isempty(terms)
        terms=[zeros(1,d);eye(d)];
        if string(options.Model)~="linear"
            for left=1:d
                for right=left+1:d
                    if category(left) && category(right) && source(left)==source(right)
                        continue
                    end
                    row=zeros(1,d); row([left right])=1;
                    terms(end+1,:)=row; %#ok<AGROW>
                end
            end
        end
        if string(options.Model)=="quadratic"
            terms=[terms;2*eye(d)];
            terms(end-d+find(category),:)=[];
        end
    elseif ~isnumeric(terms) || ~isreal(terms) || size(terms,2)~=d || ...
            any(~isfinite(terms) | terms<0 | terms~=fix(terms),'all') || ...
            size(unique(terms,'rows'),1)~=size(terms,1)
        error('patworks:doe:ModelTerms', ...
            'Terms must be unique nonnegative integer exponent rows over the reported basis.');
    end
    q=size(terms,1); matrix=ones(n,q); termNames=strings(1,q);
    for term=1:q
        parts=strings(1,0);
        for coordinate=reshape(find(terms(term,:)>0),1,[])
            power=terms(term,coordinate);
            matrix(:,term)=matrix(:,term).*basis(:,coordinate).^power;
            name=names(coordinate);
            if power>1, name=name+"^"+string(power); end
            parts(end+1)=name; %#ok<AGROW>
        end
        if isempty(parts), termNames(term)="Intercept";
        else, termNames(term)=strjoin(parts,":"); end
    end
    info=struct('Terms',double(terms),'TermNames',termNames, ...
        'BasisNames',names,'BasisFactorIndices',source, ...
        'DroppedMixtureFactors',dropped,'Model',string(options.Model));
end
