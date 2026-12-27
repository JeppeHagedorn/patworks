function [name, units] = responseText(data, index)
    %responseText - Name and units of a response as they follow "Reference" in an axis label
    %   [NAME, UNITS] = patworks.app.internal.responseText(DATA, INDEX)
    %   returns " original extract (% Plato)" and " (% Plato)" for response
    %   INDEX of the patworks.SpectralData DATA. NAME is "" for the default
    %   name "y" without units and UNITS is "" without units, so
    %   "Reference" + NAME reads well for every dataset.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       "Reference" + patworks.app.internal.responseText(d, 1)
    %
    %   See also patworks.SpectralData, patworks.app.Diagnostics, patworks.app.Workbench

    arguments
        data
        index (1,1) double
    end
    name = "";
    units = "";
    if ~isa(data, 'patworks.SpectralData') || index > data.NumResponses
        return
    end
    label = data.responseLabel(index);
    if label ~= "y"
        name = " " + label;
    end
    if strlength(data.ResponseUnits(index)) > 0
        units = " (" + data.ResponseUnits(index) + ")";
    end
end
