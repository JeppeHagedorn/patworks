function [cols, feasible] = closeMixtures(schema, cols, plotIdx, fixedValues, nGrid)
    %closeMixtures - Make the parts of every mixture add up to one
    %   [COLS, FEASIBLE] = closeMixtures(SCHEMA, COLS, PLOTIDX, FIXEDVALUES, N)
    %   gives the free mixture factors of each group the remainder of the unit
    %   sum, in proportion to the middle of their bounds. COLS is a cell array
    %   with one column of N physical values per factor of SCHEMA. Free are the
    %   factors that are neither in PLOTIDX (indices of factors whose values
    %   vary) nor a field of the struct FIXEDVALUES ([] for none).
    %
    %   FEASIBLE is an N-by-1 logical: false where a mixture factor leaves its
    %   bounds or a group without free factors does not add up to one.
    %
    %   See also patworks.doe.designSpaceMC, patworks.doe.FactorSchema
    feasible = true(nGrid, 1);
    names = string(schema.Names(:));
    mixIdx = find(schema.Types == "mixture");
    if isempty(mixIdx)
        return
    end
    groups = unique(schema.MixtureGroups(mixIdx), 'stable');
    for g = 1:numel(groups)
        members = reshape(mixIdx(schema.MixtureGroups(mixIdx) == groups(g)), 1, []);
        isFixed = false(1, numel(members));
        if isstruct(fixedValues)
            isFixed = reshape(isfield(fixedValues, cellstr(names(members))), 1, []);
        end
        isFree = ~ismember(members, plotIdx) & ~isFixed;
        free = members(isFree);
        given = members(~isFree);
        if ~isempty(free)
            total = zeros(nGrid, 1);
            for k = given
                total = total + double(cols{k});
            end
            middles = mean(schema.Bounds(free, :), 2).';
            if sum(middles) > 0
                weights = middles / sum(middles);
            else
                weights = ones(1, numel(free)) / numel(free);
            end
            remainder = 1 - total;
            for idx = 1:numel(free)
                cols{free(idx)} = remainder * weights(idx);
            end
        end
        tolerance = 1e-10;
        for k = members
            value = double(cols{k});
            feasible = feasible & value >= schema.Bounds(k, 1) - tolerance & ...
                value <= schema.Bounds(k, 2) + tolerance;
        end
        groupSum = zeros(nGrid, 1);
        for k = members
            groupSum = groupSum + double(cols{k});
        end
        feasible = feasible & abs(groupSum - 1) <= tolerance;
    end
end
