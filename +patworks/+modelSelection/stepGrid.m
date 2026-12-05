function steps = stepGrid(constructor, varargin)
    %stepGrid - Expand a constructor parameter grid into valid PATworks steps
    %   STEPS = patworks.modelSelection.stepGrid(CONSTRUCTOR, Name=Values, ...)
    %   expands the Cartesian product of supplied parameter vectors or cell
    %   arrays and constructs fresh unfitted step instances via CONSTRUCTOR,
    %   automatically pruning parameter tuples rejected by CONSTRUCTOR or
    %   degenerate polynomial derivatives (Derivative > PolyOrder).
    %
    %   Supply Filter=@(params) TF to enforce custom cross-parameter rules.
    %   Include [] alongside STEPS inside a stage cell array for +/- bypass:
    %       [{[]}, stepGrid(@patworks.preprocessing.SavGol, Window=5:2:25, ...)]
    %
    %   See also intervalSteps, screenPLS, parameterGrid

    if nargin < 1 || ~isa(constructor, 'function_handle') || ~isscalar(constructor)
        error('patworks:modelSelection:InvalidStepConstructor', ...
            'Supply a scalar constructor or factory function handle.');
    end
    if mod(numel(varargin), 2) ~= 0
        error('patworks:modelSelection:InvalidStepGridArgs', ...
            'Supply parameter grids as Name, Values pairs.');
    end

    filterFcn = [];
    paramNames = strings(0, 1);
    paramLists = cell(0, 1);
    for idx = 1:2:numel(varargin)
        rawName = varargin{idx};
        if ~(ischar(rawName) && isrow(rawName) || isstring(rawName) && isscalar(rawName))
            error('patworks:modelSelection:InvalidStepGridArgs', ...
                'Parameter names must be text scalars.');
        end
        name = string(rawName);
        val = varargin{idx + 1};
        if name == "Filter"
            if ~isempty(val) && (~isa(val, 'function_handle') || ~isscalar(val))
                error('patworks:modelSelection:InvalidStepFilter', ...
                    'Filter must be a scalar function handle @(params) tf.');
            end
            filterFcn = val;
        else
            paramNames(end + 1, 1) = name; %#ok<AGROW>
            paramLists{end + 1, 1} = toCandidateCell(val); %#ok<AGROW>
        end
    end

    if isempty(paramNames)
        instance = constructor();
        validateUnfittedStep(instance);
        steps = {instance};
        return
    end

    counts = cellfun(@numel, paramLists);
    if any(counts == 0)
        steps = cell(1, 0);
        return
    end

    ranges = arrayfun(@(c) 1:c, counts, UniformOutput=false);
    grids = cell(1, numel(counts));
    [grids{:}] = ndgrid(ranges{:});
    nTotal = numel(grids{1});
    collected = cell(1, nTotal);
    keep = false(1, nTotal);

    hasDeriv = any(paramNames == "Derivative");
    hasPoly = any(paramNames == "PolyOrder");

    for row = 1:nTotal
        paramStruct = struct();
        nvArgs = cell(1, 2 * numel(paramNames));
        for p = 1:numel(paramNames)
            chosen = paramLists{p}{grids{p}(row)};
            paramStruct.(paramNames(p)) = chosen;
            nvArgs{2 * p - 1} = char(paramNames(p));
            nvArgs{2 * p} = chosen;
        end

        % Prune identically-zero Savitzky-Golay derivative > polyOrder tuples
        if hasDeriv && hasPoly && isnumeric(paramStruct.Derivative) && ...
                isnumeric(paramStruct.PolyOrder) && ...
                isscalar(paramStruct.Derivative) && isscalar(paramStruct.PolyOrder) && ...
                paramStruct.Derivative > paramStruct.PolyOrder
            continue
        end

        if ~isempty(filterFcn) && ~logical(filterFcn(paramStruct))
            continue
        end

        try
            instance = constructor(nvArgs{:});
            validateUnfittedStep(instance);
            collected{row} = instance;
            keep(row) = true;
        catch
        end
    end

    steps = collected(keep);
end

function cells = toCandidateCell(val)
    if iscell(val)
        cells = reshape(val, 1, []);
    elseif (isstring(val) || isnumeric(val) || islogical(val) || iscategorical(val)) && ~isscalar(val)
        if ismatrix(val) && (size(val, 1) == 1 || size(val, 2) == 1)
            cells = num2cell(reshape(val, 1, []));
        else
            cells = {val};
        end
    else
        cells = {val};
    end
end

function validateUnfittedStep(instance)
    if isempty(instance)
        return
    end
    if ~isobject(instance) || ~isscalar(instance) || ...
            ~(isa(instance, 'patworks.Transformer') || ...
              (isprop(instance, 'IsFitted') && ismethod(instance, 'fit') && ismethod(instance, 'transform')))
        error('patworks:modelSelection:InvalidScreeningStep', ...
            'Each step must be an unfitted PATworks Transformer or [].');
    end
    if instance.IsFitted
        error('patworks:modelSelection:FittedTemplate', ...
            'Screening steps must be unfitted prototypes.');
    end
end
