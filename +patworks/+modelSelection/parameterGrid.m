function candidates = parameterGrid(grid)
    %parameterGrid - Enumerate an explicit finite parameter grid
    %   CANDIDATES = parameterGrid(GRID) returns a struct array containing
    %   every combination of the scalar structure's fields. Each field is
    %   a vector of values or a cell vector of arbitrary parameter values.
    %   An empty struct produces one candidate with no parameters.
    %
    %   Example:
    %       grid = struct('Components',[2 4],'Window',[7 11]);
    %       candidates = patworks.modelSelection.parameterGrid(grid);
    %
    %   See also patworks.modelSelection.gridSearch
    arguments
        grid (1,1) {mustBeA(grid,'struct')}
    end
    names = fieldnames(grid);
    candidates = struct();
    for index=1:numel(names)
        values = grid.(names{index});
        if isempty(values) || ~isvector(values) || ...
                ~(isnumeric(values) || islogical(values) || isstring(values) || iscell(values))
            error('patworks:modelSelection:InvalidGrid', ...
                'Each grid field must be a nonempty vector or cell vector.');
        end
        if ~iscell(values)
            values = num2cell(values);
        end
        expanded = repmat(candidates,1,numel(values));
        width = numel(candidates);
        for valueIndex=1:numel(values)
            for row=1:width
                expanded((valueIndex-1)*width+row).(names{index}) = values{valueIndex};
            end
        end
        candidates = expanded;
    end
end
