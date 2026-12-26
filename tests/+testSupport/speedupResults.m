function values = speedupResults(name)
    %speedupResults - Results of one speed-up reference block with the PATworks on the path
    %   VALUES = testSupport.speedupResults(NAME) runs the fits of block NAME
    %   ("RobustPLS", "VSN", "StepwiseCLS" or "DesignSpace") on the inputs of
    %   testSupport.speedupCases and returns the numbers that
    %   tests/fixtures/speedup_reference.json stores for it. The generator
    %   calls it with the 1.2.0 checkout on the path and the tests with the
    %   current code, so both use one definition of every stored number.
    %
    %   Fields are double (compared with a tolerance), int32, logical or
    %   string (compared exactly):
    %       RobustPLS   - Robust (Alpha=0.75) and Classical (Alpha=1), each
    %                     with Coef, Intercept, XMean, YMean, XScores,
    %                     ScoreDistance, OrthogonalDistance, ResponseDistance,
    %                     the three cutoffs, InlierMask, TrainingWeights,
    %                     NumComponentsFitted and TerminationReason
    %       VSN         - Default (7 candidates) and Automatic (35), each with
    %                     Weights, ToleranceFitted, NumParametersFitted,
    %                     SelectedCandidate and one column per candidate of
    %                     NumParameters, Tolerance, Usable, Score (0 where not
    %                     usable), ValidCouples, ValidTrials, RejectedTrials
    %       StepwiseCLS - Unconstrained ("stepwise"), Nonnegative
    %                     ("stepwisennls") and Mixed (with a component mask),
    %                     each with Concentrations and Selected
    %       DesignSpace - Predictive and Mean, each with JointCounts (grid)
    %                     and MarginalCounts (grid points by responses) out of
    %                     NumSimulations, and MeanPredictions and PredictionSD
    %                     at every 20th grid point
    %
    %   See also testSupport.speedupCases, testSupport.verifySpeedupReference
    arguments
        name (1,1) string {mustBeMember(name, ["RobustPLS" "VSN" "StepwiseCLS" "DesignSpace"])}
    end
    cases = testSupport.speedupCases();
    input = cases.(name);
    switch name
        case "RobustPLS"
            values = struct('Robust', robustFit(input, 0.75), 'Classical', robustFit(input, 1));
        case "VSN"
            values = struct('Default', vsnFit(input, 2), 'Automatic', vsnFit(input, "auto"));
        case "StepwiseCLS"
            everyComponent = false(0, 1);   % the default: no component mask
            values = struct( ...
                'Unconstrained', stepwiseFit(input, input.SignedX, "stepwise", everyComponent), ...
                'Nonnegative', stepwiseFit(input, input.X, "stepwisennls", everyComponent), ...
                'Mixed', stepwiseFit(input, input.SignedX, "stepwisennls", input.NonnegativeComponents));
        case "DesignSpace"
            values = designSpaces(input);
    end
end

function values = robustFit(input, alpha)
    model = patworks.regression.RobustPLS(NumComponents=input.NumComponents, ...
        RobustComponents=input.RobustComponents, Alpha=alpha, Seed=input.Seed);
    model = fit(model, input.X, input.Y);
    details = diagnostics(model, input.X, input.Y);
    values = struct( ...
        'Coef', model.Coef, 'Intercept', model.Intercept, ...
        'XMean', model.XMean, 'YMean', model.YMean, 'XScores', model.XScores, ...
        'ScoreDistance', details.ScoreDistance, ...
        'OrthogonalDistance', details.OrthogonalDistance, ...
        'ResponseDistance', details.ResponseDistance, ...
        'ScoreCutoff', model.ScoreCutoff, 'OrthogonalCutoff', model.OrthogonalCutoff, ...
        'ResponseCutoff', model.ResponseCutoff, 'InlierMask', model.InlierMask, ...
        'TrainingWeights', model.TrainingWeights > 0, ...
        'NumComponentsFitted', int32(model.NumComponentsFitted), ...
        'TerminationReason', string(model.TerminationReason));
end

function values = vsnFit(input, order)
    fitted = fit(patworks.preprocessing.VSN(NumParameters=order, NumCouples=input.NumCouples, ...
        NumIterations=input.NumIterations, Seed=input.Seed, NJobs=1), input.X);
    grid = fitted.Result.grid_search;
    candidates = reshape(grid.Candidates, 1, []);
    score = [candidates.Score];
    usable = isfinite(score);       % an unusable candidate scores -Inf
    score(~usable) = 0;
    values = struct( ...
        'Weights', fitted.Weights, 'ToleranceFitted', fitted.ToleranceFitted, ...
        'NumParametersFitted', int32(fitted.NumParametersFitted), ...
        'SelectedCandidate', int32(grid.SelectedCandidate), ...
        'NumParameters', int32([candidates.NumParameters]), ...
        'Tolerance', [candidates.Tolerance], 'Usable', usable, 'Score', score, ...
        'ValidCouples', int32([candidates.ValidCouples]), ...
        'ValidTrials', int32([candidates.ValidTrials]), ...
        'RejectedTrials', int32([candidates.RejectedTrials]));
end

function values = stepwiseFit(input, X, algorithm, mask)
    model = patworks.regression.CLS(Algorithm=algorithm, PureSpectra=input.Library, ...
        NonnegativeComponents=mask, NJobs=1);
    model = fit(model, X);
    [concentrations, details] = predict(model, X);
    values = struct('Concentrations', concentrations, 'Selected', details.SelectedComponents);
end

function values = designSpaces(input)
    schema = patworks.doe.FactorSchema(input.Names, Bounds=input.Bounds);
    runs = array2table(input.Settings, VariableNames=cellstr(input.Names));
    model = patworks.doe.fitResponseSurface(schema, runs, input.Y, Model="quadratic");
    values = struct('Predictive', oneDesignSpace(model, input, "predictive"), ...
        'Mean', oneDesignSpace(model, input, "mean"));
end

function values = oneDesignSpace(model, input, mode)
    space = patworks.doe.designSpaceMC(model, input.Specs, GridSize=input.GridSize, ...
        NumSimulations=input.NumSimulations, Mode=mode, Seed=input.Seed);
    responses = size(input.Y, 2);
    some = 1:20:size(space.MeanPredictions, 1);
    values = struct( ...
        'JointCounts', int32(space.JointProbability * input.NumSimulations), ...
        'MarginalCounts', int32(reshape(space.MarginalProbability, [], responses) * input.NumSimulations), ...
        'MeanPredictions', space.MeanPredictions(some, :), ...
        'PredictionSD', space.PredictionSD(some, :));
end
