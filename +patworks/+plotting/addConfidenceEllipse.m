function [handle,geometry] = addConfidenceEllipse(ax,x,y,options)
    %addConfidenceEllipse - Draw a sample covariance confidence ellipse
    %   H = addConfidenceEllipse(AX,X,Y) draws a 95 percent ellipse from
    %   the unbiased two-variable sample covariance. Three points are needed.
    %
    %   [H,G] = addConfidenceEllipse(...,Confidence=P) selects probability P.
    %   NStd=S overrides that probability with S standard deviations.
    %   G contains Center, Width, Height, Angle, and Covariance.
    %
    %   FaceColor, EdgeColor, Alpha, LineWidth, LineStyle, and Label control
    %   the native graphics patch. The exact geometry is stored in UserData.
    %
    %   See also ScoresPlot
    arguments
        ax
        x {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
        y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
        options.Confidence (1,1) {mustBeNumeric,mustBeReal} = 0.95
        options.NStd = []
        options.FaceColor = 'none'
        options.EdgeColor = []
        options.Alpha (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative} = 1
        options.LineWidth (1,1) {mustBeNumeric,mustBePositive} = 1
        options.LineStyle {mustBeTextScalar} = '-'
        options.Label {mustBeTextScalar} = ''
    end
    if numel(x)~=numel(y) || numel(x)<3
        error('patworks:plotting:InvalidEllipse','Ellipse requires at least three paired coordinates.');
    end
    covariance = cov(double([x(:) y(:)]));
    [vectors,diagonal] = eig(covariance);
    [values,order] = sort(diag(diagonal),'descend');
    vectors = vectors(:,order);
    scale = options.NStd;
    if isempty(scale)
        scale = sqrt(-2*log(1-options.Confidence));
    end
    geometry = struct('Center',[mean(x) mean(y)], ...
        'Width',2*scale*sqrt(values(1)),'Height',2*scale*sqrt(values(2)), ...
        'Angle',atan2d(vectors(2,1),vectors(1,1)), ...
        'Covariance',covariance);
    angles = linspace(0,2*pi,257);
    coordinates = vectors*diag(scale*sqrt(values))*[cos(angles);sin(angles)];
    edge = options.EdgeColor;
    if isempty(edge)
        edge = ax.ColorOrder(mod(ax.ColorOrderIndex-1,size(ax.ColorOrder,1))+1,:);
    end
    handle = patch(ax,'XData',coordinates(1,:)+geometry.Center(1), ...
        'YData',coordinates(2,:)+geometry.Center(2), ...
        'FaceColor',patworks.plotting.internal.colorRgb(options.FaceColor), ...
        'EdgeColor',patworks.plotting.internal.colorRgb(edge), ...
        'FaceAlpha',options.Alpha,'EdgeAlpha',options.Alpha, ...
        'LineWidth',options.LineWidth,'LineStyle',options.LineStyle, ...
        'DisplayName',options.Label,'UserData',geometry, ...
        'Tag','PATworksConfidenceEllipse');
    if strlength(string(options.Label))==0
        handle.Annotation.LegendInformation.IconDisplayStyle = 'off';
    end
    handle.HitTest = 'off';
    handle.PickableParts = 'none';
end
