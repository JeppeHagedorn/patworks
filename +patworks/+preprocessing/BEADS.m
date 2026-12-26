classdef BEADS < patworks.Transformer
    %BEADS - Remove the baseline and noise together with sparsity (BEADS)
    %   OBJ = patworks.preprocessing.BEADS(Cutoff=FC) splits each spectrum
    %   into a low-pass baseline, a sparse non-negative peak signal with
    %   sparse derivatives, and noise, by minimizing a penalized least-squares
    %   cost with a majorization-minimization algorithm (baseline estimation
    %   and denoising with sparsity, Ning, Selesnick and Duval 2014). It
    %   returns the spectrum minus the baseline, or the denoised peak signal.
    %   Use it for chromatograms and Raman or IR spectra of separated peaks on
    %   a drifting baseline, when you also want noise reduction; AsLS and
    %   SNIPBaseline only remove the baseline.
    %
    %   Options:
    %       Solver        - "original" (default) retains the original
    %                       iteration. "pcg" solves each iteration in signal
    %                       coordinates with a banded preconditioner; a
    %                       solve is accepted when its residual is below 1e-9
    %                       relative or at the rounding level of the system.
    %                       Only pcg supports standalone export; the
    %                       exported code accepts a solve by the same rule.
    %                       See Export in the Notes for spectra in counts.
    %                       Refit and validate the complete pipeline when
    %                       changing solvers.
    %       Cutoff        - cut-off frequency of the baseline's low-pass
    %                       filter, cycles per variable (default 0.006); lower
    %                       = smoother baseline
    %       FilterOrder   - order d of the zero-phase high-pass filter, 1 or 2
    %                       (default 1)
    %       Asymmetry     - ratio r of the penalty on negative to positive
    %                       values of the peak signal (default 6)
    %       Lambdas       - [lambda0 lambda1 lambda2], weights of the sparsity
    %                       of the signal, its first and its second differences
    %                       (default [0.4 4 3.2]); scale with the noise level
    %       MaxIterations - majorization-minimization iterations (default 30)
    %       Padding       - variables mirrored onto each end before the fit
    %                       to soften the edges (default ceil(0.5/Cutoff),
    %                       at most p-1); 0 = none
    %       Output        - "corrected" (default; spectrum minus baseline,
    %                       noise kept) or "denoised" (the sparse peak signal)
    %
    %   [Z, DETAILS] = decompose(FITTED,X) also returns DETAILS.Baseline and
    %   DETAILS.Signal (the denoised peaks), each n-by-p.
    %
    %   Notes:
    %       Learns nothing at fit. The penalties use the smooth
    %       sqrt(v^2 + 1e-6) form, and the banded filter matrices are square
    %       truncations; each iteration solves one sparse banded system per
    %       spectrum (no dense p-by-p matrix). Lambdas are in the units of the
    %       data: scale them with the peak height. Ning X, Selesnick IW, Duval
    %       L (2014), Chemom. Intell. Lab. Syst. 139:156-167.
    %
    %       Export. Rounding decides how closely the exported code can match
    %       MATLAB, and the difference grows with the square of the spectral
    %       values: below 1e-12 for peaks near 1, but, as a fraction of the
    %       largest spectral value, up to about 5e-10 at 2e4 counts, 1e-8 at
    %       4e5 and 2e-8 at 1e6. The solve itself differs as much from a
    %       dense one. The checks of patworks.io.exportBundle (AbsTol and
    %       RelTol, 1e-10 each) then fail although the code is right. For a
    %       model to export, divide the spectra (new ones too) and Lambdas
    %       by one constant that brings the peak height near 1, or set
    %       AbsTol. For a model that ends with BEADS, use 1e-8 times the
    %       largest spectral value up to 2e4 counts and 1e-7 times it from
    %       there to 1e6.
    %
    %   Example:
    %       x = 1:800;
    %       peaks = exp(-((x - 250)/5).^2) + 0.7*exp(-((x - 520)/8).^2);
    %       X = peaks + 0.6 + 0.5*sin(pi*x/800) + 0.01*randn(1, 800);
    %       fitted = fit(patworks.preprocessing.BEADS(Lambdas=[0.04 0.4 0.32]), X);
    %       plot(x, X, x, transform(fitted, X))
    %
    %   See also AsLS, SNIPBaseline, WaveletDenoiser

    properties (SetAccess = private)
        Cutoff = 0.006
        FilterOrder = 1
        Asymmetry = 6
        Lambdas = [0.4 4 3.2]
        MaxIterations = 30
        Padding = []
        Output = "corrected"
        FittedPadding = []
        Solver = "original"
    end

    methods
        function obj = BEADS(options)
            arguments
                options.Solver (1,1) string {mustBeMember(options.Solver,["original","pcg"])} = "original"
                options.Cutoff (1,1) {mustBeNumeric, mustBeReal, mustBePositive, mustBeLessThan(options.Cutoff, 0.5)} = 0.006
                options.FilterOrder (1,1) {mustBeNumeric, mustBeMember(options.FilterOrder, [1 2])} = 1
                options.Asymmetry (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 6
                options.Lambdas (1,3) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = [0.4 4 3.2]
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 30
                options.Padding {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative} = []
                options.Output {mustBeTextScalar, mustBeMember(options.Output, ["corrected", "denoised"])} = "corrected"
            end
            if ~isempty(options.Padding) && ~isscalar(options.Padding)
                error('patworks:preprocessing:InvalidPadding', 'Padding must be a scalar.');
            end
            obj.Solver = options.Solver;
            obj.Cutoff = double(options.Cutoff);
            obj.FilterOrder = double(options.FilterOrder);
            obj.Asymmetry = double(options.Asymmetry);
            obj.Lambdas = double(options.Lambdas);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Padding = double(options.Padding);
            obj.Output = string(options.Output);
        end

        function [Z, details] = decompose(obj, X)
            %decompose - Output spectra with the baselines and denoised signals
            X = obj.validateTransformInput(X);
            [baseline, signal] = obj.separate(X);
            if obj.Output == "denoised"
                Z = signal;
            else
                Z = X - baseline;
            end
            details = struct('Baseline', baseline, 'Signal', signal);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            if nFeatures < 2 * obj.FilterOrder + 3
                error('patworks:preprocessing:TooFewFeatures', ...
                    'BEADS needs at least %d variables.', 2 * obj.FilterOrder + 3);
            end
            if isempty(obj.Padding)
                padding = ceil(0.5 / obj.Cutoff);
            else
                padding = obj.Padding;
            end
            obj.FittedPadding = min(padding, nFeatures - 1);
        end

        function Y = transformCore(obj, X)
            [baseline, signal] = obj.separate(X);
            if obj.Output == "denoised"
                Y = signal;
            else
                Y = X - baseline;
            end
        end
    end

    methods (Access = private)
        function [baseline, signal] = separate(obj, X)
            pad = obj.FittedPadding;
            nFeatures = size(X, 2);
            extended = [X(:, pad+1:-1:2), X, X(:, end-1:-1:end-pad)];
            n = size(extended, 2);
            if obj.Solver=="pcg"
                [baseline,signal] = patworks.preprocessing.internal.beadsPCG(extended,obj);
                return
            end
            [A, B] = highPassMatrices(obj.FilterOrder, obj.Cutoff, n);
            e = ones(n, 1);
            D1 = spdiags([-e e], [0 1], n - 1, n);
            D2 = spdiags([e -2*e e], 0:2, n - 2, n);
            D = [D1; D2];
            BTB = B.' * B;
            lambda0 = obj.Lambdas(1);
            weights = [obj.Lambdas(2) * ones(n - 1, 1); obj.Lambdas(3) * ones(n - 2, 1)];
            r = obj.Asymmetry;
            linearTerm = lambda0 * (A.' * ((1 - r) / 2 * e));
            [lowerA, statusA] = chol(A, 'lower');
            baseline = zeros(size(X));
            signal = zeros(size(X));
            keep = pad + (1:nFeatures);
            for row = 1:size(X, 1)
                y = extended(row, :).';
                rhs = BTB * solveA(A, lowerA, statusA, y) - linearTerm;
                x = y;
                for iteration = 1:obj.MaxIterations
                    differences = D * x;
                    Lambda = spdiags(weights ./ sqrt(differences.^2 + 1e-6), 0, 2*n - 3, 2*n - 3);
                    signalWeights = (1 + r) / 4 ./ max(abs(x), 1e-6);
                    M = 2 * lambda0 * spdiags(signalWeights, 0, n, n) + D.' * Lambda * D;
                    Q = BTB + A.' * M * A;
                    x = A * solveSPD(Q, rhs);
                end
                residual = y - x;
                lowPass = residual - B * solveA(A, lowerA, statusA, residual);
                baseline(row, :) = lowPass(keep).';
                signal(row, :) = x(keep).';
            end
        end
    end
end

function [A, B] = highPassMatrices(d, cutoff, n)
    % Zero-phase high-pass filter H = B*inv(A) of order d (Ning et al. 2014,
    % Sec. 3): B from (-z + 2 - 1/z)^d, A = B + alpha*(z + 2 + 1/z)^d.
    b = 1;
    a = 1;
    for k = 1:d
        b = conv(b, [-1 2 -1]);
        a = conv(a, [1 2 1]);
    end
    omega = 2 * pi * cutoff;
    alpha = ((1 - cos(omega)) / (1 + cos(omega)))^d;
    a = b + alpha * a;
    A = spdiags(repmat(a, n, 1), -d:d, n, n);
    B = spdiags(repmat(b, n, 1), -d:d, n, n);
end

function z = solveA(A, lowerA, status, v)
    if status == 0
        z = lowerA.' \ (lowerA \ v);
    else
        z = A \ v;
    end
end

function z = solveSPD(Q, v)
    [lowerFactor, status] = chol(Q, 'lower');
    if status == 0
        z = lowerFactor.' \ (lowerFactor \ v);
    else
        z = Q \ v;
    end
end
