function [unit, labels, space] = processCoordinates(schema, coded)
    %processCoordinates - Coordinates in which the process model measures distance
    %   [UNIT, LABELS] = processCoordinates(SCHEMA, CODED) takes settings in the
    %   coding of FactorSchema.encode, one row each, and returns
    %       UNIT   - one column per continuous factor and per mixture part that
    %                can vary: 0 at the low end of its range and 1 at the high
    %                end. For a mixture part this is the range it can really
    %                reach, given the bounds of the other parts
    %       LABELS - one column per categorical factor: the number of the label,
    %                to be compared only as equal or different
    %
    %   [UNIT, LABELS, SPACE] = processCoordinates(...) also describes the
    %   factors in the scalar struct SPACE:
    %       UnitFactors   - factor of every column of UNIT (row)
    %       LabelFactors  - factor of every column of LABELS (row)
    %       FreeDimension - directions in which UNIT can vary: continuous
    %                       factors, and for every mixture its parts that can
    %                       vary minus one; at least 1
    %       NumFactors    - all factors, a mixture counted as its parts minus one
    %       MinRuns       - fewest results from which a model is fitted: 5, or
    %                       NumFactors + 1 if that is more
    %
    %   The inputs are not checked: a search calls this function often.
    %
    %   See also codeMadeRuns, processPairs, fitProcess
    unit = (coded + 1)/2;
    varies = schema.Types == "continuous";
    freeDimension = nnz(varies);
    isPart = schema.Types == "mixture";
    numGroups = 0;
    for group = reshape(unique(schema.MixtureGroups(isPart), 'stable'), 1, [])
        members = find(schema.MixtureGroups == group);
        low = schema.Bounds(members, 1).';
        high = schema.Bounds(members, 2).';
        reachLow = max(low, 1 - (sum(high) - high));
        reachHigh = min(high, 1 - (sum(low) - low));
        width = reachHigh - reachLow;
        free = width > 1e-9;
        unit(:, members(free)) = (coded(:, members(free)) - reachLow(free))./width(free);
        varies(members(free)) = true;
        freeDimension = freeDimension + max(nnz(free) - 1, 0);
        numGroups = numGroups + 1;
    end
    unit = unit(:, varies);
    isLabel = schema.Types == "categorical";
    labels = coded(:, isLabel);
    numFactors = numel(schema.Names) - numGroups;
    space = struct('UnitFactors', find(varies), 'LabelFactors', find(isLabel), ...
        'FreeDimension', max(freeDimension, 1), 'NumFactors', numFactors, ...
        'MinRuns', max(5, numFactors + 1));
end
