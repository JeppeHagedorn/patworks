classdef MetadataProbe < patworks.Transformer
    %MetadataProbe - Verify sliced row context and unchanged static spectra
    properties (SetAccess=private)
        FitMetadata=struct()
        FitOnWorker=false
    end
    methods (Access=protected)
        function Y=transformCore(~,~)
            error('parallelpath:MetadataRequired','This fixture requires row metadata.');
        end
        function obj=fitWithContextCore(obj,X,~,metadata)
            validateContext(X,metadata);
            obj.FitMetadata=metadata;
            obj.FitOnWorker=patworks.internal.isParallelWorker();
        end
        function Y=transformWithContextCore(~,X,metadata)
            validateContext(X,metadata);
            Y=X-metadata.Offsets;
        end
    end
end
function validateContext(X,metadata)
    if ~isequal(metadata.SampleIDs,X(:,1)) || size(metadata.Offsets,1)~=size(X,1) || ...
            ~isequal(metadata.Tensor(:,1,1),X(:,1)) || ...
            size(metadata.XExternal,1)~=11 || numel(metadata.XAxis)~=size(X,2)
        error('parallelpath:Metadata','Fold rows, tensor shape, static reference or raw axis were changed.');
    end
end
