function h = correlation(data, options)
    %correlation - Plot the correlation of each variable with a response
    %   H = patworks.plot.correlation(D) answers "where along the spectrum
    %   does the response correlate with the signal?". It draws Pearson's r
    %   between every column of D.X and the response D.Y(:,1) against the
    %   spectral axis, with a grey zero line. Samples without a reference
    %   value (NaN) are left out; a missing value in one variable leaves
    %   that sample out of that variable only (pairwise-complete r).
    %   Constant variables, and variables with fewer than three complete
    %   samples, give r = NaN.
    %
    %   H = patworks.plot.correlation(X,Axis=AXIS,Y=Y) accepts plain arrays.
    %
    %   Options:
    %       Response - response index or name (default 1)
    %       Exclude  - N-by-2 axis ranges to shade (coral)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per variable (Variable, Axis, r, N: the samples
    %   used for that variable); H.Info holds N (samples with a reference
    %   value), MaxAbsR and its axis position AxisAtMaxAbsR.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       patworks.plot.correlation(d.role("calibration"), Exclude=[1720 1898]);
    %
    %   See also patworks.plot.spectra, patworks.plot.coefficients
    arguments
        data
        options.Axis = []
        options.Y = []
        options.Response = 1
        options.Exclude (:,2) double = zeros(0, 2)
        options.Title (1,1) string = "Correlation with the response"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data, options.Axis);
    if ~isempty(options.Y)
        d = patworks.SpectralData(d.X, Axis=d.Axis, AxisName=d.AxisName, ...
            AxisUnits=d.AxisUnits, Y=options.Y, Samples=d.Samples, Name=d.Name);
    end
    r = responseIndex(d, options.Response);

    y = d.Y(:, r);
    keep = isfinite(y);
    n = nnz(keep);
    if n < 3
        error('patworks:plot:TooFewSamples', ...
            'Correlation needs at least three samples with a reference value.');
    end
    X = d.X(keep, :);
    y = y(keep);
    % Pairwise-complete correlation: each variable uses its own finite rows.
    complete = isfinite(X);
    counts = sum(complete, 1);
    X(~complete) = 0;
    Y = repmat(y, 1, size(X, 2));
    Y(~complete) = 0;
    meanX = sum(X, 1) ./ max(counts, 1);
    meanY = sum(Y, 1) ./ max(counts, 1);
    Xc = (X - meanX) .* complete;
    Yc = (Y - meanY) .* complete;
    spread = sqrt(sum(Xc.^2, 1));
    rho = sum(Xc .* Yc, 1) ./ (spread .* sqrt(sum(Yc.^2, 1)));
    flat = spread <= 1e-12 * sqrt(counts) .* max(abs(X), [], 1) | counts < 3;
    rho(flat) = NaN;
    rho(rho > 1) = 1;            % rounding guard; NaN stays NaN
    rho(rho < -1) = -1;

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.Excluded = patworks.plot.internal.shadeRegions(ax, options.Exclude);
    graphics.ZeroLine = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'LineWidth', 1.0, ...
        'HandleVisibility', 'off');
    color = patworks.plot.internal.roleStyle("calibration", 1);
    graphics.Line = plot(ax, d.Axis, rho, '-', 'Color', color, 'LineWidth', S.LineWidth);
    patworks.plotting.internal.attachDataTips(graphics.Line, {}, ...
        XLabel=d.axisLabel(), YLabel="r");
    ax.XLimitMethod = 'tight';
    ylim(ax, [-1.05 1.05]);
    graphics.Legend = [];

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = d.ResponseNames(r) + "  ·  " + patworks.plot.internal.describeData(d);
        if n < d.NumSamples
            subtitleText = subtitleText + sprintf("  ·  %d with reference", n);
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, d.axisLabel(), ...
        "Correlation r with " + d.ResponseNames(r));

    data = table((1:d.NumVariables).', d.Axis.', rho.', counts.', ...
        'VariableNames', {'Variable', 'Axis', 'r', 'N'});
    [best, at] = max(abs(rho));
    info = struct('Response', r, 'ResponseName', d.ResponseNames(r), 'N', n, ...
        'MaxAbsR', best, 'AxisAtMaxAbsR', d.Axis(at), 'Exclude', options.Exclude);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function r = responseIndex(d, response)
    if d.NumResponses == 0
        error('patworks:plot:NoReference', 'The data have no response values (Y).');
    end
    if isnumeric(response) && isscalar(response)
        r = double(response);
        if r < 1 || r > d.NumResponses || r ~= round(r)
            error('patworks:plot:Response', 'Response must be in 1..%d.', d.NumResponses);
        end
    else
        r = find(lower(d.ResponseNames) == lower(string(response)), 1);
        if isempty(r)
            error('patworks:plot:Response', 'No response named "%s" (have: %s).', ...
                string(response), strjoin(d.ResponseNames, ", "));
        end
    end
end
