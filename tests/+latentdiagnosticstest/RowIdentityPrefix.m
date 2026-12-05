classdef RowIdentityPrefix < patworks.Transformer
    %RowIdentityPrefix - Require and consume cohort-specific test metadata
    methods
        function obj=RowIdentityPrefix(width)
            obj.IsFitted=true;obj.NumFeaturesIn=width;obj.NumFeaturesOut=width;
        end
    end
    methods (Access=protected)
        function obj=fitCore(obj,~) %#ok<STOUT>
            error('patworks:test:UnexpectedFit','Inspection must not refit this prefix.');
        end
        function Y=transformCore(~,~) %#ok<STOUT>
            error('patworks:test:MissingIdentity','This prefix requires row metadata.');
        end
        function Y=transformWithContextCore(~,X,metadata)
            if ~all(isfield(metadata,{'SampleIDs','OriginalRows','XAxis'})) || ...
                    numel(metadata.SampleIDs)~=size(X,1) || numel(metadata.OriginalRows)~=size(X,1)
                error('patworks:test:MisalignedIdentity','Provide cohort-aligned row metadata and a feature axis.');
            end
            Y=X+1e-3*double(metadata.OriginalRows(:))+1e-4*strlength(string(metadata.SampleIDs(:)));
        end
    end
end
