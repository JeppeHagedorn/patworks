function mask=feasibleRuns(callback,runs)
    %feasibleRuns - Which runs ConstraintFcn allows
    %   MASK = feasibleRuns(CALLBACK,RUNS) calls the ConstraintFcn CALLBACK on
    %   the table RUNS and checks what it returns: one logical value per row, as
    %   a column. Without a callback, or without runs, every row is allowed.
    %
    %   Error: patworks:doe:Constraint when CALLBACK returns anything else.
    %
    %   See also patworks.doe.design, predictionRegion
    mask=true(height(runs),1);
    if isempty(callback) || isempty(runs), return; end
    mask=callback(runs);
    if ~islogical(mask) || ~isequal(size(mask),[height(runs),1])
        error('patworks:doe:Constraint','ConstraintFcn must return one logical column per run.');
    end
end
