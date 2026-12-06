function [groups,names]=groups(value,p,names,complete)
    %GROUPS - Validate disjoint original-column groups and explicit labels
    if isempty(value), value=num2cell(1:p); end
    if ~iscell(value) || ~isvector(value) || isempty(value)
        error('patworks:explain:Groups','VariableGroups must be a nonempty cell vector of original column indices.');
    end
    groups=reshape(value,[],1); used=[];
    for index=1:numel(groups)
        columns=groups{index};
        if ~isnumeric(columns) || ~isreal(columns) || ~isvector(columns) || isempty(columns) || ...
                any(~isfinite(columns) | columns<1 | columns>p | fix(columns)~=columns) || ...
                numel(unique(columns))~=numel(columns) || ~isempty(intersect(used,columns))
            error('patworks:explain:Groups','VariableGroups must contain distinct, disjoint valid original columns.');
        end
        groups{index}=reshape(double(columns),1,[]); used=[used,groups{index}]; %#ok<AGROW>
    end
    if complete && ~isequal(sort(used),1:p)
        error('patworks:explain:GroupPartition','Shapley groups must partition every raw predictor column.');
    end
    if isempty(names)
        names="group_"+string((1:numel(groups)).');
    elseif ~(isstring(names) || iscellstr(names)) || ~isvector(names) || numel(names)~=numel(groups)
        error('patworks:explain:Groups','Supply one VariableGroupNames label per group.');
    else
        names=string(names(:));
    end
    if any(ismissing(names) | strlength(names)==0)
        error('patworks:explain:Groups','VariableGroupNames must be nonempty labels.');
    end
end
