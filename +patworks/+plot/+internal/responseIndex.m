function r = responseIndex(response, d)
    %responseIndex - Column of a response given by position or by name
    %   R = responseIndex(RESPONSE, D) returns RESPONSE when it is a column
    %   number, or the column of D (SpectralData) whose ResponseNames entry
    %   matches the text RESPONSE (case-insensitive). An unknown name errors
    %   with patworks:plot:Response.
    %
    %   See also mustBeResponse
    if isnumeric(response)
        r = double(response);
        return
    end
    name = string(response);
    names = strings(1, 0);
    if isa(d, 'patworks.SpectralData')
        names = reshape(string(d.ResponseNames), 1, []);
    end
    r = find(lower(strip(names)) == lower(strip(name)), 1);
    if isempty(r)
        if isempty(names)
            error('patworks:plot:Response', ...
                'Response "%s" is a name; the data have no response names. Give the column number.', name);
        end
        error('patworks:plot:Response', 'Response "%s" is not one of the data''s responses (%s).', ...
            name, strjoin(names, ", "));
    end
end
