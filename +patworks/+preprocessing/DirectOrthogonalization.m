classdef DirectOrthogonalization < patworks.Transformer
    %DirectOrthogonalization - Remove variation orthogonal to calibration Y
    %   OBJ = DirectOrthogonalization(NumComponents=K) removes K economy-SVD
    %   directions from centered X after ordinary least-squares regression on
    %   centered Y. Prediction needs only X and restores MeanX.
    %
    %   See also OPLSFilter, OSC

    properties (SetAccess = private)
        NumComponents = 1
        MeanX = []
        MeanY = []
        XWeightsOrth = []
        XLoadingsOrth = []
        XScoresOrth = []
        RetainedVarianceRatio = []
        RemovedVarianceRatio = []
    end

    methods
        function obj = DirectOrthogonalization(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 1
            end
            obj.NumComponents = double(options.NumComponents);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, Y, ~)
            Y = patworks.decomposition.internal.response(X, Y);
            obj.MeanX = mean(X, 1);
            obj.MeanY = mean(Y, 1);
            Xc = X - obj.MeanX;
            Yc = Y - obj.MeanY;
            total = sum(Xc.^2, 'all');
            if total == 0
                error('patworks:projection:ZeroVariance', ...
                    'X has zero variance after mean centering.');
            end
            coefficients = patworks.decomposition.internal.leastSquares(Yc, Xc);
            residual = Xc - Yc*coefficients;
            [~, ~, directions] = patworks.decomposition.internal.svdParts(residual);
            if obj.NumComponents > size(directions, 2)
                error('patworks:projection:TooManyComponents', ...
                    'NumComponents cannot exceed min(number of samples, variables).');
            end
            obj.XLoadingsOrth = directions(:, 1:obj.NumComponents);
            obj.XWeightsOrth = obj.XLoadingsOrth;
            obj.XScoresOrth = Xc * obj.XLoadingsOrth;
            corrected = Xc - obj.XScoresOrth*obj.XLoadingsOrth.';
            obj.RetainedVarianceRatio = sum(corrected.^2, 'all') / total;
            obj.RemovedVarianceRatio = 1 - obj.RetainedVarianceRatio;
        end

        function Y = transformCore(obj, X)
            Xc = X - obj.MeanX;
            Y = Xc - (Xc*obj.XWeightsOrth)*obj.XLoadingsOrth.' + obj.MeanX;
        end
    end
end
