function limits = calculateYLimForXLim(x,y,xLimits,options)
    %calculateYLimForXLim - Find data limits inside a horizontal interval
    %   LIMITS = calculateYLimForXLim(X,Y,[LOW HIGH]) accepts a spectrum,
    %   spectra in rows, or component loadings in columns. Columns take
    %   priority when both dimensions match X, following Python.
    %
    %   LIMITS = calculateYLimForXLim(...,Margin=F) adds F times the range.
    %   A constant range receives 0.1 padding; no matching X returns [0 1].
    %
    %   See also SpectraPlot, LoadingsPlot
    arguments
        x {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector,mustBeNonempty}
        y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        xLimits (1,2) {mustBeNumeric,mustBeReal,mustBeFinite}
        options.Margin (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = 0.05
    end
    mask = x>=xLimits(1) & x<=xLimits(2);
    if ~any(mask)
        limits = [0 1];
        return
    end
    if isvector(y) && numel(y)==numel(x)
        values = y(mask);
    elseif size(y,2)==numel(x)
        values = y(:,mask);
    elseif size(y,1)==numel(x)
        values = y(mask,:);
    else
        error('patworks:plotting:InvalidDimensions','One Y dimension must match X.');
    end
    limits = [min(values(:)) max(values(:))];
    padding = diff(limits)*options.Margin;
    if diff(limits)<=0
        padding = 0.1;
    end
    limits = limits+[-padding padding];
end
