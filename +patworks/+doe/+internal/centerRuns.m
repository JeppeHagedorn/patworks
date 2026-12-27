function runs=centerRuns(schema,count)
    %centerRuns - Runs in the middle of the region of a factor schema
    %   RUNS = centerRuns(SCHEMA,COUNT) returns a table with COUNT equal rows of
    %   physical settings: every continuous factor at the middle of its bounds,
    %   and every mixture group at its lower bounds plus the rest of the unit
    %   sum, divided in proportion to the width of the bounds. The candidate
    %   Levels of a factor are not looked at.
    %
    %   Error: patworks:doe:CenterPoints for COUNT > 0 with a categorical
    %   factor, which has no middle.
    %
    %   See also patworks.doe.design, patworks.doe.suggestDesign
    if count>0 && any(schema.Types=="categorical")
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
