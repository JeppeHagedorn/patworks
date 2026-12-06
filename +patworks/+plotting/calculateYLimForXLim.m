function limits = calculateYLimForXLim(x,y,xLimits,options)
    %calculateYLimForXLim - Y-axis limits that fit the data inside an x range
    %   LIMITS = patworks.plotting.calculateYLimForXLim(X, Y, [LOW HIGH])
    %   returns [ymin ymax] of the curves in Y over the part of the axis X
    %   that lies in [LOW HIGH], with a margin. Use it when zooming a spectral
    %   plot so the y axis follows. Lower-level helper used by SpectraPlot and
    %   LoadingsPlot.
    %
    %   Inputs:
    %       X - axis vector
    %       Y - one spectrum, spectra in rows, or loadings in columns (when
    %           both sizes match X, rows are read as spectra)
    %
    %   Options:
    %       Margin - fraction of the range added on each side (default 0.05);
    %                a flat range gets 0.1, no points in range gives [0 1]
    %
    %   Example:
    %       x = 1100:2:1700; Y = sin(x/50) + (1:3)';
    %       patworks.plotting.calculateYLimForXLim(x, Y, [1200 1300])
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
