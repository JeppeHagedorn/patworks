function [truth,prediction] = regressionInputs(truth,prediction,vectorAsSamples)
    %regressionInputs - Validate and orient numeric prediction responses
    if ~isnumeric(truth) || ~isnumeric(prediction) || ...
            ~isreal(truth) || ~isreal(prediction) || ...
            isempty(truth) || isempty(prediction) || ...
            ~ismatrix(truth) || ~ismatrix(prediction) || ...
            any(~isfinite(truth),'all') || any(~isfinite(prediction),'all')
        error('patworks:metrics:InvalidResponses', ...
            'Regression responses and predictions must be finite real numeric matrices.');
    end
    if vectorAsSamples && isvector(truth)
        truth = truth(:);
    end
    if vectorAsSamples && isvector(prediction)
        prediction = prediction(:);
    end
    if ~isequal(size(truth),size(prediction))
        error('patworks:metrics:PredictionSize', ...
            'Responses and predictions must have identical sample/response sizes.');
    end
    truth = double(truth);
    prediction = double(prediction);
end
