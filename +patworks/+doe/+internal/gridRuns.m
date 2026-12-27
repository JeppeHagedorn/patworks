function [runs,used]=gridRuns(schema,degree,threeLevels,limit,points)
    %gridRuns - candidateGrid that raises an error when the grid cannot be used
    %   [RUNS,USED] = gridRuns(SCHEMA,DEGREE,THREELEVELS,LIMIT,POINTS) returns
    %   the first and the last output of candidateGrid, whose help describes
    %   the inputs. USED says which settings every mixture group got.
    %
    %   Errors: patworks:doe:NoFeasibleRuns, patworks:doe:MixtureBounds and
    %   patworks:doe:CandidateBudget, each with what the user can change.
    %
    %   See also candidateGrid, tableRuns, optimalRuns
    [runs,count,status,used]=patworks.doe.internal.candidateGrid( ...
        schema,degree,threeLevels,limit,points);
    switch status
        case "empty"
            error('patworks:doe:NoFeasibleRuns', ...
                ['The selected mixture lattice has no feasible settings. ' ...
                'Try MixturePoints="vertices".']);
        case "not-a-simplex"
            error('patworks:doe:MixtureBounds', ...
                'Upper bounds cut this simplex; use MixturePoints="vertices".');
        case "lattice-too-large"
            error('patworks:doe:CandidateBudget','Mixture lattice exceeds MaxCandidates.');
        case "too-large"
            if isnan(count)
                error('patworks:doe:CandidateBudget', ...
                    ['The vertices of a mixture group cannot be listed: it has more than 14 ' ...
                    'parts, or they exceed MaxCandidates.']);
            end
            error('patworks:doe:CandidateBudget','Cartesian candidate grid exceeds MaxCandidates.');
    end
end
