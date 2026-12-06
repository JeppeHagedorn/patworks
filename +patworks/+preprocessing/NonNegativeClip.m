classdef NonNegativeClip < patworks.Transformer
    %NonNegativeClip - Set negative values to zero or to their absolute value
    %   OBJ = patworks.preprocessing.NonNegativeClip(Mode=M) replaces negative
    %   values by 0 (Mode="zero", default) or by their absolute value
    %   (Mode="abs"). Use it after baseline removal, before methods that need
    %   non-negative data (MCR, logarithms). Nothing is learned from the data.
    %
    %   Options:
    %       Mode - "zero" (default) or "abs"
    %
    %   Notes:
    %       Clipping noise around zero adds a small positive bias.
    %
    %   Example:
    %       fitted = fit(patworks.preprocessing.NonNegativeClip(), [1 -2 3; -0.5 2 0]);
    %       disp(transform(fitted, [1 -2 3; -0.5 2 0]))
    %
    %   See also ReferenceBaseline, ConstantBaseline, IntensityConverter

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
