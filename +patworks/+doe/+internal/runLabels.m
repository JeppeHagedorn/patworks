function numbers = runLabels(labels, numRuns, kind)
    %runLabels - Number the whole plots or blocks of an experiment
    %   NUMBERS = runLabels(LABELS, NUMRUNS, KIND) checks that LABELS holds one
    %   finite, nonmissing label per run and returns them as the numbers
    %   1, 2, ... in order of first appearance, as a column. LABELS is a
    %   numeric, logical, string, cellstr or categorical vector. KIND is
    %   "WholePlots" or "Blocks"; it names the option in the error
    %   patworks:doe:WholePlots or patworks:doe:Blocks.
    %
    %   See also errorStructure, patworks.doe.fitResponseSurface
    valid = (isnumeric(labels) || islogical(labels) || isstring(labels) || ...
        iscellstr(labels) || iscategorical(labels)) && isvector(labels) && ...
        numel(labels) == numRuns && ~any(ismissing(labels));
    if valid && isnumeric(labels)
        valid = isreal(labels) && all(isfinite(labels));
    end
    if ~valid && kind == "Blocks"
        error('patworks:doe:Blocks', ...
            'Blocks requires one finite/nonmissing label per run.');
    elseif ~valid
        error('patworks:doe:WholePlots', ...
            'WholePlots requires one finite/nonmissing label per run.');
    end
    [~, ~, numbers] = unique(reshape(labels, [], 1), 'stable');
    numbers = double(numbers);
end
