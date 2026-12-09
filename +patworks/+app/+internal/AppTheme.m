classdef AppTheme
    %AppTheme - Chrome tokens shared by every PATworks app window
    %   T = patworks.app.internal.AppTheme holds the spacing, sizes, fonts
    %   and colours of app chrome (sidebar, buttons, labels, status bar), so
    %   that every window looks the same and a change is made once. Plots
    %   follow docs/VISUAL_STYLE.md and patworks.plotting.Style; this class
    %   only covers what is around them (docs/design/GUI_SPEC.md, section 5).
    %
    %   Properties (constant):
    %       Spacing       - the 8 px grid unit
    %       RowHeight     - height of one control row (24 px)
    %       SidebarWidth  - width of the sidebar (340 px)
    %       StatusHeight  - height of the status bar
    %       WindowSize    - default window size [width height] (1280 x 800)
    %       MinPlotSize   - smallest plot area [width height] (480 x 300)
    %       FontName, FontSize, HeaderFontSize, StatusFontSize, TitleFontSize
    %       Accent        - primary buttons and selection (#4E79A7)
    %       Error         - errors (coral #E15759)
    %       Text, MutedText, Sidebar, StatusBackground, Background, Selection
    %
    %   Methods (static):
    %       windowPosition(SIZE) - [left bottom width height] of a window of
    %                              SIZE, centred and clamped to the screen
    %       heading(PARENT, TEXT) - a section header label
    %       primary(BUTTON)       - style a button as the primary action
    %
    %   Example:
    %       T = patworks.app.internal.AppTheme;
    %       position = T.windowPosition(T.WindowSize);
    %
    %   See also patworks.app.internal.AppWindow, patworks.plotting.Style

    properties (Constant)
        Spacing = 8
        RowHeight = 24
        SidebarWidth = 340
        StatusHeight = 28
        WindowSize = [1280 800]
        MinPlotSize = [480 300]
        FontName = 'Helvetica'
        FontSize = 12
        HeaderFontSize = 12
        StatusFontSize = 11
        TitleFontSize = 16
        Accent = [78 121 167] / 255
        Error = [225 87 89] / 255
        Text = [0.13 0.15 0.18]
        MutedText = [0.42 0.45 0.50]
        Sidebar = [0.957 0.963 0.972]
        StatusBackground = [0.925 0.933 0.945]
        Background = [1 1 1]
        Selection = [0.13 0.13 0.13]
    end

    methods (Static)
        function position = windowPosition(windowSize)
            %windowPosition - Position of a window of the given size, centred on the screen
            %   POSITION = windowPosition([W H]) returns [left bottom W H] in
            %   pixels. A window larger than the screen is shrunk to fit it;
            %   without a usable screen size (a session without a display)
            %   the requested size is kept.
            arguments
                windowSize (1,2) double {mustBePositive} = patworks.app.internal.AppTheme.WindowSize
            end
            screen = get(groot, 'ScreenSize');
            usable = numel(screen) == 4 && screen(3) >= 640 && screen(4) >= 480;
            if ~usable
                position = [80 60 windowSize];
                return
            end
            margin = [40 70];   % room for a menu bar, dock or task bar
            windowSize = min(windowSize, screen(3:4) - margin);
            corner = screen(1:2) + max(0, floor((screen(3:4) - windowSize) / 2));
            position = [corner windowSize];
        end

        function label = heading(parent, text)
            %heading - A section header: 12 pt bold, muted
            T = patworks.app.internal.AppTheme;
            label = uilabel(parent, 'Text', text, 'FontName', T.FontName, ...
                'FontSize', T.HeaderFontSize, 'FontWeight', 'bold', 'FontColor', T.MutedText);
        end

        function primary(button)
            %primary - Style a button as the window's primary action (accent fill)
            T = patworks.app.internal.AppTheme;
            set(button, 'BackgroundColor', T.Accent, 'FontColor', [1 1 1], 'FontWeight', 'bold');
        end
    end
end
