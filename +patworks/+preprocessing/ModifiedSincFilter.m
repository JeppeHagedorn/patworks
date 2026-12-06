classdef ModifiedSincFilter < patworks.Transformer
    %ModifiedSincFilter - Smooth spectra with a modified sinc kernel
    %   OBJ = patworks.preprocessing.ModifiedSincFilter(Window=W, N=K) convolves
    %   each spectrum with a windowed sinc kernel (Schmid, Rath and Diebold
    %   2022, ACS Meas. Sci. Au). Compared with SavGol of similar resolution it
    %   suppresses more high-frequency noise and has fewer artefacts. Use it to
    %   smooth; for derivatives use SavGol or NorrisWilliamsDerivative.
    %
    %   Options:
    %       Window         - odd kernel width in variables (default 21)
    %       N              - even kernel order >= 2, like the polynomial degree of
    %                        SavGol (default 6); higher keeps narrower peaks
    %       Alpha          - width parameter of the Gaussian-like window (default 4)
    %       UseCorrections - apply the published passband corrections for N = 6,
    %                        8 and 10 (default true)
    %       PaddingMode    - how the ends are extended: "interp" (default; linear
    %                        extrapolation from the end slope), "nearest",
    %                        "mirror", "constant" (zeros) or "wrap"
    %       Dimension      - 2 (default) smooths along each spectrum; 1 smooths
    %                        each variable across samples
    %
    %   Properties:
    %       Kernel - the normalized smoothing kernel
    %
    %   Notes:
    %       Axis (option and property) is a deprecated alias of Dimension.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.ModifiedSincFilter(Window=15), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also SavGol, WhittakerFilter, MeanFilter

    properties (SetAccess = private)
        Window = 21
        N = 6
        Alpha = 4
        UseCorrections = true
        PaddingMode = "interp"
        Dimension = 2
        Kernel = []
    end

    methods
        function obj = ModifiedSincFilter(options)
            arguments
                options.Window (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.Window, 3)} = 21
                options.N (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.N, 2)} = 6
                options.Alpha (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 4
                options.UseCorrections (1,1) {mustBeA(options.UseCorrections, 'logical')} = true
                options.PaddingMode {mustBeTextScalar, mustBeMember(options.PaddingMode, ["interp", "nearest", "mirror", "constant", "wrap"])} = "interp"
                options.Dimension (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeMember(options.Dimension, [1 2])} = 2
                options.Axis (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeMember(options.Axis, [1 2])}   % deprecated alias of Dimension
            end
            options = patworks.internal.deprecatedOption(options, "Axis", "Dimension", "patworks.preprocessing.ModifiedSincFilter", 2);
            if mod(options.Window, 2) == 0
                error('patworks:preprocessing:InvalidWindowLength', ...
                    'Window must be odd for ModifiedSincFilter.');
            end
            if mod(options.N, 2) ~= 0
                error('patworks:preprocessing:InvalidSincOrder', 'N must be an even integer.');
            end
            obj.Window = double(options.Window);
            obj.N = double(options.N);
            obj.Alpha = double(options.Alpha);
            obj.UseCorrections = options.UseCorrections;
            obj.PaddingMode = string(options.PaddingMode);
            obj.Dimension = double(options.Dimension);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, ~)
            halfWindow = (obj.Window - 1) / 2;
            x = (-halfWindow:halfWindow) / (halfWindow + 1);
            argument = 0.5 * (obj.N + 4) * x;
            core = ones(size(argument));
            nonzero = argument ~= 0;
            core(nonzero) = sin(pi * argument(nonzero)) ./ (pi * argument(nonzero));

            e1 = exp(-obj.Alpha);
            e4 = exp(-4 * obj.Alpha);
            e9 = exp(-9 * obj.Alpha);
            constraints = [1, 2 * e4, 1; ...
                e1, e1 + e9, 1; ...
                -2 * obj.Alpha * e1, 2 * obj.Alpha * (e1 - 3 * e9), 0];
            coefficients = constraints \ [1; 0; 0];
            window = coefficients(1) * exp(-obj.Alpha * x.^2) ...
                + coefficients(2) * (exp(-obj.Alpha * (x - 2).^2) + exp(-obj.Alpha * (x + 2).^2)) ...
                + coefficients(3);

            kernel = core .* window;
            if obj.UseCorrections && any(obj.N == [6, 8, 10]) && halfWindow >= obj.N / 2 + 2
                table = correctionTable(obj.N);
                kappas = table(:, 1) + table(:, 2) ./ (table(:, 3) - halfWindow).^3;
                nu = 2 - mod(obj.N / 2, 2);
                for index = 1:numel(kappas)
                    kernel = kernel + kappas(index) * window .* x .* sin((2 * (index - 1) + nu) * pi * x);
                end
            end
            kernel = 0.5 * (kernel + fliplr(kernel));
            normalization = sum(kernel);
            if ~isfinite(normalization) || abs(normalization) < 1e-15
                error('patworks:preprocessing:KernelNormalization', ...
                    'Kernel normalization failed; try different parameters.');
            end
            obj.Kernel = kernel / normalization;
        end

        function Y = transformCore(obj, X)
            if obj.Dimension == 1
                X = X.';
            end
            halfWindow = (obj.Window - 1) / 2;
            padded = patworks.preprocessing.internal.padRows(X, halfWindow, halfWindow, obj.PaddingMode);
            Y = conv2(padded, obj.Kernel, 'valid');
            if obj.Dimension == 1
                Y = Y.';
            end
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Axis % deprecated: use Dimension
    end

    methods
        function value = get.Axis(obj)
            value = obj.Dimension;
        end

        function obj = set.Axis(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Dimension = value;
        end
    end
end

function table = correctionTable(order)
    %correctionTable - Return the pinned upstream passband correction table
    switch order
        case 6
            table = [0.00172, 0.02437, 1.64375];
        case 8
            table = [0.00440, 0.08821, 2.35938; 0.00615, 0.02472, 3.63594];
        case 10
            table = [0.00118, 0.04219, 2.74688; 0.00367, 0.12780, 2.77031];
    end
end
