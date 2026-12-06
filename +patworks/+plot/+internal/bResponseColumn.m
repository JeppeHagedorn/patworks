function [column, k] = bResponseColumn(values, d, response, names, what)
    %bResponseColumn - The column of a multi-response result that holds response R of D
    %   [C,K] = bResponseColumn(V,D,R,NAMES,WHAT) returns column K of V, the
    %   one that holds response R of the SpectralData D:
    %     - when NAMES has one name per column of V (table variable names,
    %       a model's ResponseNames) and D has response R, the column whose
    %       name matches D.ResponseNames(R) (case-insensitive);
    %     - otherwise column R, by position.
    %   A V with fewer columns than R, or names without a match, errors with
    %   patworks:plot:ResponseMismatch: different responses are never
    %   compared silently. WHAT names V in the message (default "The model").
    arguments
        values
        d (1,1) patworks.SpectralData
        response (1,1) double {mustBeInteger, mustBePositive}
        names string = strings(1, 0)
        what (1,1) string = "The model"
    end
    q = size(values, 2);
    wanted = "response " + response;
    if d.NumResponses >= response
        wanted = wanted + " (" + d.ResponseNames(response) + ")";
    end
    if q == 0
        error('patworks:plot:ResponseMismatch', '%s returned no predictions.', what);
    end
    names = reshape(names, 1, []);
    if numel(names) == q && d.NumResponses >= response
        k = find(lower(strip(names)) == lower(strip(d.ResponseNames(response))), 1);
        if isempty(k)
            error('patworks:plot:ResponseMismatch', ...
                '%s predicts %s but not %s of the data.', what, strjoin(names, ", "), wanted);
        end
    elseif response <= q
        k = response;
    else
        error('patworks:plot:ResponseMismatch', ['%s predicts %d response(s), so it cannot be ' ...
            'compared with %s without knowing which response it predicts. Plot data whose ' ...
            'responses are the ones the model was fitted on, in the same order, or pass the ' ...
            'predictions as a table whose variable names are the response names.'], what, q, wanted);
    end
    column = values(:, k);
end
