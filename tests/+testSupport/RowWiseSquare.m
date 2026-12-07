classdef RowWiseSquare < patworks.Transformer
    %RowWiseSquare - Test step that squares every value and declares itself row-wise
    %   Used by ScreeningPlanTest to check that screenPLS hoists a step
    %   outside PATworks whose isRowWise method returns true.

    methods (Hidden)
        function tf = isRowWise(~)
            tf = true;
        end
    end

    methods (Access = protected)
        function Y = transformCore(~, X)
            Y = X.^2;
        end
    end
end
