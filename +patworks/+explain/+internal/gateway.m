function result=gateway(model,metadata,target,label,predictionType)
    %GATEWAY - Resolve a preconfigured or raw selected prediction target
    if nargin<5, predictionType="numeric"; end
    if isa(model,'patworks.explain.PredictionGateway')
        if ~isempty(fieldnames(metadata)) || ~isempty(target) || ~isempty(label)
            error('patworks:explain:GatewayOptions','Configure metadata and target on the existing gateway once.');
        end
        if string(predictionType)=="labels" && model.Provenance.OutputKind~="class-label"
            error('patworks:explain:GatewayOptions','Configure label mode on the supplied gateway.');
        end
        result=model;
    else
        result=patworks.explain.PredictionGateway(model, ...
            Metadata=metadata,TargetIndex=target,ClassLabel=label,PredictionType=predictionType);
    end
end
