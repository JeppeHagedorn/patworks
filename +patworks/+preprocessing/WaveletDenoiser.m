classdef WaveletDenoiser < patworks.Transformer
    %WaveletDenoiser - Remove noise by thresholding wavelet coefficients
    %   OBJ = patworks.preprocessing.WaveletDenoiser(Wavelet="sym8") takes the
    %   discrete wavelet transform of each spectrum, shrinks the detail
    %   coefficients towards zero with a threshold set from the noise level,
    %   and transforms back (Donoho and Johnstone 1994, 1995). Peaks of very
    %   different widths survive because each scale gets its own coefficients.
    %   Use it when spectra mix sharp and broad features and a single
    %   smoothing width (SavGol, Whittaker) blurs one or the other. Needs no
    %   Wavelet Toolbox.
    %
    %   Options:
    %       Wavelet       - "sym8" (default), "sym2".."sym8", "db1".."db8" or
    %                       "haar" (Daubechies wavelets and symlets)
    %       Level         - decomposition levels (default 0 = the largest
    %                       useful, floor(log2(p/(L-1))) for filter length L)
    %       Threshold     - "sure" (default; Stein's unbiased risk estimate per
    %                       level, SureShrink, with the universal threshold on
    %                       sparse levels) or "visu" (universal threshold
    %                       sigma*sqrt(2*log(p)) everywhere, VisuShrink:
    %                       smoother output, lower peaks)
    %       ThresholdRule - "soft" (default; shrink every coefficient) or "hard"
    %                       (keep or kill)
    %       Extension     - "symmetric" (default; mirror the ends) or "periodic"
    %       NoiseEstimate - "finest" (default; sigma = MAD/0.6745 of the finest
    %                       details, used at every level) or "level" (a sigma
    %                       per level, for noise that depends on scale)
    %
    %   [Z, DETAILS] = denoise(FITTED,X) also returns DETAILS.Sigma (n-by-1
    %   noise estimate) and DETAILS.Thresholds (n-by-levels, in data units).
    %
    %   Notes:
    %       Learns nothing at fit (it checks the length and level). The
    %       transform is orthogonal, so with zero thresholds it returns the
    %       spectra unchanged up to round-off. Donoho DL, Johnstone IM (1994),
    %       Biometrika 81:425-455; (1995), J. Am. Stat. Assoc. 90:1200-1224.
    %
    %   Example:
    %       x = linspace(0, 1, 512);
    %       clean = exp(-((x - 0.3)/0.01).^2) + 0.5*exp(-((x - 0.7)/0.08).^2);
    %       noisy = clean + 0.05*randn(1, 512);
    %       fitted = fit(patworks.preprocessing.WaveletDenoiser(), noisy);
    %       plot(x, noisy, x, transform(fitted, noisy))
    %
    %   See also SavGol, WhittakerFilter, PSplineSmoother, HampelFilter

    properties (SetAccess = private)
        Wavelet = "sym8"
        Level = 0
        Threshold = "sure"
        ThresholdRule = "soft"
        Extension = "symmetric"
        NoiseEstimate = "finest"
        FittedLevel = []
        Filter = []
    end

    methods
        function obj = WaveletDenoiser(options)
            arguments
                options.Wavelet {mustBeTextScalar} = "sym8"
                options.Level (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative} = 0
                options.Threshold {mustBeTextScalar, mustBeMember(options.Threshold, ["visu", "sure"])} = "sure"
                options.ThresholdRule {mustBeTextScalar, mustBeMember(options.ThresholdRule, ["soft", "hard"])} = "soft"
                options.Extension {mustBeTextScalar, mustBeMember(options.Extension, ["symmetric", "periodic"])} = "symmetric"
                options.NoiseEstimate {mustBeTextScalar, mustBeMember(options.NoiseEstimate, ["finest", "level"])} = "finest"
            end
            obj.Wavelet = lower(string(options.Wavelet));
            obj.Filter = patworks.preprocessing.internal.waveletFilter(obj.Wavelet);
            obj.Level = double(options.Level);
            obj.Threshold = string(options.Threshold);
            obj.ThresholdRule = string(options.ThresholdRule);
            obj.Extension = string(options.Extension);
            obj.NoiseEstimate = string(options.NoiseEstimate);
        end

        function [Z, details] = denoise(obj, X)
            %denoise - Denoised spectra with the noise level and thresholds used
            X = obj.validateTransformInput(X);
            [Z, details] = obj.denoiseRows(X);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            if nFeatures < 2
                error('patworks:preprocessing:TooFewFeatures', ...
                    'Wavelet denoising needs at least two variables.');
            end
            maxLevel = floor(log2(nFeatures));
            if obj.Level == 0
                obj.FittedLevel = max(1, floor(log2(nFeatures / (numel(obj.Filter) - 1))));
            elseif obj.Level > maxLevel
                error('patworks:preprocessing:InvalidLevel', ...
                    'Level must be at most floor(log2(p)) = %d for %d variables.', maxLevel, nFeatures);
            else
                obj.FittedLevel = obj.Level;
            end
        end

        function Z = transformCore(obj, X)
            Z = obj.denoiseRows(X);
        end
    end

    methods (Access = private)
        function [Z, details] = denoiseRows(obj, X)
            nFeatures = size(X, 2);
            coeffs = patworks.preprocessing.internal.waveletDecompose( ...
                X, obj.Filter, obj.FittedLevel, obj.Extension);
            levels = numel(coeffs.Details);
            nRows = size(X, 1);
            finestSigma = madSigma(coeffs.Details{1});
            thresholds = zeros(nRows, levels);
            for level = 1:levels
                detail = coeffs.Details{level};
                if obj.NoiseEstimate == "level"
                    sigma = madSigma(detail);
                else
                    sigma = finestSigma;
                end
                if obj.Threshold == "visu"
                    t = sigma * sqrt(2 * log(nFeatures));
                else
                    t = sigma .* sureThreshold(detail ./ sigma);
                    t(sigma == 0) = 0;
                end
                thresholds(:, level) = t;
                if obj.ThresholdRule == "soft"
                    detail = sign(detail) .* max(abs(detail) - t, 0);
                else
                    detail(abs(detail) <= t) = 0;
                end
                coeffs.Details{level} = detail;
            end
            Z = patworks.preprocessing.internal.waveletReconstruct(coeffs);
            if nargout > 1
                details = struct('Sigma', finestSigma, 'Thresholds', thresholds);
            end
        end
    end
end

function sigma = madSigma(detail)
    % Median absolute deviation from zero of the detail coefficients,
    % scaled to the standard deviation of Gaussian noise (Donoho 1995).
    sigma = median(abs(detail), 2) / 0.6744897501960817;
end

function t = sureThreshold(x)
    % SureShrink threshold for coefficients x (rows) with unit noise; the
    % hybrid rule uses the universal threshold when a level is sparse.
    n = size(x, 2);
    squares = sort(x.^2, 2);
    k = 1:n;
    risk = (n - 2*k + cumsum(squares, 2) + (n - k) .* squares) / n;
    [~, best] = min(risk, [], 2);
    t = sqrt(squares(sub2ind(size(squares), (1:size(x, 1)).', best)));
    universal = sqrt(2 * log(n));
    t = min(t, universal);
    energy = (sum(x.^2, 2) - n) / n;
    isSparse = energy < log2(n)^1.5 / sqrt(n);
    t(isSparse) = universal;
    t(~isfinite(t)) = 0;
end
