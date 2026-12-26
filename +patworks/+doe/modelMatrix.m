function [matrix,info]=modelMatrix(schema,runs,options)
    %modelMatrix - Build the polynomial model matrix for a set of runs
    %   [C, INFO] = patworks.doe.modelMatrix(SCHEMA, RUNS, Model=M) returns
    %   the model matrix (intercept and polynomial terms, one row per run) for
    %   a table of physical runs. Use it to inspect which terms a model has
    %   before planning or fitting; design, diagnostics and fitResponseSurface
    %   call it for you.
    %
    %   Inputs:
    %       SCHEMA - patworks.doe.FactorSchema
    %       RUNS   - table of physical settings, one column per factor
    %
    %   Options:
    %       Model - "linear" (default), "interactions" (adds products),
    %               "quadratic" (adds products and squares) or
    %               "purequadratic" (adds squares only)
    %       Terms - explicit nonnegative integer exponent matrix, one row per
    %               term and one column per INFO.BasisNames entry (overrides
    %               Model)
    %       CategoryCoding - columns of a categorical factor: "treatment"
    %               (default; 1 for the label, 0 otherwise) or "effect" (as
    %               treatment, but -1 for the first label, so that the
    %               effects of all labels sum to zero)
    %
    %   Result:
    %       C    - runs-by-terms model matrix on the coded scale
    %       INFO - Terms, TermNames, BasisNames, BasisFactorIndices,
    %              DroppedMixtureFactors, Model, CategoryCoding
    %
    %   Notes:
    %       Categorical factors get one column per label except the first; the
    %       term names do not depend on CategoryCoding. Fitted models use
    %       treatment coding (first label is the reference). With an
    %       intercept one mixture part per group is left out
    %       (INFO.DroppedMixtureFactors); its effect is not zero, it is the
    %       reference.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       [C, info] = patworks.doe.modelMatrix(factors, plan.PhysicalRuns, Model="interactions");
    %       info.TermNames
    %
    %   See also FactorSchema, diagnostics, fitResponseSurface
    arguments
        schema (1,1) patworks.doe.FactorSchema
        runs {mustBeA(runs,'table')}
        options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
            ["linear","interactions","quadratic","purequadratic"])} = "linear"
        options.Terms = []
        options.CategoryCoding {mustBeTextScalar,mustBeMember(options.CategoryCoding, ...
            ["treatment","effect"])} = "treatment"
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
            reference=double(value==1)*double(string(options.CategoryCoding)=="effect");
            for level=2:numel(schema.Levels{k})
                basis(:,end+1)=double(value==level)-reference; %#ok<AGROW>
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
        if ismember(string(options.Model),["interactions","quadratic"])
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
        if ismember(string(options.Model),["quadratic","purequadratic"])
            terms=[terms;2*eye(d)];
            terms(end-d+find(category),:)=[];
        end
    elseif ~isnumeric(terms) || ~isreal(terms) || ~ismatrix(terms) || size(terms,2)~=d || ...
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
            exponent=power;
            if category(coordinate), exponent=1; end   % a label is present or not
            matrix(:,term)=matrix(:,term).*basis(:,coordinate).^exponent;
            name=names(coordinate);
            if power>1, name=name+"^"+string(power); end
            parts(end+1)=name; %#ok<AGROW>
        end
        if isempty(parts), termNames(term)="Intercept";
        else, termNames(term)=strjoin(parts,":"); end
    end
    info=struct('Terms',double(terms),'TermNames',termNames, ...
        'BasisNames',names,'BasisFactorIndices',source, ...
        'DroppedMixtureFactors',dropped,'Model',string(options.Model), ...
        'CategoryCoding',string(options.CategoryCoding));
end
