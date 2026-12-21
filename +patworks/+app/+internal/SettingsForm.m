classdef SettingsForm < handle
    %SettingsForm - Labelled controls for a set of options, built once per kind
    %   F = patworks.app.internal.SettingsForm(PARENT, Callback=FCN) puts a
    %   settings area into the container PARENT. show(F, KEY, SPECS, VALUES)
    %   shows one labelled control per option in SPECS with the values in
    %   the struct VALUES. The controls for a KEY (for example a step type)
    %   are built the first time it is shown and kept: showing another key
    %   only switches which set is visible, and showing the same key again
    %   only updates values that changed. Each form has a row of its own,
    %   and only the row of the form shown has a height, so the settings
    %   area is as tall as that form (a short form leaves no gap below
    %   it). A change in a control calls
    %   FCN(NAME, VALUE) with the value in the form the option takes (10^x
    %   for a "power10" option).
    %
    %   SPECS is a struct array with fields Name, Kind, Limits, Step and
    %   Choices. Kind is one of
    %       "integer"  - spinner of whole numbers within Limits, by Step
    %       "number"   - spinner within Limits, by Step
    %       "power10"  - spinner of log10 of the value (label "log10 Name")
    %       "choice"   - drop-down of Choices
    %       "flag"     - check box
    %       "position" - numeric field (an axis value)
    %
    %   showError(F, TEXT) shows TEXT in coral, 11 pt, under the controls
    %   (a rejected setting); clearError(F) removes it. Showing another key
    %   clears it too.
    %
    %   Options:
    %       Callback  - function called as FCN(NAME, VALUE) after a change
    %       EmptyText - text shown when no key is shown (show(F, "", [], []))
    %       Columns   - 1 (default): one option per row; 2: two options
    %                   side by side per row (label, control, label,
    %                   control), about half as tall, for a long form in a
    %                   short sidebar; a drop-down, or a number of six or
    %                   more digits when the form is built, takes a row of
    %                   its own
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       grid = uigridlayout(fig, [1 1]);
    %       f = patworks.app.internal.SettingsForm(grid);
    %       spec = struct('Name', "Window", 'Kind', "integer", 'Limits', [3 51], ...
    %           'Step', 2, 'Choices', strings(1, 0));
    %       show(f, "SavGol", spec, struct('Window', 15));
    %       disp(f.Controls.Window.Value)
    %       delete(f); delete(fig)
    %
    %   See also patworks.app.internal.AppWindow, patworks.app.Preprocessing

    properties (SetAccess = private)
        Panel                   % uigridlayout: the forms and the error line
        Key (1,1) string = ""   % Key of the form shown ("" = none)
        Error (1,1) string = "" % Text of the error line
        ErrorLabel              % The error line (uilabel)
        NumBuilt (1,1) double = 0   % Forms built so far (one per key)
    end

    properties (Dependent, SetAccess = private)
        Controls   % struct: the controls of the form shown, by option name
    end

    properties
        Callback = []           % FCN(NAME, VALUE) after a change in a control
    end

    properties (Access = private)
        Area                    % uigridlayout cell that holds every form
        Forms                   % containers.Map: key -> struct(Grid, Controls, Specs)
        Empty                   % Form shown without a key
        Columns (1,1) double = 1 % Options side by side per row
    end

    methods
        function obj = SettingsForm(parent, options)
            arguments
                parent
                options.Callback = []
                options.EmptyText (1,1) string = "Select or add a step to edit its settings."
                options.Columns (1,1) double {mustBeMember(options.Columns, [1 2])} = 1
            end
            T = patworks.app.internal.AppTheme;
            obj.Callback = options.Callback;
            obj.Columns = options.Columns;
            obj.Forms = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.Panel = uigridlayout(parent, [2 1], 'RowHeight', {'fit', 0}, 'Padding', [0 0 0 0], ...
                'RowSpacing', T.Spacing / 2, 'BackgroundColor', T.Sidebar, 'Tag', 'SettingsForm');
            % Row 1 holds the empty text, row k+1 the k-th form built.
            obj.Area = uigridlayout(obj.Panel, [1 1], 'RowHeight', {'fit'}, 'Padding', [0 0 0 0], ...
                'RowSpacing', 0, 'BackgroundColor', T.Sidebar);
            obj.ErrorLabel = uilabel(obj.Panel, 'Text', '', 'FontName', T.FontName, ...
                'FontSize', T.StatusFontSize, 'FontColor', T.Error, 'WordWrap', 'on', ...
                'Tag', 'SettingsError');
            obj.Empty = uilabel(obj.Area, 'Text', options.EmptyText, 'FontName', T.FontName, ...
                'FontColor', T.MutedText, 'WordWrap', 'on', 'Tag', 'SettingsEmpty');
            obj.Empty.Layout.Row = 1;
            obj.Empty.Layout.Column = 1;
        end

        function delete(obj)
            %DELETE - Remove the settings area
            if ~isempty(obj.Panel) && isvalid(obj.Panel)
                delete(obj.Panel);
            end
        end

        function controls = get.Controls(obj)
            controls = struct();
            if obj.Key ~= "" && isKey(obj.Forms, char(obj.Key))
                form = obj.Forms(char(obj.Key));
                controls = form.Controls;
            end
        end

        function show(obj, key, specs, values)
            %show - Show the form of KEY with VALUES; build it the first time
            %   show(F, KEY, SPECS, VALUES). KEY "" shows the empty text;
            %   a KEY with no SPECS shows "KEY has no settings.".
            arguments
                obj
                key (1,1) string
                specs = []
                values = struct()
            end
            if key ~= obj.Key
                obj.clearError();
                if obj.Key ~= "" && isKey(obj.Forms, char(obj.Key))
                    old = obj.Forms(char(obj.Key));
                    old.Grid.Visible = 'off';
                end
                obj.Empty.Visible = matlab.lang.OnOffSwitchState(key == "");
                if key ~= ""
                    if ~isKey(obj.Forms, char(key))
                        obj.Forms(char(key)) = obj.build(key, specs, values);
                    end
                    form = obj.Forms(char(key));
                    form.Grid.Visible = 'on';
                end
                obj.Key = key;
                obj.sizeArea();
            end
            if key == ""
                return
            end
            form = obj.Forms(char(key));
            for spec = reshape(form.Specs, 1, [])
                if ~isfield(values, spec.Name)
                    continue
                end
                setShown(form.Controls.(spec.Name), spec, values.(spec.Name));
            end
        end

        function showError(obj, text)
            %showError - Show TEXT in coral under the controls
            arguments
                obj
                text (1,1) string
            end
            obj.Error = text;
            obj.ErrorLabel.Text = text;
            obj.Panel.RowHeight = {'fit', 'fit'};
        end

        function clearError(obj)
            %clearError - Remove the error line
            if obj.Error == ""
                return
            end
            obj.Error = "";
            obj.ErrorLabel.Text = '';
            obj.Panel.RowHeight = {'fit', 0};
        end
    end

    methods (Access = private)
        function form = build(obj, key, specs, values)
            % One labelled control per option, in a grid of its own.
            T = patworks.app.internal.AppTheme;
            specs = reshape(specs, 1, []);
            per = obj.Columns;
            [rows, columns, wide] = placement(specs, values, per);
            count = max([1, rows]);
            widths = {120, '1x'};
            if per == 2
                widths = {'fit', '1x', 'fit', '1x'};
            end
            grid = uigridlayout(obj.Area, [count 2 * per], 'RowHeight', repmat({T.RowHeight}, 1, count), ...
                'ColumnWidth', widths, 'Padding', [0 0 0 0], 'RowSpacing', T.Spacing, ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar, 'Visible', 'off', ...
                'Tag', "Settings:" + key);
            rowIndex = numel(obj.Area.RowHeight) + 1;
            obj.Area.RowHeight{rowIndex} = 0;
            grid.Layout.Row = rowIndex;
            grid.Layout.Column = 1;
            controls = struct();
            if isempty(specs)
                note = uilabel(grid, 'Text', key + " has no settings.", 'FontName', T.FontName, ...
                    'FontColor', T.MutedText);
                note.Layout.Column = [1 2 * per];
            end
            for index = 1:numel(specs)
                spec = specs(index);
                label = spec.Name;
                if spec.Kind == "power10"
                    label = "log10 " + spec.Name;
                end
                row = rows(index);
                column = columns(index);
                labelControl = uilabel(grid, 'Text', label, 'FontName', T.FontName, 'FontColor', T.Text);
                labelControl.Layout.Row = row;
                labelControl.Layout.Column = column;
                switch spec.Kind
                    case "choice"
                        control = uidropdown(grid, 'Items', cellstr(spec.Choices));
                    case "flag"
                        control = uicheckbox(grid, 'Text', '');
                    case "position"
                        control = uieditfield(grid, 'numeric');
                    otherwise
                        limits = spec.Limits;
                        control = uispinner(grid, 'Limits', limits, 'Step', spec.Step, ...
                            'Value', min(max(0, limits(1)), limits(2)));
                        if spec.Kind == "integer"
                            control.RoundFractionalValues = 'on';
                            control.ValueDisplayFormat = '%d';
                        end
                end
                control.Layout.Row = row;
                control.Layout.Column = column + 1;
                if wide(index)
                    control.Layout.Column = [2 2 * per];
                end
                set(control, 'Tag', "option:" + spec.Name, 'Interruptible', 'off', ...
                    'ValueChangedFcn', @(source, ~) obj.onEdited(source, spec));
                controls.(spec.Name) = control;
            end
            form = struct('Grid', grid, 'Controls', controls, 'Specs', specs, 'Row', rowIndex);
            obj.NumBuilt = obj.NumBuilt + 1;
        end

        function sizeArea(obj)
            % Only the row of what is shown has a height ('fit'): hidden
            % forms keep their controls but take no space.
            heights = repmat({0}, 1, numel(obj.Area.RowHeight));
            shown = 1;
            if obj.Key ~= ""
                form = obj.Forms(char(obj.Key));
                shown = form.Row;
            end
            heights{shown} = 'fit';
            if ~isequal(obj.Area.RowHeight, heights)
                obj.Area.RowHeight = heights;
            end
        end

        function onEdited(obj, control, spec)
            value = control.Value;
            if spec.Kind == "power10"
                value = 10 ^ value;
            end
            if ~isempty(obj.Callback)
                obj.Callback(spec.Name, value);
            end
        end
    end
