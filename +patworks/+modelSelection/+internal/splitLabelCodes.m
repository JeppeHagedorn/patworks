function codes = splitLabelCodes(value,count,name,id)
    %splitLabelCodes - Encode stable nonmissing row identifiers or strata
    if nargin<4, id='patworks:modelSelection:InvalidSplitSettings'; end
    if isempty(value)
        codes = [];
        return
    end
    validType = isnumeric(value) || islogical(value) || isstring(value) || ...
        iscellstr(value) || iscategorical(value);
    if ~validType || ~isvector(value) || numel(value)~=count
        error(id, ...
            '%s must contain one numeric or text label per sample.',name);
    end
    if isnumeric(value)
        if ~isreal(value) || any(~isfinite(value),'all')
            error(id, ...
                '%s labels must be real and finite.',name);
        end
    elseif ((isstring(value) || iscellstr(value)) && ...
            any(ismissing(string(value)) | strlength(strtrim(string(value)))==0,'all')) || ...
            (iscategorical(value) && any(isundefined(value),'all'))
        error(id, ...
            '%s labels must not be missing or undefined.',name);
    end
    [~,~,codes] = unique(value(:),'stable');
end
