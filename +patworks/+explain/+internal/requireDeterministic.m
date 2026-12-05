function requireDeterministic(value)
    %requireDeterministic - Reject known native advancing inference streams
    if isa(value,'patworks.augmentation.Augmenter')
        error('patworks:explain:StochasticPredictor', ...
            'Native augmentation steps retain advancing shared streams. Explain a deterministic fitted prediction procedure.');
    elseif isa(value,'patworks.Pipeline')
        for index=1:numel(value.Steps)
            patworks.explain.internal.requireDeterministic(value.Steps{index});
        end
    elseif isa(value,'patworks.compose.ColumnTransformer')
        for index=1:size(value.FittedBranches,1)
            patworks.explain.internal.requireDeterministic(value.FittedBranches{index,2});
        end
    elseif isa(value,'patworks.regression.PredictionEnsemble')
        for index=1:numel(value.FittedMembers)
            patworks.explain.internal.requireDeterministic(value.FittedMembers{index});
        end
    elseif isa(value,'patworks.regression.SplitConformalRegressor')
        patworks.explain.internal.requireDeterministic(value.FittedEstimator);
    end
end
