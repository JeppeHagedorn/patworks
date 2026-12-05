classdef DModX < patworks.outliers.internal.ModelResiduals
    %DModX - Calculate distance to a fitted PCA or PLS model in original units
    %   OBJ = DModX(MODEL, Confidence=0.95, MeanCentered=true) calibrates an
    %   F-distribution threshold around pooled reconstruction residual
    %   variance in original predictor units.
    %
    %   See also QResiduals, HotellingT2

    properties (SetAccess = private)
        MeanCentered = true
        TrainSSE = []
        A0 = []
    end

    methods
        function obj = DModX(model, options)
            arguments
                model
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0), ...
                    mustBeLessThan(options.Confidence,1)} = 0.95
                options.MeanCentered (1,1) ...
                    {mustBeA(options.MeanCentered,'logical')} = true
            end
            obj@patworks.outliers.internal.ModelResiduals(model,options.Confidence);
            obj.MeanCentered = options.MeanCentered;
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            obj.TrainSSE = sum(residual.^2,'all');
            obj.A0 = double(obj.MeanCentered);
            variableDegrees = obj.NumFeaturesIn-obj.NumComponents;
            sampleDegrees = obj.NumSamples-obj.NumComponents-obj.A0;
            obj.CriticalValue = sqrt(patworks.outliers.internal.fQuantile( ...
                obj.Confidence,variableDegrees,sampleDegrees*variableDegrees));
        end

        function values = computeResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            variableDegrees = obj.NumFeaturesIn-obj.NumComponents;
            sampleDegrees = obj.NumSamples-obj.NumComponents-obj.A0;
            sampleVariance = sum(residual.^2,2)/variableDegrees;
            modelVariance = obj.TrainSSE/(sampleDegrees*variableDegrees);
            values = patworks.outliers.internal.realSqrt(sampleVariance/modelVariance);
        end
    end
end
