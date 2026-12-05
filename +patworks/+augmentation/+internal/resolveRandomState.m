function stream = resolveRandomState(specification)
    %resolveRandomState - Resolve an empty, integer or handle random-state specification
    if isempty(specification)
        stream = patworks.augmentation.internal.globalRandomState();
    elseif isa(specification,'patworks.augmentation.internal.RandomState')
        stream = specification;
    else
        stream = patworks.augmentation.internal.RandomState(specification);
    end
end
