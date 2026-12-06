function mustBeResponse(value)
    %mustBeResponse - Validate a response given by position or by name
    %   mustBeResponse(R) accepts a positive integer scalar (the response
    %   column) or a text scalar (a response name of the data). Convert with
    %   responseIndex.
    %
    %   See also responseIndex
    isIndex = isnumeric(value) && isscalar(value) && isreal(value) && ...
        isfinite(value) && value >= 1 && fix(value) == value;
    isName = (isstring(value) && isscalar(value) && ~ismissing(value)) || ...
        (ischar(value) && isrow(value));
    if ~(isIndex || isName)
        error('patworks:plot:Response', ...
            'Response must be a positive integer (column) or a response name.');
    end
end
