function data = syntheticSpectra(count, width)
    %syntheticSpectra - Generated NIR-like spectra for the dense gallery states
    %   DATA = appGallery.syntheticSpectra(COUNT, WIDTH) returns the
    %   spectra of benchmarkPreprocessingApp: overlapping bands with
    %   multiplicative scatter, offset, slope and noise (seeded).
    %
    %   See also appGalleryStates
    stream = RandStream('mt19937ar', 'Seed', 2718);
    axisValues = linspace(1000, 2500, width);
    centres = [1150; 1210; 1450; 1690; 1730; 1940; 2100; 2310];
    widths = [30; 45; 60; 25; 35; 50; 70; 40];
    pure = exp(-((axisValues - centres) ./ widths) .^ 2);
    amounts = 0.2 + rand(stream, count, numel(centres));
    scatter = 1 + 0.15 * randn(stream, count, 1);
    offset = 0.1 * randn(stream, count, 1);
    slope = 0.05 * randn(stream, count, 1) .* linspace(-1, 1, width);
    X = scatter .* (amounts * pure) + offset + slope + 0.002 * randn(stream, count, width);
    data = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
        Y=amounts(:, 3), ResponseNames="analyte", Name="synthetic NIR");
end
