function d = withResponseUnits(d, response, units)
    %withResponseUnits - The same SpectralData with the units of one response set
    %   D = withResponseUnits(D,R,UNITS) sets ResponseUnits(R) to UNITS so
    %   that plots and tables label the response with them.
    if isempty(d) || d.NumResponses < response
        return
    end
    allUnits = d.ResponseUnits;
    allUnits(response) = units;
    d = patworks.SpectralData(d.X, Axis=d.Axis, AxisName=d.AxisName, AxisUnits=d.AxisUnits, ...
        Y=d.Y, ResponseNames=d.ResponseNames, ResponseUnits=allUnits, Samples=d.Samples, ...
        Name=d.Name, Info=d.Info, Provenance=d.Provenance);
end
