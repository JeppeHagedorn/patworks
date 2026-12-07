function steps = stepGrid(constructor, varargin)
    %stepGrid - Create one preprocessing step for every combination of settings
    %   STEPS = patworks.modelSelection.stepGrid(CONSTRUCTOR, Name=Values, ...)
    %   calls CONSTRUCTOR(Name=value, ...) for every combination of the given
    %   values and returns the unfitted steps in a 1-by-M cell. Use it to fill
    %   a stage of screenPLS, e.g. all Savitzky-Golay windows and derivative
    %   orders; add [] to the stage to also try "no step":
    %       [{[]}, stepGrid(@patworks.preprocessing.SavGol, Window=5:2:25, PolyOrder=2, Derivative=[1 2])]
    %   For gridSearch settings structs use parameterGrid instead.
    %
    %   Inputs:
    %       CONSTRUCTOR - handle to a step class or factory, e.g.
    %                     @patworks.preprocessing.SavGol
    %       Name=Values - option name and a vector or cell vector of values; a
    %                     scalar is used as is
    %
    %   Options:
    %       Filter - @(p) returning true to keep a combination, where p is a struct
    %                of its settings (default: keep all)
    %
    %   Notes:
    %       Combinations that the constructor rejects are dropped silently, as
    %       are combinations with Derivative > PolyOrder; check numel(STEPS). The
    %       first option varies fastest.
    %       A Savitzky-Golay step is also dropped when the grid holds the same
    %       step with PolyOrder one lower and PolyOrder - 1 - Derivative is
    %       even: the two filters are identical (e.g. PolyOrder 2 and 3 for
    %       smoothing or the second derivative, 1 and 2 for the first), so a
    %       screen would fit every pipeline twice. PaddingMode="interp" steps
    %       differ at the ends and are kept.
    %
    %   Example:
    %       sg = @patworks.preprocessing.SavGol;
    %       steps = patworks.modelSelection.stepGrid(sg, Window=[7 11 15], PolyOrder=2, Derivative=[1 2 3]);
    %       fprintf("%d Savitzky-Golay steps (Derivative 3 > PolyOrder 2 dropped)\n", numel(steps));
    %       % PolyOrder 3 duplicates PolyOrder 2 for the second derivative:
    %       steps = patworks.modelSelection.stepGrid(sg, Window=11, PolyOrder=2:3, Derivative=2);
    %       numel(steps)   % 1
    %
    %   See also screenPLS, intervalSteps, parameterGrid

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
    steps = dropEquivalentSavGol(steps);
end

function steps = dropEquivalentSavGol(steps)
    % Savitzky-Golay filters of degree P and P + 1 coincide when P - D is
    % even (the extra odd/even moment of the symmetric window is orthogonal
    % to the D-th derivative weight). Drop the higher degree when both are
    % in the grid; "interp" padding fits the ends separately and differs.
    isSG = cellfun(@(step) isa(step, 'patworks.preprocessing.SavGol'), steps);
    if nnz(isSG) < 2
        return
    end
    index = find(isSG);
    sg = steps(index);
    window = cellfun(@(step) step.Window, sg);
    order = cellfun(@(step) step.PolyOrder, sg);
    deriv = cellfun(@(step) step.Derivative, sg);
    padding = cellfun(@(step) string(step.PaddingMode), sg);
    dimension = cellfun(@(step) step.Dimension, sg);
    drop = false(size(sg));
    for k = 1:numel(sg)
        lower = order(k) - 1;
        if padding(k) == "interp" || lower < deriv(k) || mod(lower - deriv(k), 2) ~= 0
            continue
        end
        drop(k) = any(window == window(k) & order == lower & deriv == deriv(k) & ...
            padding == padding(k) & dimension == dimension(k));
    end
    steps(index(drop)) = [];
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
