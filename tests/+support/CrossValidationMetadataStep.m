classdef CrossValidationMetadataStep < patworks.Transformer
    %CrossValidationMetadataStep - Check fold metadata before changing spectra

    properties (SetAccess = private)
        FitMetadata = struct()
        Responses = []
        FitCount = 0
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj,~,y,metadata)
            obj.FitMetadata = metadata;
            obj.Responses = y;
            obj.FitCount = obj.FitCount+1;
        end

        function Y = transformCore(~,~)
            error('support:CrossValidationMetadataMissing', ...
                'Transform must receive the corresponding fold metadata.');
        end

        function Y = transformWithContextCore(~,X,metadata)
            if ~isfield(metadata,'Offsets') || ...
                    size(metadata.Offsets,1) ~= size(X,1)
                error('support:CrossValidationMetadataMissing', ...
                    'Offsets must contain the current batch rows.');
            end
            if isfield(metadata,'SampleIDs') && ~isequal(metadata.SampleIDs(:),X(:,1))
                error('support:CrossValidationMetadataRows','Sample IDs are misaligned.');
            end
            if isfield(metadata,'XSource') && ...
                    ~isequal(metadata.XSource(:,1),2*X(:,1)+3)
                error('support:CrossValidationMetadataRows','Paired rows are misaligned.');
            end
            if isfield(metadata,'Tensor') && ...
                    ~isequal(metadata.Tensor(:,1,1),X(:,1))
                error('support:CrossValidationMetadataRows','Tensor rows are misaligned.');
            end
            if isfield(metadata,'XExternal') && ...
                    size(metadata.XExternal,1) ~= metadata.StaticRows
                error('support:CrossValidationStaticMetadata', ...
                    'Static external data must retain all original rows.');
            end
            offset = metadata.Offsets;
            if isfield(metadata,'StaticOffset')
                offset = offset+metadata.StaticOffset;
            end
            Y = X+offset;
        end
    end
end
