classdef FeatureModeScaler < patworks.Transformer
    %FeatureModeScaler - Scale and center unfolded multiway data along one mode
    %   OBJ = patworks.preprocessing.FeatureModeScaler(FeatureShape=S, Mode=M)
    %   treats each row of X as one sample's array of size S, unfolded with
    %   reshape(X, [n S]) (for example S = [emissions excitations] for
    %   fluorescence landscapes). It divides each level of mode M by a scale
    %   learned from the calibration data and subtracts, within each sample,
    %   the mean of every fiber along mode M. Use it before multiway models
    %   such as NPLS; for ordinary spectra use MeanCenter or VastScaler.
    %
    %   Options:
    %       FeatureShape - sizes of the variable modes, prod(S) = p (default [p])
    %       Mode         - the mode scaled and centered along (default 1)
    %       Scaling      - one scale per level of mode M, from calibration: "none"
    %                      (default), "rms", "sample-std" (N - 1) or "poisson"
    %                      (square root of the absolute mean)
    %       Center       - subtract each fiber's own "mean" (default) or "median",
    %                      or "none"
    %
    %   Properties:
    %       FittedShape - shape used
    %       Scale       - one divisor per level of mode M
    %   fiberCenters(FITTED,X) returns the subtracted fiber offsets and
    %   inverseTransform(FITTED,Z,CENTERS) undoes the transform.
    %
    %   Notes:
    %       Centering uses each sample's own fibers, not a calibration mean, so
    %       with the default shape it subtracts each spectrum's own mean.
    %
    %   References:
    %       Bro, R. and Smilde, A.K. (2003). Centering and scaling in component
    %         analysis. J. Chemometrics 17, 16-33.
    %
    %   Example:
    %       X = rand(10, 24);            % 10 samples, each a 6-by-4 array
    %       step = patworks.preprocessing.FeatureModeScaler(FeatureShape=[6 4], Mode=2, Scaling="rms");
    %       fitted = fit(step, X);
    %       disp(fitted.Scale.')
    %
    %   See also VastScaler, BlockScaler, patworks.multiway.NPLS

    properties (SetAccess = private)
        FeatureShape
        Mode
        Scaling
        Center
        FittedShape = []
        Scale = []
    end

    methods
        function obj = FeatureModeScaler(options)
            arguments
                options.FeatureShape = []
                options.Mode (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
                options.Center (1,1) string {mustBeMember(options.Center, ["none", "mean", "median"])} = "mean"
                options.Scaling (1,1) string {mustBeMember(options.Scaling, ["none", "rms", "sample-std", "poisson"])} = "none"
            end
            if ~isempty(options.FeatureShape)
                validateattributes(options.FeatureShape, {'numeric'}, ...
                    {'vector', 'real', 'finite', 'positive', 'integer'});
            end
            obj.FeatureShape = double(options.FeatureShape(:).');
            obj.Mode = options.Mode;
            obj.Center = options.Center;
            obj.Scaling = options.Scaling;
        end

        function centers = fiberCenters(obj, X)
            %fiberCenters - Return offsets by sample and complementary fiber
            X = obj.validateTransformInput(X);
            fibers = obj.unfold(X) ./ obj.Scale;
            centers = reshape(obj.locations(fibers), size(X, 1), []);
        end

        function X = inverseTransform(obj, Y, centers)
            %inverseTransform - Restore a matrix with its saved fiber offsets
            arguments
                obj (1,1) patworks.preprocessing.FeatureModeScaler
                Y
                centers = []
            end
            Y = obj.validateTransformInput(Y);
            fibers = obj.unfold(Y);
            if ~isempty(centers) || obj.Center ~= "none"
                n = size(Y, 1);
                validateattributes(centers, {'numeric'}, ...
                    {'size', [n, size(fibers, 2) / n], 'finite', 'real'});
                fibers = fibers + centers(:).';
            end
            X = obj.fold(fibers .* obj.Scale, size(Y, 1));
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            shape = obj.FeatureShape;
            if isempty(shape)
                shape = size(X, 2);
            end
            if prod(shape) ~= size(X, 2) || obj.Mode > numel(shape)
                error('patworks:preprocessing:InvalidFeatureShape', ...
                    'FeatureShape and Mode must agree with the spectral width.');
            end
            obj.FittedShape = shape;
            fibers = obj.unfold(X);
            switch obj.Scaling
                case "rms"
                    peak = max(abs(fibers), [], 2);
                    safePeak = peak;
                    safePeak(peak == 0) = 1;
                    obj.Scale = peak .* sqrt(mean((fibers ./ safePeak).^2, 2));
                case "sample-std"
                    if size(fibers, 2) < 2
                        error('patworks:preprocessing:InsufficientRows', ...
                            'Each feature level needs at least two calibration entries.');
                    end
                    obj.Scale = std(fibers, 0, 2);
                    obj.Scale(all(fibers == fibers(:, 1), 2)) = 0;   % computed as about eps
                case "poisson"
                    obj.Scale = sqrt(abs(mean(fibers, 2)));
                otherwise
                    obj.Scale = ones(size(fibers, 1), 1);
            end
            if any(~isfinite(obj.Scale))
                error('patworks:preprocessing:NumericalRange', ...
                    'Feature mode scales exceed floating-point range.');
            end
            obj.Scale(obj.Scale == 0) = 1;
        end

        function Y = transformCore(obj, X)
            fibers = obj.unfold(X) ./ obj.Scale;
            Y = obj.fold(fibers - obj.locations(fibers), size(X, 1));
        end
    end

    methods (Access = private)
        function fibers = unfold(obj, X)
            shape = [size(X, 1), obj.FittedShape];
            fibers = patworks.multiway.internal.TensorOps.unfold( ...
                reshape(X, shape), obj.Mode + 1, numel(shape));
        end

        function X = fold(obj, fibers, n)
            tensor = patworks.multiway.internal.TensorOps.fold( ...
                fibers, [n, obj.FittedShape], obj.Mode + 1);
            X = reshape(tensor, n, []);
        end

        function centers = locations(obj, fibers)
            switch obj.Center
                case "mean"
                    centers = mean(fibers, 1);
                case "median"
                    centers = median(fibers, 1);
                otherwise
                    centers = zeros(1, size(fibers, 2));
            end
        end
    end
end
