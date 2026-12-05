function reference = specimenReference(observed,specimen,names)
    %specimenReference - Resolve the fixed observed response of a specimen
    reference = min(observed,[],1,'omitnan');
    upper = max(observed,[],1,'omitnan');
    conflict = find(reference~=upper & ~isnan(reference),1);
    if ~isempty(conflict)
        error('patworks:metrics:SpecimenReference', ...
            'Observed values differ for specimen %s, response %s.',specimen,names(conflict));
    end
end
