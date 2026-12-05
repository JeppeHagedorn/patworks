classdef FactorSchema
    %FactorSchema - Declare physical experimental factors and coding
    %   OBJ = FactorSchema(NAMES) declares bounded continuous factors with
    %   default bounds [-1,1]. NAMES contains unique MATLAB variable names.
    %
    %   OBJ = FactorSchema(...,Bounds=B,Types=T,Levels=L,Units=U) declares
    %   P-by-2 physical bounds, factor types, a cell of candidate levels,
    %   and unit labels. Types are continuous, categorical or mixture.
    %   Categorical levels must be explicit text labels. Numeric Levels
    %   define candidate settings, rather than a discrete physical domain.
    %
    %   OBJ = FactorSchema(...,MixtureGroups=G) assigns mixture factors to
    %   separate sum-to-one groups. Mixture factors default to one group.
    %   Continuous factors code to [-1,1]; mixture fractions retain their
    %   physical values; categorical codes are one-based label indices.
    %   Category codes are identifiers, not quantitative model variables.
    %
    %   FactorSchema functions:
    %       encode   - Validate physical settings and return coded settings
    %       decode   - Validate coded settings and return physical settings
    %       toStruct - Return a portable declaration without an estimator
    %
    %   FactorSchema properties:
    %       Names         - Unique factor names in declared column order
    %       Types         - Continuous, categorical or mixture types
    %       Bounds        - Physical lower and upper bounds
    %       Levels        - Candidate numeric levels or category labels
    %       Units         - Physical unit labels without unit conversion
    %       MixtureGroups - Names of independent sum-to-one groups
    %
    %   See also design, modelMatrix
    properties (SetAccess=private)
        Names = strings(1,0) % Factor names in declared order
        Types = strings(1,0) % Factor types
        Bounds = zeros(0,2) % Physical bounds, one factor per row
        Levels = cell(1,0) % Candidate numeric levels or category labels
        Units = strings(1,0) % Physical units, without conversion
        MixtureGroups = strings(1,0) % Sum-to-one groups
    end
    methods
        function obj=FactorSchema(names,options)
            arguments
                names
                options.Types = []
                options.Bounds = []
                options.Levels = {}
                options.Units = []
                options.MixtureGroups = []
            end
            names=textVector(names,'FactorNames');
            p=numel(names);
            if p==0 || numel(unique(names))~=p || ...
                    any(~cellfun(@isvarname,cellstr(names))) || ...
                    any(ismember(names,["RunID","Block","StandardOrder", ...
                    "RunOrder","RunType","ReplicateGroup","ReplicateIndex"]))
                error('patworks:doe:FactorNames', ...
                    'Use unique valid factor names without run-sheet names.');
            end
            types=repmat("continuous",1,p);
            if ~isempty(options.Types), types=textVector(options.Types,'FactorTypes'); end
            if numel(types)~=p || any(~ismember(types,["continuous","categorical","mixture"]))
                error('patworks:doe:FactorTypes','Declare one supported type per factor.');
            end
            bounds=options.Bounds;
            if isempty(bounds)
                bounds=repmat([-1 1],p,1);
                bounds(types=="mixture",:)=repmat([0 1],sum(types=="mixture"),1);
                bounds(types=="categorical",:)=NaN;
            end
            numeric=types~="categorical";
            if ~isnumeric(bounds) || ~isreal(bounds) || ~isequal(size(bounds),[p 2])
                error('patworks:doe:FactorBounds','Bounds must be a real P-by-2 numeric matrix.');
            end
            if any(~isfinite(bounds(numeric,:)),'all') || ...
                    any(bounds(numeric,1)>=bounds(numeric,2))
                error('patworks:doe:FactorBounds','Numeric factors need finite increasing bounds.');
            end
            mixture=types=="mixture";
            if any(bounds(mixture,:)<0 | bounds(mixture,:)>1,'all')
                error('patworks:doe:MixtureBounds','Mixture bounds must lie between zero and one.');
            end
            levels=options.Levels;
            if isempty(levels), levels=cell(1,p); end
            if ~iscell(levels) || numel(levels)~=p
                error('patworks:doe:FactorLevel','Levels must be a cell with one entry per factor.');
            end
            levels=reshape(levels,1,[]);
            for k=1:p
                if types(k)=="categorical"
                    labels=textVector(levels{k},'FactorLevel');
                    if isempty(labels) || numel(unique(labels))~=numel(labels)
                        error('patworks:doe:FactorLevel','Categories need unique nonempty text labels.');
                    end
                    levels{k}=labels;
                elseif ~isempty(levels{k})
                    values=levels{k};
                    if ~isnumeric(values) || ~isreal(values) || ~isvector(values) || ...
                            any(~isfinite(values)) || numel(unique(values))~=numel(values) || ...
                            any(values<bounds(k,1) | values>bounds(k,2))
                        error('patworks:doe:FactorLevel','Numeric candidate levels must be unique and in bounds.');
                    end
                    levels{k}=reshape(double(values),1,[]);
                end
            end
            units=strings(1,p);
            if ~isempty(options.Units), units=textVector(options.Units,'FactorUnits',true); end
            if numel(units)~=p
                error('patworks:doe:FactorUnits','Supply one unit label per factor.');
            end
            groups=strings(1,p); groups(mixture)="mixture";
            if ~isempty(options.MixtureGroups)
                groups=textVector(options.MixtureGroups,'MixtureGroups',true);
            end
            if numel(groups)~=p || any(strlength(groups(mixture))==0) || ...
                    any(strlength(groups(~mixture))~=0)
                error('patworks:doe:MixtureGroups','Only mixture factors have nonempty group labels.');
            end
            groupNames=reshape(unique(groups(mixture),'stable'),1,[]);
            for group=groupNames
                mask=groups==group;
                if sum(bounds(mask,1))>1+1e-12 || sum(bounds(mask,2))<1-1e-12
                    error('patworks:doe:MixtureBounds','Each mixture group must have a feasible unit sum.');
                end
            end
            obj.Names=names; obj.Types=types; obj.Bounds=double(bounds);
            obj.Levels=levels; obj.Units=units; obj.MixtureGroups=groups;
        end

        function coded=encode(obj,runs)
            %encode - Validate physical factors and convert their coding
            %   CODED = encode(OBJ,RUNS) accepts a table containing exactly
            %   the declared factors. Known columns may arrive reordered.
            %
            %   See also decode, modelMatrix
            arguments
                obj (1,1) patworks.doe.FactorSchema
                runs {mustBeA(runs,'table')}
            end
            runs=orderedRuns(obj,runs); n=height(runs); p=numel(obj.Names);
            values=zeros(n,p);
            for k=1:p
                value=runs.(obj.Names(k));
                if obj.Types(k)=="categorical"
                    if ~(isstring(value) || iscellstr(value) || iscategorical(value)) || ...
                            ~isvector(value) && n~=0
                        error('patworks:doe:FactorLevel','Categorical settings must be text labels.');
                    end
                    [found,index]=ismember(string(value),obj.Levels{k});
                    if any(~found | ismissing(string(value)))
                        error('patworks:doe:FactorLevel','An unknown category was supplied.');
                    end
                    values(:,k)=index;
                else
                    tolerance=1e-12;
                    if obj.Types(k)=="continuous"
                        precision=max(eps(abs(obj.Bounds(k,:))));
                        span=diff(obj.Bounds(k,:));
                        if isfinite(span), precision=min(precision,eps(span)); end
                        tolerance=8*precision;
                    end
                    if ~isnumeric(value) || ~isreal(value) || size(value,2)~=1 || ...
                            any(~isfinite(value),'all') || ...
                            any(value<obj.Bounds(k,1)-tolerance | value>obj.Bounds(k,2)+tolerance)
                        error('patworks:doe:FactorBounds','Numeric settings must be finite columns in physical bounds.');
                    end
                    if obj.Types(k)=="mixture"
                        values(:,k)=value;
                    else
                        values(:,k)=2*(double(value)-obj.Bounds(k,1))/diff(obj.Bounds(k,:))-1;
                    end
                end
            end
            groups=reshape(unique(obj.MixtureGroups(obj.Types=="mixture"),'stable'),1,[]);
            for group=groups
                if any(abs(sum(values(:,obj.MixtureGroups==group),2)-1)>1e-10)
                    error('patworks:doe:MixtureSum','Mixture fractions in each group must sum to one.');
                end
            end
            coded=array2table(values,VariableNames=cellstr(obj.Names));
        end

        function runs=decode(obj,coded)
            %decode - Restore physical settings without clipping values
            %   RUNS = decode(OBJ,CODED) converts numeric code columns to
            %   physical settings and validates bounds and mixture sums.
            %
            %   See also encode, design
            arguments
                obj (1,1) patworks.doe.FactorSchema
                coded {mustBeA(coded,'table')}
            end
            coded=orderedRuns(obj,coded); runs=table();
            for k=1:numel(obj.Names)
                value=coded.(obj.Names(k));
                if ~isnumeric(value) || ~isreal(value) || size(value,2)~=1 || any(~isfinite(value),'all')
                    error('patworks:doe:FactorLevel','Coded settings must be finite numeric columns.');
                end
                if obj.Types(k)=="categorical"
                    if any(value<1 | value>numel(obj.Levels{k}) | value~=fix(value))
                        error('patworks:doe:FactorLevel','Categorical codes must identify declared levels.');
                    end
                    levels=obj.Levels{k};
                    runs.(obj.Names(k))=reshape(levels(value),[],1);
                elseif obj.Types(k)=="mixture"
                    runs.(obj.Names(k))=double(value);
                else
                    runs.(obj.Names(k))=obj.Bounds(k,1)+(double(value)+1)*diff(obj.Bounds(k,:))/2;
                end
            end
            obj.encode(runs);
        end

        function value=toStruct(obj)
            %toStruct - Return the portable factor declaration
            %   VALUE = toStruct(OBJ) returns names, physical bounds, units,
            %   levels, types and mixture groups for provenance exports.
            %
            %   See also exportPlan, encode
            value=struct('Names',obj.Names,'Types',obj.Types, ...
                'Bounds',obj.Bounds,'Levels',{obj.Levels}, ...
                'Units',obj.Units,'MixtureGroups',obj.MixtureGroups);
        end
    end
end

function value=textVector(value,identifier,allowEmpty)
    if nargin<3, allowEmpty=false; end
    if ~(ischar(value) && isrow(value) || isstring(value) || iscellstr(value)) || ...
            ~isvector(value) && ~isempty(value)
        error(['patworks:doe:' identifier],'Supply a text vector.');
    end
    value=reshape(string(value),1,[]);
    if any(ismissing(value)) || ~allowEmpty && any(strlength(value)==0)
        error(['patworks:doe:' identifier],'Text values must be nonmissing and nonempty.');
    end
end

function runs=orderedRuns(obj,runs)
    names=string(runs.Properties.VariableNames);
    if numel(names)~=numel(obj.Names) || ~all(ismember(obj.Names,names))
        error('patworks:doe:FactorNames','Run columns must match the declared factor names.');
    end
    runs=runs(:,cellstr(obj.Names));
end
