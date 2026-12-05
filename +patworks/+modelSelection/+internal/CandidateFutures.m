classdef CandidateFutures < handle
    %CandidateFutures - Own pending futures independently of search scope
    %   OBJ = CandidateFutures(COUNT) retains a bounded set of submitted
    %   futures. CANCEL releases pending work during error unwinding.
    %
    %   See also patworks.modelSelection.gridSearch
    properties
        Items
    end
    methods
        function obj = CandidateFutures(count)
            obj.Items = cell(1,count);
        end

        function cancel(obj)
            for index=1:numel(obj.Items)
                if ~isempty(obj.Items{index}), cancel(obj.Items{index}); end
            end
        end
    end
end
