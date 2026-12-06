function data = conformanceData(n, p, options)
    %conformanceData - Tiny seeded spectra, responses, labels and a 3-way array
    %   DATA = testSupport.conformanceData() returns 24-by-40 synthetic spectra
    %   for ConformanceTest. DATA = testSupport.conformanceData(N,P) changes
    %   the size. Fields:
    %
    %       X      - N-by-P positive spectra: three Gaussian bands mixed by
    %                random concentrations, a small offset and noise
    %       y      - N-by-1 response (the first concentration)
    %       labels - N-by-1 categorical, classes "A","B","C" by response
    %                tertile (balanced, separable along the first band)
    %       Axis   - 1-by-P axis 1:P (the SpectralData default)
    %       Tensor - N-by-8-by-5 trilinear array (three factors) plus noise
    %
    %   DATA = testSupport.conformanceData(...,Seed=S) changes the local
    %   random stream (default 4021). The global stream is never used.
    %
    %   See also ConformanceTest, testSupport.conformanceRecipe
    arguments
        n (1,1) double {mustBeInteger, mustBePositive} = 24
        p (1,1) double {mustBeInteger, mustBePositive} = 40
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative} = 4021
    end
    stream = RandStream('mt19937ar', 'Seed', options.Seed);
    position = linspace(0, 1, p);
    bands = [exp(-((position - 0.25) / 0.10).^2); exp(-((position - 0.60) / 0.15).^2); ...
        exp(-((position - 0.85) / 0.08).^2)];
    concentrations = 0.2 + rand(stream, n, 3);
    X = 0.3 + concentrations * bands + 0.01 * randn(stream, n, p);
    y = concentrations(:, 1);
    [~, sorted] = sort(y);
    tertile = zeros(n, 1);
    tertile(sorted) = 1:n;
    names = ["A"; "B"; "C"];
    classIndex = min(3, 1 + floor(3 * (tertile - 1) / max(n, 1)));
    labels = categorical(names(classIndex), names);

    modeB = [linspace(1, 0.2, 8); exp(-((1:8) - 4).^2 / 4); linspace(0.1, 1, 8)];
    modeC = [linspace(0.5, 1, 5); linspace(1, 0.3, 5); ones(1, 5)];
    tensor = zeros(n, 8, 5);
    for r = 1:3
        tensor = tensor + concentrations(:, r) .* reshape(modeB(r, :), 1, 8) .* ...
            reshape(modeC(r, :), 1, 1, 5);
    end
    tensor = tensor + 0.01 * randn(stream, n, 8, 5);

    data = struct('X', X, 'y', y, 'labels', labels, 'Axis', 1:p, 'Tensor', tensor);
end
