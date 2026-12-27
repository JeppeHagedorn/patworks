function requireRuns(runs, numRuns)
    %requireRuns - Refuse to analyse a model that does not hold its runs
    %   requireRuns(RUNS, NUMRUNS) raises patworks:doe:AnalysisData unless
    %   RUNS is a table with NUMRUNS rows. A ResponseSurfaceModel saved by
    %   version 1.2.0 or earlier has none; it can predict, but not analyse.
    %
    %   See also patworks.doe.ResponseSurfaceModel, patworks.doe.fitResponseSurface
    if ~istable(runs) || height(runs) ~= numRuns
        error('patworks:doe:AnalysisData', ...
            ['This model was fitted before PATworks stored its runs; refit it with ' ...
            'fitResponseSurface to analyse it.']);
    end
end
