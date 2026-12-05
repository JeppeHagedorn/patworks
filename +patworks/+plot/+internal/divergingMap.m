function map = divergingMap(levels)
    %divergingMap - Perceptually uniform orange-white-blue diverging colormap
    %   MAP = divergingMap(N) returns an N-by-3 RGB colormap (default 256)
    %   for signed values centred on zero: negative values dark orange,
    %   zero near-white, positive values dark blue (the sign colours of
    %   the tab10 palette). Both halves are straight lines in CIELAB with
    %   the same end lightness, so equal steps in value give equal
    %   perceived steps in colour and neither sign looks stronger. Coral
    %   (reserved for limits) is not used.
    %
    %   Use it with symmetric colour limits, e.g. clim(ax, [-m m]).
    arguments
        levels (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(levels, 3)} = 256
    end
    % CIELAB anchors (D65): tab10-like dark orange and blue at equal
    % lightness L* = 45.1, through near-white L* = 97.
    negative = [45.1 32.9 55.3];
    middle = [97 0 0];
    positive = [45.1 4.4 -43.4];
    t = linspace(0, 1, levels).';
    lab = zeros(levels, 3);
    low = t <= 0.5;
    s = t(low) / 0.5;
    lab(low, :) = negative + s .* (middle - negative);
    s = (t(~low) - 0.5) / 0.5;
    lab(~low, :) = middle + s .* (positive - middle);
    map = min(max(labToRgb(lab), 0), 1);
end

function rgb = labToRgb(lab)
    % CIELAB (D65) to gamma-encoded sRGB.
    white = [0.95047 1 1.08883];
    fy = (lab(:, 1) + 16) / 116;
    fx = fy + lab(:, 2) / 500;
    fz = fy - lab(:, 3) / 200;
    xyz = [finv(fx), finv(fy), finv(fz)] .* white;
    toRgb = [3.2404542 -1.5371385 -0.4985314; ...
        -0.9692660 1.8760108 0.0415560; ...
        0.0556434 -0.2040259 1.0572252];
    linear = xyz * toRgb.';
    rgb = 12.92 * linear;
    high = linear > 0.0031308;
    rgb(high) = 1.055 * linear(high).^(1/2.4) - 0.055;
end

function t = finv(f)
    delta = 6/29;
    t = f.^3;
    small = f <= delta;
    t(small) = 3 * delta^2 * (f(small) - 4/29);
end
