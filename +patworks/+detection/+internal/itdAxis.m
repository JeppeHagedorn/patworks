function [axis,units] = itdAxis(axis,units,bands)
    %itdAxis - Validate optional ordered spectral coordinates and units
    units = strtrim(units);
    if ismissing(units) || xor(isempty(axis),units=="")
        error('patworks:detection:SpectralAxis','Supply XAxis and XAxisUnits together.');
    end
    if isempty(axis)
        axis = [];
        return
    end
    if ~isnumeric(axis) || ~isreal(axis) || ~isvector(axis) || numel(axis)~=bands || ...
            issparse(axis) || any(~isfinite(axis))
        error('patworks:detection:SpectralAxis','XAxis must contain one finite coordinate per band.');
    end
    axis = reshape(double(axis),1,[]);
    if ~(all(diff(axis)>0) || all(diff(axis)<0))
        error('patworks:detection:SpectralAxis','XAxis must be strictly increasing or decreasing.');
    end
end
