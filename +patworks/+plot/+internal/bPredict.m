function prediction = bPredict(model, d, response)
    %bPredict - Predictions of one response for SpectralData from any fitted regressor
    %   P = bPredict(MODEL,D,R) returns an n-by-1 column of predictions of
    %   response R. Models whose predict accepts SpectralData get D; models
    %   whose predict takes a plain matrix only (SplitConformalRegressor and
    %   other wrappers) get D.X with D's metadata.
    %
    %   MODEL may also be the predictions themselves (numeric, one row per
    %   sample of D), e.g. out-of-fold predictions from crossValidate.
    arguments
        model
        d (1,1) patworks.SpectralData
        response (1,1) double = 1
    end
    if isnumeric(model)
        prediction = model;
    elseif isa(model, 'patworks.regression.SplitConformalRegressor')
        prediction = predict(model, d.X, Metadata=d.metadata());
    else
        try
            prediction = predict(model, d);
        catch err
            if ~any(startsWith(string(err.identifier), ["MATLAB:validators", "MATLAB:validation"]))
                rethrow(err);
            end
            prediction = predict(model, d.X, Metadata=d.metadata());
        end
    end
    if isa(prediction, 'patworks.SpectralData')
        prediction = prediction.X;
    end
    prediction = double(prediction);
    if size(prediction, 1) ~= d.NumSamples
        error('patworks:plot:Prediction', 'Got %d predictions for %d samples.', ...
            size(prediction, 1), d.NumSamples);
    end
    prediction = prediction(:, min(response, size(prediction, 2)));
end
