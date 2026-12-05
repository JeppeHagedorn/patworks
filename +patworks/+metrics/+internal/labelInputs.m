function [truth,prediction,classes] = labelInputs(truth,prediction,classes)
    %labelInputs - Normalize supported labels and validate class membership
    trueType = family(truth);
    predictionType = family(prediction);
    if trueType~=predictionType || numel(truth)~=numel(prediction)
        error('patworks:metrics:InvalidLabels', ...
            'Truth and predictions must be equally sized vectors from compatible label families.');
    end
    truth = truth(:);
    prediction = prediction(:);
    if trueType=="numeric"
        if ~strcmp(class(truth),class(prediction))
            error('patworks:metrics:InvalidLabels', ...
                'Numeric truth and predictions must have the same numeric class.');
        end
    else
        truth = string(truth);
        prediction = string(prediction);
    end
    if isempty(classes)
        classes = unique([truth;prediction],'sorted');
    else
        orderType = family(classes);
        if orderType~=trueType
            error('patworks:metrics:ClassOrder', ...
                'ClassOrder must use the same label family as the responses.');
        end
        classes = classes(:);
        if trueType=="text"
            classes = string(classes);
        elseif ~strcmp(class(truth),class(classes))
            error('patworks:metrics:ClassOrder', ...
                'Numeric ClassOrder must have the same numeric class as the responses.');
        end
        if numel(unique(classes))~=numel(classes)
            error('patworks:metrics:ClassOrder','ClassOrder must contain unique labels.');
        end
        if ~all(ismember(truth,classes)) || ~all(ismember(prediction,classes))
            error('patworks:metrics:UnknownClass', ...
                'ClassOrder must include every true and predicted label.');
        end
    end
end

function type = family(value)
    if isempty(value) || ~isvector(value)
        error('patworks:metrics:InvalidLabels','Class labels must be nonempty vectors.');
    end
    if isnumeric(value) || islogical(value)
        if ~isreal(value) || any(~isfinite(value))
            error('patworks:metrics:InvalidLabels','Numeric class labels must be finite and real.');
        end
        type = "numeric";
    elseif isstring(value) || iscellstr(value) || iscategorical(value)
        if (iscategorical(value) && any(isundefined(value))) || ...
                any(ismissing(string(value)))
            error('patworks:metrics:InvalidLabels','Class labels cannot be missing or undefined.');
        end
        type = "text";
    else
        error('patworks:metrics:InvalidLabels', ...
            'Use numeric/logical, string, cell-string or categorical class labels.');
    end
end
