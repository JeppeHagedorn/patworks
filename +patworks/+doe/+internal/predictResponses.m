function [predicted, lower, upper, standardError] = predictResponses(fitted, coded)
    %predictResponses - Predictions of all responses at coded settings
    %   PREDICTED = predictResponses(FITTED, CODED) returns one row per row of
    %   CODED and one column per response of FITTED, the output of
    %   responseModels. CODED has one column per factor in the coding of
    %   FactorSchema.encode.
    %
    %   [PREDICTED, LOWER, UPPER, SE] = predictResponses(...) also returns the
    %   range of one new run at the confidence level of FITTED and the standard
    %   error behind it, NaN where they are not defined.
    %
    %   The values are those of the predict method of the models up to rounding.
    %   No tables are built for a model with independent errors, because a
    %   search asks for many small sets of settings. A model with whole plots or
    %   random blocks goes through its own predict method for the ranges.
    %
    %   See also responseModels, expandTerms, processPrediction,
    %   patworks.doe.ResponseSurfaceModel
    predicted = zeros(size(coded, 1), fitted.NumResponses);
    lower = NaN(size(predicted));
    upper = lower;
    standardError = lower;
    last = 0;
    for part = fitted.Parts
        columns = last + (1:part.NumResponses);
        last = last + part.NumResponses;
        if ~isempty(part.Processes)
            [unit, labels] = patworks.doe.internal.processCoordinates(fitted.Schema, coded);
            if nargout < 2
                predicted(:, columns) = patworks.doe.internal.processPrediction( ...
                    part.Processes, unit, labels, 1);
                continue
            end
            [predicted(:, columns), standardError(:, columns)] = ...
                patworks.doe.internal.processPrediction(part.Processes, unit, labels, 1);
            halfWidth = part.Critical*standardError(:, columns);
            lower(:, columns) = predicted(:, columns) - halfWidth;
            upper(:, columns) = predicted(:, columns) + halfWidth;
            continue
        end
        if part.IsMixed && nargout > 1
            settings = fitted.Schema.decode( ...
                array2table(coded, VariableNames=cellstr(fitted.Schema.Names)));
            [predicted(:, columns), lower(:, columns), upper(:, columns), details] = ...
                part.Model.predict(settings, Interval="prediction", Confidence=fitted.Confidence);
            standardError(:, columns) = details.StandardError;
            continue
        end
        matrix = patworks.doe.internal.expandTerms(fitted.Schema, coded, part.Terms);
        predicted(:, columns) = matrix*part.Coefficients;
        if nargout > 1 && ~isnan(part.Critical)
            leverage = sum((matrix*part.Inverse).^2, 2);
            standardError(:, columns) = sqrt((leverage + 1)*part.ResidualVariance);
            halfWidth = part.Critical*standardError(:, columns);
            lower(:, columns) = predicted(:, columns) - halfWidth;
            upper(:, columns) = predicted(:, columns) + halfWidth;
        end
    end
end
