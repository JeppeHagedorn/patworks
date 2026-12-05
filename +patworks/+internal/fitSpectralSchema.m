function [guard,axis,units] = fitSpectralSchema(X,metadata)
    %fitSpectralSchema - Learn strict feature identities on a physical axis
    guard = fit(patworks.io.FeatureSchema(),X,Metadata=metadata);
    schema = guard.Schema;
    if ~isfield(schema,'XAxis') || ~isfield(schema,'XAxisUnits') || ...
            ~(all(diff(schema.XAxis)>0) || all(diff(schema.XAxis)<0))
        error('patworks:integration:SpectralAxis', ...
            'Supply a strictly monotone physical XAxis and its XAxisUnits.');
    end
    axis = schema.XAxis;
    units = schema.XAxisUnits;
end
