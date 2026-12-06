function stats = bOutlierStats(model, d, reference, confidence, qMethod)
    %bOutlierStats - Hotelling T² and Q residuals of D with limits set on REFERENCE
    %   Uses patworks.outliers.HotellingT2 (F-based limit) and
    %   patworks.outliers.QResiduals (Jackson-Mudholkar by default), both
    %   calibrated on REFERENCE without refitting MODEL. MODEL is a fitted
    %   PCA, PLS or pipeline ending in one. T2Limit is the HotellingT2
    %   PredictionLimit (exact for samples not used to fit the model);
    %   T2CalibrationLimit the CalibrationLimit (exact for the calibration
    %   samples themselves).
    arguments
        model
        d (1,1) patworks.SpectralData
        reference (1,1) patworks.SpectralData
        confidence (1,1) double = 0.95
        qMethod (1,1) string = "jackson-mudholkar"
    end
    [~, estimator] = patworks.plot.internal.describeModel(model);
    kind = patworks.outliers.internal.modelKind(estimator);
    if kind == ""
        error('patworks:plot:UnsupportedModel', ['T² and Q need a fitted PCA or PLS model ' ...
            '(or a pipeline ending in one); got %s.'], class(estimator));
    end
    t2 = patworks.outliers.HotellingT2(model, Confidence=confidence);
    t2 = t2.fit(reference.X, Metadata=reference.metadata());
    q = patworks.outliers.QResiduals(model, Confidence=confidence, Method=qMethod);
    q = q.fit(reference.X, Metadata=reference.metadata());
    stats = struct();
    stats.T2 = t2.predictResiduals(d.X, [], Metadata=d.metadata());
    stats.Q = q.predictResiduals(d.X, [], Metadata=d.metadata());
    stats.T2Limit = t2.PredictionLimit;
    stats.T2CalibrationLimit = t2.CalibrationLimit;
    stats.QLimit = q.CriticalValue;
    stats.NumComponents = t2.NumComponents;
    stats.Confidence = confidence;
    stats.QMethod = qMethod;
    stats.T2Method = "F distribution, new-sample form A(n²-1)/(n(n-A))·F";
    if kind == "pca"
        stats.ComponentWord = "PC";
    else
        stats.ComponentWord = "LV";
    end
end
