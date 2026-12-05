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
    if ~isa(scorer,'function_handle') && ~strcmpi(scorer,'model')
        metricLower = lower(string(scorer));
        if any(metricLower == ["rmse","mse","mae","r2"]) && ...
                isnumeric(result.PooledTruth) && isreal(result.PooledTruth) && ...
                isnumeric(result.PooledPredictions) && isreal(result.PooledPredictions) && ...
                all(isfinite(result.PooledPredictions(:)))
            result.PooledScore = patworks.metrics.internal.scoreRegressionPath( ...
                metricLower,result.PooledTruth,result.PooledPredictions,[],result.PooledWeights);
        else
            result.PooledScore = patworks.metrics.evaluate(result.PooledTruth,result.PooledPredictions, ...
                Metric=scorer,SampleWeights=result.PooledWeights,VectorAsSamples=false);
        end
    elseif aggregation=="pooled"
        if isempty(result.PooledWeights)
            result.PooledScore = scorer(result.PooledTruth,result.PooledPredictions);
        else
            result.PooledScore = scorer(result.PooledTruth,result.PooledPredictions,result.PooledWeights);
        end
    end
    result.Aggregation = aggregation;
    result.Score = result.MeanScore;
    if aggregation=="pooled"
        result.Score = result.PooledScore;
        if ~isnumeric(result.Score) || ~isreal(result.Score) || ~isscalar(result.Score) || ~isfinite(result.Score)
            error('patworks:modelSelection:InvalidScore','The pooled scoring rule must produce one finite real scalar.');
        end
    end
end
