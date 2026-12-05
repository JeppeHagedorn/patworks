function Y = responseMatrix(Y, rows, targets)
    %responseMatrix - Validate numeric responses and their dimensions
    arguments
        Y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        rows (1,1) {mustBeNumeric,mustBeInteger,mustBePositive}
        targets = []
    end
    if isvector(Y) && numel(Y) == rows
        Y = Y(:);
    end
    Y = patworks.internal.matrix(Y);
    if size(Y,1) ~= rows
        error('patworks:regression:ResponseSize', ...
            'Responses must have one row per input sample.');
    end
    if ~isempty(targets) && size(Y,2) ~= targets
        error('patworks:regression:ResponseSize', ...
            'Expected %d response columns, received %d.',targets,size(Y,2));
    end
end
