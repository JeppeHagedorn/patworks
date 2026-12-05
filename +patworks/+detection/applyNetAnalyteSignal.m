function result = applyNetAnalyteSignal(model,X,options)
    %applyNetAnalyteSignal - Score new spectra with a fitted NAS model
    %   R = patworks.detection.applyNetAnalyteSignal(M,X) returns a signed
    %   Signal per row and SignalToError relative to the fitted blank RMS.
    %   SignalToError is NaN when blank error is unavailable or unresolved.
    %
    %   ReturnNetSpectra=true also returns the part of each input spectrum
    %   orthogonal to the fitted background. Supply the same feature
    %   identities in Metadata when they were recorded during fitting.
    %
    %   See also patworks.detection.fitNetAnalyteSignal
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
