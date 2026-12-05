function [classes, codes, labels] = nativeClassLabels(labels, count)
    %nativeClassLabels - Encode finite observed class labels without coercion
    accepted = isnumeric(labels) || islogical(labels) || isstring(labels) || ...
        iscellstr(labels) || iscategorical(labels);
    if ~accepted || isempty(labels) || ~isvector(labels) || numel(labels) ~= count
        error('patworks:classification:InvalidLabels', ...
            'Supply one finite, nonmissing discrete class label per row.');
    end
    labels = labels(:);
    badNumeric = isnumeric(labels) && (~isreal(labels) || any(~isfinite(labels)));
    badText = (isstring(labels) && (any(ismissing(labels)) || any(strlength(labels) == 0))) || ...
        (iscellstr(labels) && any(cellfun('isempty', labels)));
    badCat = iscategorical(labels) && any(isundefined(labels));
    if badNumeric || badText || badCat
        error('patworks:classification:InvalidLabels', ...
            'Class labels must be finite, present and nonempty.');
    end
    [classes, ~, codes] = unique(labels);
    classes = classes(:);
    codes = double(codes(:));
end
