function feature=singleFeature(value,p,groups)
    %singleFeature - Reject incoherent singleton changes inside a group
    if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ...
            ~isfinite(value) || value<1 || value>p || fix(value)~=value
        error('patworks:explain:Feature','Feature must be one original predictor-column index.');
    end
    feature=double(value);
    if isempty(groups), return; end
    groups=patworks.explain.internal.groups(groups,p,[],false);
    for index=1:numel(groups)
        if ismember(feature,groups{index}) && numel(groups{index})>1
            error('patworks:explain:GroupedFeature','A singleton effect cannot split a declared multichannel group; provide a scientifically defined joint design separately.');
        end
    end
end
