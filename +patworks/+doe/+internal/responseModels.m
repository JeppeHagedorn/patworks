function fitted = responseModels(models, confidence)
    %responseModels - Check one or several fitted models and prepare predictions
    %   FITTED = responseModels(MODELS, CONFIDENCE) accepts one
    %   ResponseSurfaceModel or a cell array of them that describe the same
    %   factors. Their responses are numbered one after the other: first those
    %   of the first model, then those of the second, and so on.
    %
    %   FITTED is a scalar struct for predictResponses:
    %       Schema       - the factors
    %       Models       - the models as a row cell array
    %       NumResponses - number of responses of all models together
    %       Confidence   - confidence level of the range of a new run
    %       HasRange     - 1-by-responses logical: false where the model has no
    %                      runs left to estimate its scatter, so that no range
    %                      of a new run is defined
    %       Magnitude    - 1-by-responses, the sum of the absolute coefficients.
    %                      On the coded scale no term is larger than 1, so no
    %                      prediction is larger than this. Rounding errors are
    %                      judged against it
    %       Tolerance    - 1e-12*Magnitude
    %       Parts        - 1-by-models struct with what predictResponses needs
    %
    %   Errors: patworks:doe:InvalidModels for anything else than such models,
    %   patworks:doe:SchemaMismatch when they do not describe the same factors.
    %
    %   See also predictResponses, patworks.doe.ResponseSurfaceModel
    isModel = @(model) isa(model, 'patworks.doe.ResponseSurfaceModel') && isscalar(model);
    if isModel(models)
        list = {models};
    elseif iscell(models) && ~isempty(models) && all(cellfun(isModel, models), 'all')
        list = reshape(models, 1, []);
    else
        error('patworks:doe:InvalidModels', ...
            ['Supply a fitted ResponseSurfaceModel (see fitResponseSurface) or a nonempty ' ...
            'cell array of them.']);
    end
    schema = list{1}.Schema;
    for k = 2:numel(list)
        if ~isequaln(factorsOf(schema), factorsOf(list{k}.Schema))
            error('patworks:doe:SchemaMismatch', ...
                ['Model %d does not have the same factors as model 1. Names, types, bounds, ' ...
                'levels and mixture groups must all agree.'], k);
        end
    end
    alpha = 0.05;                                 % as in ResponseSurfaceModel.predict
    if confidence ~= 0.95, alpha = 1 - double(confidence); end

    parts = cell(1, numel(list));
    hasRange = cell(1, numel(list));
    magnitude = cell(1, numel(list));
    for k = 1:numel(list)
        model = list{k};
        numResponses = size(model.Coefficients, 2);
        part = struct('Model', model, 'NumResponses', numResponses, ...
            'IsMixed', model.ErrorStructure.Type == "mixed", 'Terms', model.Terms, ...
            'Coefficients', model.Coefficients, 'Inverse', [], ...
            'Critical', NaN, 'ResidualVariance', model.ResidualVariance);
        if part.IsMixed
            [~, ~, ~, details] = model.predict(model.Runs(1, :), Interval="prediction");
            hasRange{k} = reshape(details.UncertaintyDefined, 1, []);
        else
            part.Inverse = inverseRFactor(model);
            part.Critical = patworks.doe.internal.tCritical(alpha, model.DFE);
            hasRange{k} = repmat(model.DFE > 0, 1, numResponses);
        end
        parts{k} = part;
        magnitude{k} = sum(abs(model.Coefficients), 1);
    end
    magnitude = [magnitude{:}];
    fitted = struct('Schema', schema, 'Models', {list}, ...
        'NumResponses', numel(magnitude), 'Confidence', double(confidence), ...
        'HasRange', [hasRange{:}], 'Magnitude', magnitude, 'Tolerance', 1e-12*magnitude, ...
        'Parts', [parts{:}]);
end

function value = factorsOf(schema)
    % What two models must share. Units are only labels and may differ.
    value = rmfield(schema.toStruct(), 'Units');
end
