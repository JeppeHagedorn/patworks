function [handle,geometry] = addConfidenceEllipse(ax,x,y,options)
    %addConfidenceEllipse - Draw a confidence ellipse around 2-D points
    %   [H, G] = patworks.plotting.addConfidenceEllipse(AX, X, Y) draws the
    %   95 % ellipse of the sample covariance of the points (X, Y) on axes AX
    %   and returns the patch and its geometry. Lower-level helper used by
    %   ScoresPlot.
    %
    %   This is the normal-theory data ellipse: its radius is the chi-square
    %   quantile sqrt(-2*log(1 - Confidence)) in units of the sample
    %   covariance, so it holds 95 % of a bivariate normal distribution with
    %   exactly that mean and covariance. It makes no allowance for the mean
    %   and covariance being estimated. The Hotelling T2 limit for a new
    %   sample, 2(n^2-1)/(n(n-2))*F^-1(Confidence; 2, n-2), is what
    %   patworks.plot.scores (Ellipse=true) and the model inspectors draw; it
    %   is wider (15 % in radius for 20 samples, 3 % for 100). Use those for
    %   outlier judgements on model scores.
    %
    %   Inputs:
    %       AX   - axes
    %       X, Y - coordinates (at least three points)
    %
    %   Options:
    %       Confidence - probability (default 0.95)
    %       NStd       - number of standard deviations instead of Confidence
    %       FaceColor ('none'), EdgeColor, Alpha (1), LineWidth (1),
    %       LineStyle ('-'), Label ('') - patch appearance
    %
    %   Result:
    %       H - patch handle (geometry also in H.UserData)
    %       G - Center, Width, Height, Angle, Covariance
    %
    %   Example:
    %       [fig, ax] = patworks.plotting.setupFigure(Visible="off");
    %       x = randn(50, 1); y = 0.5*x + 0.3*randn(50, 1);
    %       scatter(ax, x, y);
    %       [~, g] = patworks.plotting.addConfidenceEllipse(ax, x, y, Confidence=0.99);
    %       disp(g.Angle)
    %       close(fig);
    %
    %   See also ScoresPlot, patworks.plot.scores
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
