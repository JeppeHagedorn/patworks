classdef TallyWindow < patworks.app.internal.AppWindow
    %TallyWindow - The smallest app window, to test AppWindow: its state is one count
    %   W = testSupport.TallyWindow() opens a hidden window whose committed
    %   state is a number. setCount(W, N) changes it through transact;
    %   negative counts are rejected by apply. The window records how often
    %   draw, navigate and removeSelection ran, and focusField(W, TF)
    %   pretends that its edit field has keyboard focus.
    %   V = testSupport.TallyWindow.pick(...) opens one and waits for it
    %   (AppWindow.waitForResult).
    %   S = testSupport.TallyWindow.fingerprintOf(A, B, ...) is the stamp a
    %   window's Restore holds of its inputs (AppWindow.fingerprint).

    properties (SetAccess = private)
        Drawn (1,1) double = 0            % Calls of draw
        Navigated = zeros(1, 0)           % Offsets passed to navigate
        Removed (1,1) double = 0          % Calls of removeSelection
        Keys = strings(1, 0)              % Keys passed to onKey
        Applied (1,1) double = 0          % Candidates apply accepted
    end

    properties (Access = private)
        Label
        Field
        FieldFocused (1,1) logical = false
    end

    methods
        function obj = TallyWindow(options)
            arguments
                options.Visible = "off"
            end
            started = tic;
            obj.State = 0;
            obj.buildWindow("Tally", PrimaryText="Use count", HelpTopic="APPS");
            obj.Layout.Sidebar.RowHeight = {24, 24};
            obj.Label = uilabel(obj.Layout.Sidebar, 'Text', '0', 'Tag', 'Count');
            obj.Field = uieditfield(obj.Layout.Sidebar, 'Tag', 'Field');
            obj.showWindow(patworks.internal.onOff(options.Visible), started);
        end

        function setCount(obj, value)
            obj.transact("set " + sprintf('%g', value), value);   % NaN too
        end

        function setCountFromControl(obj, value)
            % What a control callback does: errors go to the status bar.
            obj.guarded(@() obj.setCount(value));
        end

        function value = count(obj)
            value = obj.State;
        end

        function focusField(obj, focused)
            obj.FieldFocused = focused;
        end

        function value = result(obj)
            value = obj.State;
        end

        function code = generateCode(obj)
            code = "count = " + obj.State + ";";
        end
    end

    methods (Static)
        function value = pick(varargin)
            w = testSupport.TallyWindow(varargin{:});
            value = w.waitForResult();
        end

        function stamp = fingerprintOf(varargin)
            %fingerprintOf - AppWindow.fingerprint, which only windows can call
            stamp = patworks.app.internal.AppWindow.fingerprint(varargin{:});
        end
    end

    methods (Access = protected)
        function text = describeResult(~, value)
            text = "the count " + sprintf('%g', value);
        end

        function apply(obj, candidate)
            if candidate < 0
                error('testSupport:NegativeCount', 'Counts are never negative.');
            end
            obj.Applied = obj.Applied + 1;
        end

        function draw(obj)
            obj.Drawn = obj.Drawn + 1;
            obj.Label.Text = sprintf('%g', obj.State);
        end

        function navigate(obj, offset)
            obj.Navigated(end+1) = offset;
        end

        function removeSelection(obj)
            obj.Removed = obj.Removed + 1;
        end

        function handled = onKey(obj, event)
            obj.Keys(end+1) = lower(string(event.Key));
            handled = true;
        end

        function component = focusedComponent(obj)
            component = [];
            if obj.FieldFocused
                component = obj.Field;
            end
        end
    end
end
