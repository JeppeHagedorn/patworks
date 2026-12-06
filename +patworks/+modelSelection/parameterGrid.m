function candidates = parameterGrid(grid)
    %parameterGrid - List every combination of the given setting values
    %   CANDIDATES = patworks.modelSelection.parameterGrid(GRID) takes a scalar
    %   struct whose fields hold the values to try and returns a struct array
    %   with one element per combination (the Cartesian product). Use it to
    %   build the CANDIDATES of gridSearch or randomSearch; use stepGrid to
    %   build preprocessing step objects for screenPLS.
    %
    %   Inputs:
    %       GRID - scalar struct; each field is a vector of values or a cell
    %              vector of arbitrary values (strings, structs, objects). An
    %              empty struct gives one candidate without fields.
    %
    %   Notes:
    %       The first field varies fastest. struct('a', {{...}}) needs double
    %       braces for cell values, because struct() expands a plain cell.
    %
    %   Example:
    %       grid = struct('Window', [7 11 15], 'NumComponents', [2 4]);
    %       candidates = patworks.modelSelection.parameterGrid(grid);
    %       disp(struct2table(candidates(:)))
    %
    %   See also gridSearch, randomSearch, sampleParameters, stepGrid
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
