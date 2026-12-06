function result = applyNetAnalyteSignal(model,X,options)
    %applyNetAnalyteSignal - Score new spectra with a fitted net analyte signal model
    %   R = patworks.detection.applyNetAnalyteSignal(M, X) returns the signed
    %   net analyte signal of every row of X (1 = the mean reference used in
    %   fitNetAnalyteSignal) and its ratio to the blank noise. Use it after
    %   fitNetAnalyteSignal to screen or rank new spectra for the analyte.
    %
    %   Inputs:
    %       M - model returned by fitNetAnalyteSignal
    %       X - spectra on the same variables (rows = spectra)
    %
    %   Options:
    %       ReturnNetSpectra - also return the part of each spectrum orthogonal
    %                          to the background (false)
    %       Metadata         - XAxis or FeatureNames of X; checked against the
    %                          identities recorded at fit, if any (struct())
    %
    %   Result (struct):
    %       Signal              - N-by-1 signed signal (reference units)
    %       SignalToError       - Signal / BlankRMS; NaN unless the model had
    %                             EvaluationBlanks and their noise was resolved
    %       BlankRMS, SignalToErrorStatus - from the model
    %       NetSpectra          - N-by-P net spectra ([] unless requested)
    %
    %   Example:
    %       rng(1); x = linspace(0, 1, 50);
    %       background = [ones(1, 50); x; x.^2];
    %       analyte = exp(-((x - 0.5)/0.08).^2);
    %       M = patworks.detection.fitNetAnalyteSignal(analyte + rand(5, 3)*background, rand(20, 3)*background);
    %       R = patworks.detection.applyNetAnalyteSignal(M, [0.1; 0.5]*analyte + rand(2, 3)*background, ReturnNetSpectra=true);
    %       disp(R.Signal)
    %
    %   See also patworks.detection.fitNetAnalyteSignal,
    %   patworks.detection.spectralSimilarity
    arguments
        model (1,1) struct
        X
        options.Metadata (1,1) struct = struct()
        options.ReturnNetSpectra (1,1) logical = false
    end
    fields = {'Kind','Version','NumFeatures','FeatureSchema','BackgroundBasis', ...
        'Coefficients','BlankRMS','SignalToErrorStatus'};
    if ~all(isfield(model,fields)) || ~isequal(model.Kind,"NetAnalyteSignal") || ~isequal(model.Version,1)
        error('patworks:detection:NASModel','Supply a model returned by fitNetAnalyteSignal.');
    end
    X = patworks.internal.matrix(X);
    if size(X,2)~=model.NumFeatures
        error('patworks:detection:NASWidth','The number of channels must match the fitted model.');
    end
    if ~isempty(model.FeatureSchema)
        X = model.FeatureSchema.transform(X,Metadata=options.Metadata);
    end
    signal = X*model.Coefficients;
    if any(~isfinite(signal))
        error('patworks:detection:NASRange','Projected signals exceed numeric range.');
    end
    ratio = nan(size(signal));
    if model.SignalToErrorStatus=="available"
        ratio = signal/model.BlankRMS;
    end
    net = [];
    if options.ReturnNetSpectra
        basis = model.BackgroundBasis;
        net = X-(X*basis)*basis.';
    end
    result = struct('Signal',signal,'SignalToError',ratio,'BlankRMS',model.BlankRMS, ...
        'SignalToErrorStatus',model.SignalToErrorStatus,'NetSpectra',net);
end
