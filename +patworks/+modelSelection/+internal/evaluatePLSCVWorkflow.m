function result = evaluatePLSCVWorkflow(spec, X, y)
    %evaluatePLSCVWorkflow - Run a plsCVWorkflow: crossValidate of a plain PLS
    %   RESULT = evaluatePLSCVWorkflow(SPEC, X, Y) is the exact statistic of
    %   patworks.modelSelection.plsCVWorkflow; permutationTest reproduces it
    %   with fold Gram matrices (batchedPermutationStatistics).

    pls = patworks.regression.PLS(NumComponents=spec.NumComponents, Scale=spec.Scale);
    if isempty(spec.Splits)
        design = {'FoldIDs', spec.FoldIDs};
    else
        design = {'Splits', spec.Splits};
    end
    result = patworks.modelSelection.crossValidate(pls, X, y, design{:}, ...
        Scoring=spec.Scoring, Aggregation=spec.Aggregation, NJobs=1);
end