end

function [rows, columns, wide] = placement(specs, values, per)
    % Row and first column of each option. With two per row, a drop-down
    % or a number of six or more digits takes a row of its own; the
    % others fill the free half of the last row left half-full.
    n = numel(specs);
    rows = zeros(1, n);
    columns = ones(1, n);
    wide = false(1, n);
    row = 0;
    halfRow = 0;   % a row whose right half is free
    for k = 1:n
        if per == 1
            row = row + 1;
            rows(k) = row;
            continue
        end
        spec = specs(k);
        value = [];
        if isstruct(values) && isfield(values, spec.Name)
            value = values.(spec.Name);
        end
        wide(k) = spec.Kind == "choice" || ...
            (isnumeric(value) && isscalar(value) && isfinite(value) && abs(value) >= 1e5);
        if wide(k)
            row = row + 1;
            rows(k) = row;
        elseif halfRow > 0
            rows(k) = halfRow;
            columns(k) = 3;
            halfRow = 0;
        else
            row = row + 1;
            rows(k) = row;
            halfRow = row;
        end
    end
end

function setShown(control, spec, value)
    % Put VALUE into CONTROL in the form the control shows.
    switch spec.Kind
        case "choice"
            shown = char(value);
        case "flag"
            shown = logical(value);
        case "power10"
            shown = log10(value);
        otherwise
            shown = double(value);
    end
    if isprop(control, 'Limits') && spec.Kind ~= "position" && ...
            (shown < control.Limits(1) || shown > control.Limits(2))
        % A value set from code may lie outside the range the control offers.
        control.Limits = [min(control.Limits(1), shown), max(control.Limits(2), shown)];
    end
    if ~isequal(control.Value, shown)
        control.Value = shown;
    end
end
