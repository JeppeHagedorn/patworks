classdef NonNegativeClip < patworks.Transformer
    %NonNegativeClip - Clip negative intensities or take their absolute values
    %   OBJ = NonNegativeClip(Mode=MODE) converts negative entries using
    %   Mode="zero" (default) or Mode="abs".
    %
    %   See also ReferenceBaseline, ConstantBaseline

    properties (SetAccess = private)
        Mode = "zero"
    end

    methods
        function obj = NonNegativeClip(options)
            arguments
                options.Mode {mustBeTextScalar, mustBeMember(options.Mode, ["zero", "abs"])} = "zero"
            end
            obj.Mode = string(options.Mode);
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            if obj.Mode == "zero"
                Y = max(X, 0);
            else
                Y = abs(X);
            end
        end
    end
end
