function result = finalizeCVScore(result,splits,y,weights,aggregation,pooledPrecomputed)
    %finalizeCVScore - Retain ordered test appearances and score the requested unit
    scorer = result.Scoring;
    result.Splits = splits;
    if nargin >= 6 && ~isempty(pooledPrecomputed)
        result.PooledSampleIndices = pooledPrecomputed.Indices;
        result.PooledTruth = pooledPrecomputed.Truth;
        result.PooledWeights = pooledPrecomputed.Weights;
    else
        result.PooledSampleIndices = vertcat(splits.TestIndices);
        result.PooledTruth = y(result.PooledSampleIndices,:);
        result.PooledWeights = [];
        if ~isempty(weights), result.PooledWeights = weights(result.PooledSampleIndices); end
    end
    result.PooledPredictions = vertcat(result.SplitPredictions{:});
    result.PooledScore = [];
    % Rows with a missing response (NaN; PLS with MissingY="omit") keep their
    % predictions in the Pooled* fields but are left out of the score.
    truth = result.PooledTruth;
    predictions = result.PooledPredictions;
    pooledWeights = result.PooledWeights;
    if isnumeric(truth) && any(isnan(truth), 'all')
        known = ~any(isnan(truth), 2);
        truth = truth(known, :);
        predictions = predictions(known, :);
        if ~isempty(pooledWeights)
            pooledWeights = pooledWeights(known);
        end
    end
    if ~isa(scorer,'function_handle') && ~strcmpi(scorer,'model')
        metricLower = lower(string(scorer));
        if any(metricLower == ["rmse","mse","mae","r2"]) && ...
                isnumeric(truth) && isreal(truth) && ...
                isnumeric(predictions) && isreal(predictions) && ...
                all(isfinite(predictions(:)))
            result.PooledScore = patworks.metrics.internal.scoreRegressionPath( ...
                metricLower,truth,predictions,[],pooledWeights);
        else
            result.PooledScore = patworks.metrics.evaluate(truth,predictions, ...
                Metric=scorer,SampleWeights=pooledWeights,VectorAsSamples=false);
        end
    elseif aggregation=="pooled"
        if isempty(pooledWeights)
            result.PooledScore = scorer(truth,predictions);
        else
            result.PooledScore = scorer(truth,predictions,pooledWeights);
        end
    end
    result.Aggregation = aggregation;
    result.Score = result.MeanScore;
    if aggregation=="pooled"
        result.Score = result.PooledScore;
        if ~isnumeric(result.Score) || ~isreal(result.Score) || ~isscalar(result.Score) || ~isfinite(result.Score)
            if isnumeric(result.Score) && isscalar(result.Score) && isreal(result.Score) && ...
                    result.Score == Inf && ~isa(scorer,'function_handle') && ...
                    startsWith(lower(string(scorer)),"rpd")
                error('patworks:modelSelection:InvalidScore', ...
                    ['RPD is infinite because its denominator is zero (zero error: the predictions ' ...
                     'match the references exactly; for rpdsep also a constant offset, zero SEP), ' ...
                     'so it cannot be ranked. Score this model with "rmse".']);
            end
            error('patworks:modelSelection:InvalidScore','The pooled scoring rule must produce one finite real scalar.');
        end
    end
end
