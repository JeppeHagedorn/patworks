function basis=modelBasis(schema)
    %modelBasis - Columns that the terms of a model multiply
    %   BASIS = modelBasis(SCHEMA) describes the columns to which the exponents
    %   in a Terms matrix refer: one per continuous factor, one per label of a
    %   categorical factor except the first, and one per mixture part except
    %   the last of each group. BASIS is a scalar struct with one element per
    %   column in
    %       Names    - "pH", "Catalyst=B"
    %       Source   - index of the factor in SCHEMA
    %       Category - true for a label of a categorical factor
    %       Level    - number of that label; 0 for the other columns
    %   and Dropped, the names of the mixture parts that are left out.
    %
    %   See also expandTerms, patworks.doe.modelMatrix
    names=strings(1,0); source=zeros(1,0); level=zeros(1,0); dropped=strings(1,0);
    groups=reshape(unique(schema.MixtureGroups(schema.Types=="mixture"),'stable'),1,[]);
    for group=groups
        members=find(schema.MixtureGroups==group);
        dropped(end+1)=schema.Names(members(end)); %#ok<AGROW>
    end
    for k=1:numel(schema.Names)
        if ismember(schema.Names(k),dropped), continue; end
        if schema.Types(k)=="categorical"
            for label=2:numel(schema.Levels{k})
                names(end+1)=schema.Names(k)+"="+schema.Levels{k}(label); %#ok<AGROW>
                source(end+1)=k; level(end+1)=label; %#ok<AGROW>
            end
        else
            names(end+1)=schema.Names(k); source(end+1)=k; level(end+1)=0; %#ok<AGROW>
        end
    end
    basis=struct('Names',names,'Source',source,'Category',level>0,'Level',level, ...
        'Dropped',dropped);
end
