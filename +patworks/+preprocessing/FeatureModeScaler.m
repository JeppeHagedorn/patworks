classdef FeatureModeScaler < patworks.Transformer
    %FeatureModeScaler - Scale tensor levels and center individual fibers
    %   OBJ = FeatureModeScaler(FeatureShape=S, Mode=M, Center=C, Scaling=SC)
    %   interprets columns of X as an unfolded tensor of shape S (default
    %   [size(X, 2)]), scales mode-M levels by "none" (default), "rms",
    %   "sample-std", or "poisson", and centers fibers by "mean" (default),
    %   "median", or "none".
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
                error('patworks:scale:InvalidFeatureShape', ...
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
                        error('patworks:scale:InsufficientRows', ...
                            'Each feature level needs at least two calibration entries.');
                    end
                    obj.Scale = std(fibers, 0, 2);
                case "poisson"
                    obj.Scale = sqrt(abs(mean(fibers, 2)));
                otherwise
                    obj.Scale = ones(size(fibers, 1), 1);
            end
            if any(~isfinite(obj.Scale))
                error('patworks:scale:NumericalRange', ...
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
