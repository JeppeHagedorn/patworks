classdef AppWindowTest < matlab.unittest.TestCase
    %AppWindowTest - The shared app window: transactions, undo, keys, status, close
    %   Driven through testSupport.TallyWindow, the smallest AppWindow
    %   subclass (its state is one count), always with a hidden window.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensWithTheStandardLayout(testCase)
            w = testCase.launch();
            testCase.verifyClass(w.Figure, 'matlab.ui.Figure');
            testCase.verifyEqual(string(w.Figure.Visible), "off");
            testCase.verifyEqual(string(w.Figure.Name), "PATworks | Tally");
            testCase.verifyEqual(w.Timings.Properties.VariableNames, ...
                {'Action', 'ComputeMs', 'DrawMs', 'TotalMs', 'UpdateMs'});
            testCase.verifyEqual(w.Timings.Action, "opened");
            testCase.verifyGreaterThan(w.StartupSeconds, 0);
            testCase.verifyTrue(startsWith(w.Status, "Opened in"));
            testCase.verifyEqual(w.Status, string(control(w, 'Status').Text));
            testCase.verifyEqual(w.Drawn, 1);
            testCase.verifyFalse(w.IsDirty);
            testCase.verifyEqual(string(control(w, 'WindowTitle').Text), "Tally");

            % Primary action in the accent colour, undo and redo off.
            T = patworks.app.internal.AppTheme;
            primary = control(w, 'Primary');
            testCase.verifyEqual(string(primary.Text), "Use count");
            testCase.verifyEqual(primary.BackgroundColor, T.Accent, AbsTol=1e-12);
            testCase.verifyEqual(string(control(w, 'Undo').Enable), "off");
            testCase.verifyEqual(string(control(w, 'Redo').Enable), "off");
            position = w.Figure.Position;
            testCase.verifyLessThanOrEqual(position(3:4), T.WindowSize);
        end

        function changesAreLoggedAndUndoable(testCase)
            w = testCase.launch();
            w.setCount(1);
            w.setCount(2);
            testCase.verifyEqual(w.count(), 2);
            testCase.verifyEqual(w.Timings.Action(end-1:end), ["set 1"; "set 2"]);
            testCase.verifyTrue(all(w.Timings.TotalMs >= w.Timings.DrawMs));
            testCase.verifyTrue(all(w.Timings.DrawMs >= w.Timings.UpdateMs));
            testCase.verifyEqual(string(control(w, 'Count').Text), "2");
            testCase.verifyTrue(w.IsDirty);
            testCase.verifyTrue(w.CanUndo);
            testCase.verifyEqual(string(control(w, 'Undo').Enable), "on");
            testCase.verifySubstring(string(control(w, 'Timing').Text), "compute");

            w.undo();
            testCase.verifyEqual(w.count(), 1);
            testCase.verifyTrue(w.CanRedo);
            testCase.verifyEqual(w.Timings.Action(end), "Undo");
            testCase.verifyTrue(w.IsDirty);
            testCase.verifyEqual(string(w.Figure.Name), "PATworks | Tally " + char(8226));
            w.undo();
            testCase.verifyEqual(w.count(), 0);
            testCase.verifyFalse(w.CanUndo);
            % Back at the committed state: nothing to hand back.
            testCase.verifyFalse(w.IsDirty);
            testCase.verifyEqual(string(w.Figure.Name), "PATworks | Tally");
            w.undo();
            testCase.verifyEqual(w.Status, "Nothing to undo.");
            testCase.verifyEqual(w.count(), 0);

            w.redo();
            testCase.verifyEqual(w.count(), 1);
            testCase.verifyEqual(w.Timings.Action(end), "Redo");
            testCase.verifyTrue(w.IsDirty);
            % A new change after undo drops what could be redone.
            w.setCount(5);
            testCase.verifyFalse(w.CanRedo);
            w.redo();
            testCase.verifyEqual(w.Status, "Nothing to redo.");
            w.undo();
            testCase.verifyEqual(w.count(), 1);

            % Setting the value it has is no change: nothing to undo for it.
            w.setCount(1);
            w.undo();
            testCase.verifyEqual(w.count(), 0);
        end

        function historyKeepsTheLastFiftyChanges(testCase)
            w = testCase.launch();
            for k = 1:60
                w.setCount(k);
            end
            undone = 0;
            while w.CanUndo
                w.undo();
                undone = undone + 1;
            end
            testCase.verifyEqual(undone, patworks.app.internal.AppWindow.MaxHistory);
            testCase.verifyEqual(w.count(), 10);
        end

        function rejectedChangeLeavesEverythingAsItWas(testCase)
            w = testCase.launch();
            w.setCount(3);
            logged = height(w.Timings);
            drawn = w.Drawn;

            testCase.verifyError(@() w.setCount(-1), 'testSupport:NegativeCount');
            testCase.verifyEqual(w.count(), 3);
            testCase.verifyEqual(height(w.Timings), logged);
            testCase.verifyEqual(w.Drawn, drawn);
            w.undo();
            testCase.verifyEqual(w.count(), 0, 'The rejected change must not enter the history.');
            w.redo();

            % From a control: reported in coral, not thrown, controls redrawn.
            w.setCountFromControl(-2);
            testCase.verifyEqual(w.count(), 3);
            testCase.verifyTrue(startsWith(w.Status, "Not applied: Counts are never negative"));
            T = patworks.app.internal.AppTheme;
            testCase.verifyEqual(control(w, 'Status').FontColor, T.Error, AbsTol=1e-12);
            testCase.verifyEqual(w.Drawn, drawn + 3);
            w.setCountFromControl(4);
            testCase.verifyEqual(w.count(), 4);
            testCase.verifyEqual(control(w, 'Status').FontColor, T.MutedText, AbsTol=1e-12);
        end

        function keysRunTheShortcuts(testCase)
            w = testCase.launch();
            w.setCount(1);
            w.setCount(2);

            press(w, 'z', {'control'});
            testCase.verifyEqual(w.count(), 1);
            press(w, 'z', {'shift', 'control'});
            testCase.verifyEqual(w.count(), 2);
            press(w, 'z', {'command'});
            testCase.verifyEqual(w.count(), 1);
            press(w, 'y', {'control'});
            testCase.verifyEqual(w.count(), 2);
            press(w, 'z', {});
            testCase.verifyEqual(w.count(), 2, 'Z alone is no shortcut.');

            press(w, 'delete', {});
            press(w, 'backspace', {});
            testCase.verifyEqual(w.Removed, 2);
            press(w, 'uparrow', {});
            press(w, 'downarrow', {});
            testCase.verifyEqual(w.Navigated, [-1 1]);

            press(w, 'f1', {});
            testCase.verifyTrue(w.HelpShown);
            testCase.verifyEqual(string(control(w, 'HelpPanel').Visible), "on");
            press(w, 'escape', {});
            testCase.verifyFalse(w.HelpShown);
            testCase.verifyEqual(string(control(w, 'HelpPanel').Visible), "off");

            press(w, 'c', {'control'});
            testCase.verifyTrue(startsWith(w.Status, ["Code copied", "No clipboard"]));
            % Keys the base does not use, and Esc, reach onKey; its own
            % shortcuts do not.
            testCase.verifyEqual(w.Keys, ["z", "escape"]);
            press(w, 'b', {});
            testCase.verifyEqual(w.Keys, ["z", "escape", "b"]);
            % Y, C and Ctrl+Delete are no shortcuts: they reach onKey too.
            press(w, 'y', {});
            press(w, 'c', {});
            press(w, 'delete', {'control'});
            testCase.verifyEqual(w.Keys, ["z", "escape", "b", "y", "c", "delete"]);
            testCase.verifyEqual(w.count(), 2);
            testCase.verifyEqual(w.Removed, 2);
        end

        function commandWorksAsControl(testCase)
            % iPad check 2026-12-12: an iPad keyboard sends Command
            % (MATLAB: "command"; a browser may say "meta"). Every
            % shortcut takes it as it takes Ctrl.
            w = testCase.launch();
            w.setCount(1);
            w.setCount(2);
            w.setCount(3);
            press(w, 'z', {'command'});
            testCase.verifyEqual(w.count(), 2);
            press(w, 'z', {'shift', 'command'});
            testCase.verifyEqual(w.count(), 3);
            press(w, 'z', {'meta'});
            testCase.verifyEqual(w.count(), 2);
            press(w, 'y', {'command'});
            testCase.verifyEqual(w.count(), 3);
            press(w, 'c', {'command'});
            testCase.verifyTrue(startsWith(w.Status, ["Code copied", "No clipboard"]));
            testCase.verifyEqual(w.LastKey, "command+c");
            testCase.verifyEmpty(w.Keys, 'Command shortcuts never reach onKey.');
        end

        function controlPeriodAndClearDoWhatEscDoes(testCase)
            % No Esc key on an iPad: Ctrl+. and the Clear button of the
            % status bar hide the help and reach onKey as Esc. Cmd+. is
            % not Esc: MATLAB Online closes the figure on it (iPad check
            % 2026-12-13), so the window gives it no meaning and the help
            % names Ctrl+. instead.
            w = testCase.launch();
            w.showHelp(true);
            press(w, 'period', {'control'});
            testCase.verifyFalse(w.HelpShown);
            testCase.verifyEqual(w.Keys, "escape");
            w.showHelp(true);
            press(w, 'period', {'command'});
            testCase.verifyTrue(w.HelpShown, 'Cmd+. is not Esc.');
            testCase.verifyEqual(w.Keys, ["escape", "period"]);
            testCase.verifyFalse(w.IsClosed, 'Cmd+. leaves the window open.');
            testCase.verifyTrue(isvalid(w.Figure));
            clear = control(w, 'EscapeKey');
            testCase.verifyEqual(string(clear.Text), "Clear");
            testCase.verifyFalse(contains(string(clear.Tooltip), "Cmd+."));
            click(clear);
            testCase.verifyFalse(w.HelpShown);
            testCase.verifyEqual(w.Keys, ["escape", "period", "escape"]);
            % A plain period is no shortcut.
            press(w, 'period', {});
            testCase.verifyEqual(w.Keys(end), "period");
            % No long runs here: no Stop button.
            stop = control(w, 'StopRun');
            testCase.verifyEqual(string(stop.Visible), "off");
            texts = string(get(findall(control(w, 'HelpPanel'), 'Type', 'uilabel'), 'Text'));
            testCase.verifyTrue(all(ismember(["Ctrl+.", "Clear", "Toolbar"], texts)));
            testCase.verifyFalse(any(ismember(["Cmd+.", "Shift+arrows", "+  −", "0"], texts)), ...
                'The help lists no custom zoom keys and no Cmd+.');
        end

        function plotsUseMatlabsOwnNavigation(testCase)
            % iPad check 2026-12-13: the owner prefers MATLAB's own zoom,
            % pan and toolbar. nativeNavigation shows MATLAB's default
            % axes toolbar and keeps the default interactions on, except
            % while a view turns them off for a drag (Brush to cut); a
            % later pass over the window keeps that.
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            ax.Toolbar.Visible = 'off';
            patworks.app.internal.nativeNavigation(ax);
            testCase.verifyEqual(string(ax.Toolbar.Visible), "on");
            testCase.verifyEmpty(findobj(ax.Toolbar.Children, '-regexp', 'Tag', '^PATworksNav'), ...
                'No PATworks push buttons in the toolbar.');
            % MATLAB hides axes while it lays a window out: the toolbar is
            % on all the same. Only a prompt instead of the plot has none.
            ax.Visible = 'off';
            patworks.app.internal.nativeNavigation(ax);
            testCase.verifyEqual(string(ax.Toolbar.Visible), "on", 'Hidden axes without a prompt.');
            setappdata(ax, 'PATworksPromptShown', true);
            patworks.app.internal.nativeNavigation(ax);
            testCase.verifyEqual(string(ax.Toolbar.Visible), "off", 'Under a prompt.');
            rmappdata(ax, 'PATworksPromptShown');
            ax.Visible = 'on';
            patworks.app.internal.nativeNavigation(ax);
            testCase.verifyEqual(string(ax.Toolbar.Visible), "on");
            testCase.verifyFalse(isappdata(ax, 'PATworksInteractionsOff'));
            patworks.app.internal.nativeNavigation(ax, false);
            testCase.verifyTrue(isappdata(ax, 'PATworksInteractionsOff'));
            testCase.verifyEqual(string(ax.Toolbar.Visible), "on", 'The toolbar stays.');
            patworks.app.internal.nativeNavigation(ax);
            testCase.verifyTrue(isappdata(ax, 'PATworksInteractionsOff'), 'As last set.');
            patworks.app.internal.nativeNavigation(ax, true);
            testCase.verifyFalse(isappdata(ax, 'PATworksInteractionsOff'));
            % While a window is opening (its figure marked deferred), the
            % setting is only recorded; the window applies it, as last
            % set, after its first frame.
            deferred = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(deferred));
            setappdata(deferred, 'PATworksNavigationDeferred', true);
            later = axes(deferred);
            later.Toolbar.Visible = 'off';
            patworks.app.internal.nativeNavigation(later, false);
            testCase.verifyTrue(isappdata(later, 'PATworksInteractionsOff'));
            testCase.verifyEqual(string(later.Toolbar.Visible), "off", 'Not applied while deferred.');
            rmappdata(deferred, 'PATworksNavigationDeferred');
            patworks.app.internal.nativeNavigation(later);
            testCase.verifyEqual(string(later.Toolbar.Visible), "on");
            testCase.verifyTrue(isappdata(later, 'PATworksInteractionsOff'), 'As set while deferred.');
            % rememberView makes the current limits the view MATLAB's
            % Restore View returns to (zoom(ax,'out') is that return).
            set(ax, 'XLim', [0 10], 'YLim', [0 4]);
            patworks.app.internal.rememberView(ax);
            set(ax, 'XLim', [2 3], 'YLim', [1 2]);
            try
                zoom(ax, 'out');
            catch problem
                testCase.assumeFail("zoom out is not available here: " + string(problem.message));
            end
            testCase.verifyEqual(ax.XLim, [0 10], AbsTol=1e-12);
            testCase.verifyEqual(ax.YLim, [0 4], AbsTol=1e-12);
            % + - 0 are no zoom keys any more: they reach onKey, and the
            % window keeps no pointer-tracking motion callback.
            w = testCase.launch();
            press(w, 'equal', {});
            press(w, '0', {});
            testCase.verifyEqual(w.Keys, ["equal", "0"]);
            testCase.verifyEmpty(w.Figure.WindowButtonMotionFcn);
        end

        function helpOverlayHasAFrameAndACloseButton(testCase)
            w = testCase.launch();
            w.showHelp(true);
            panel = control(w, 'HelpPanel');
            T = patworks.app.internal.AppTheme;
            testCase.verifyEqual(panel.BackgroundColor, T.Border, AbsTol=1e-12);
            testCase.verifyEqual(panel.Padding, [1 1 1 1]);
            content = control(w, 'HelpContent');
            testCase.verifyEqual(content.Padding(4), 16);
            closer = control(w, 'HelpClose');
            testCase.verifyEqual(string(closer.Text), "×");
            closer.ButtonPushedFcn(closer, []);
            testCase.verifyFalse(w.HelpShown);
            testCase.verifyEqual(string(panel.Visible), "off");
        end

        function keysTypedIntoATextFieldAreLeftAlone(testCase)
            w = testCase.launch();
            w.setCount(1);
            w.focusField(true);
            press(w, 'z', {'control'});
            press(w, 'delete', {});
            press(w, 'uparrow', {});
            press(w, 'f1', {});
            testCase.verifyEqual(w.count(), 1);
            testCase.verifyEqual(w.Removed, 0);
            testCase.verifyEmpty(w.Navigated);
            testCase.verifyFalse(w.HelpShown);

            w.focusField(false);
            press(w, 'z', {'control'});
            testCase.verifyEqual(w.count(), 0);
        end

        function helpPanelListsTheShortcuts(testCase)
            w = testCase.launch();
            click(control(w, 'Help'));
            testCase.verifyTrue(w.HelpShown);
            panel = control(w, 'HelpPanel');
            texts = string(get(findall(panel, 'Type', 'uilabel'), 'Text'));
            testCase.verifyTrue(all(ismember(["Ctrl+Z", "Ctrl+Shift+Z", "Delete", "F1", ...
                "Drag", "Scroll, pinch", "Double-click", "Toolbar"], texts)));
            % An overlay on the plots: it takes no width from them.
            testCase.verifyEqual(panel.Layout.Column, 2);
            testCase.verifyEqual(panel.Parent.ColumnWidth{2}, patworks.app.internal.AppTheme.HelpWidth);
            % Its rows fit their text and scroll inside a frame the height
            % of the plots (rows 1 and 2 of their cell): no row of the
            % cell is 'fit', so the overlay, hidden or shown, never sets
            % the plots' height (the Diagnostics sample table fell below
            % the window when it did).
            content = control(w, 'HelpContent');
            testCase.verifyTrue(all(strcmp(content.RowHeight, 'fit')));
            testCase.verifyEqual(string(content.Scrollable), "on");
            testCase.verifyEqual(panel.Layout.Row, [1 2]);
            area = panel.Parent;
            testCase.verifyFalse(any(cellfun(@(h) isequal(h, 'fit'), area.RowHeight)));
            % No least plot height in this window: the plots are the
            % window's height and the cell does not scroll.
            testCase.verifyEqual(area.RowHeight, {0, '1x'});
            testCase.verifyEqual(string(area.Scrollable), "off");
            cells = area.Children;
            plots = cells(cells ~= panel);
            testCase.verifyNumElements(plots, 1);
            testCase.verifyEqual(plots.Layout.Row, [1 2]);
            testCase.verifyNotEmpty(findall(panel, 'Tag', 'OpenGuide'));
            w.showHelp(false);
            testCase.verifyFalse(w.HelpShown);
        end

        function buttonsUndoRedoCopyAndCommit(testCase)
            w = testCase.launch();
            w.setCount(7);
            click(control(w, 'Undo'));
            testCase.verifyEqual(w.count(), 0);
            click(control(w, 'Redo'));
            testCase.verifyEqual(w.count(), 7);
            click(control(w, 'CopyCode'));
            testCase.verifyTrue(startsWith(w.Status, ["Code copied", "No clipboard"]));

            received = containers.Map('KeyType', 'double', 'ValueType', 'any');
            listener = event.listener(w, 'Committed', @(~, data) recordInto(received, data));
            testCase.addTeardown(@() delete(listener));
            click(control(w, 'Primary'));
            testCase.assertEqual(double(received.Count), 1);
            data = received(1);
            testCase.verifyClass(data, 'patworks.app.internal.CommittedData');
            testCase.verifyEqual(data.Result, 7);
            testCase.verifyFalse(w.IsDirty);
            testCase.verifyEqual(w.Status, "Handed back the count 7. result(app) returns it.");
            testCase.verifyEqual(w.commit(), 7);
            testCase.verifyEqual(double(received.Count), 2);
        end

        function aRefusedHandOffStaysNotHandedBack(testCase)
            % A listener that cannot take the result (the Workbench)
            % calls rejectHandOff: the window keeps its changes as not
            % handed back and says why.
            w = testCase.launch();
            w.setCount(3);
            refuse = event.listener(w, 'Committed', @(source, ~) rejectHandOff(source, "no room"));
            testCase.addTeardown(@() delete(refuse));
            testCase.verifyEqual(w.commit(), 3);
            testCase.verifyTrue(w.IsDirty);
            testCase.verifyEqual(w.Status, "Not handed back: no room");
            undo(w);
            testCase.verifyEqual(w.count(), 0);
            testCase.verifyFalse(w.IsDirty, 'The state at opening is still the committed one.');
            redo(w);
            delete(refuse);
            w.commit();
            testCase.verifyFalse(w.IsDirty);
            testCase.verifySubstring(w.Status, "Handed back");
        end

        function aRefusedHandOffKeepsTheWindowOpen(testCase)
            % The answers of the close button's question. "Use count and
            % close" closes only when the result was taken: a refused
            % hand-off leaves the window open, with its changes and the
            % reason. onCloseAnswer is what the dialog calls.
            w = testCase.launch();
            w.setCount(3);
            refuse = event.listener(w, 'Committed', @(source, ~) rejectHandOff(source, "no room"));
            testCase.addTeardown(@() delete(refuse));
            onCloseAnswer(w, 1);
            testCase.assertFalse(w.IsClosed);
            testCase.verifyTrue(w.IsDirty);
            testCase.verifyEqual(w.Status, "Not handed back: no room");
            onCloseAnswer(w, 3);
            testCase.verifyFalse(w.IsClosed, 'Cancel keeps the window.');
            delete(refuse);
            onCloseAnswer(w, 1);
            testCase.verifyTrue(w.IsClosed);
            testCase.verifyFalse(w.IsDirty);
            testCase.verifyEqual(w.count(), 3);

            % "Close" hands nothing back.
            other = testCase.launch();
            other.setCount(2);
            received = containers.Map('KeyType', 'double', 'ValueType', 'any');
            listener = event.listener(other, 'Committed', @(~, data) recordInto(received, data));
            testCase.addTeardown(@() delete(listener));
            onCloseAnswer(other, 2);
            testCase.verifyTrue(other.IsClosed);
            testCase.verifyEqual(double(received.Count), 0);
        end

        function aStateWithNaNRecordsNoEmptyEdit(testCase)
            % A NaN in the state (an option that is off) equals itself:
            % setting what is set already is no change.
            w = testCase.launch();
            w.setCount(NaN);
            testCase.verifyTrue(w.CanUndo);
            w.setCount(NaN);
            w.undo();
            testCase.verifyEqual(w.count(), 0);
            testCase.verifyFalse(w.CanUndo, 'The second NaN is no change.');
            % Back at a committed state that holds NaN: nothing to hand back.
            w.setCount(NaN);
            w.commit();
            w.setCount(1);
            testCase.verifyTrue(w.IsDirty);
            w.undo();
            testCase.verifyTrue(isnan(w.count()));
            testCase.verifyFalse(w.IsDirty);

            % The Data window, whose guide line is NaN until it is set:
            % choosing the view that is shown keeps what can be redone.
            axisValues = 1000:10:1490;
            X = (1 + 0.1 * (1:6).') .* exp(-((axisValues - 1250) / 90) .^ 2);
            app = patworks.app.Data(patworks.SpectralData(X, Axis=axisValues), Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeWindow(app));
            app.cutRange(1100, 1200);
            app.undo();
            app.setView("raw");
            testCase.verifyFalse(app.CanUndo);
            testCase.verifyTrue(app.CanRedo);
        end

        function fingerprintSeparatesSymmetricEdits(testCase)
            % The stamp by which a Restore knows its inputs: the number of
            % bytes, their sum, and two hashes sum(b(i) * g^i) mod p,
            % compared here with a scalar loop. The two vectors hold the
            % same values, two pairs of neighbours exchanged in opposite
            % directions: sums weighted by the position are equal for them.
            stampOf = @testSupport.TallyWindow.fingerprintOf;
            first = [5 1 2 2 1 7].';
            second = [5 2 1 1 2 7].';
            testCase.verifyNotEqual(stampOf(first), stampOf(second));
            testCase.verifyEqual(stampOf(first), stampOf([5 1 2 2 1 7].'));
            testCase.verifyNotEqual(stampOf(first, second), stampOf(second, first));
            % The last case is longer than the megabyte hashed at a time.
            cases = {first, second, sqrt(1:140000)};
            for c = 1:numel(cases)
                bytes = double(getByteStreamFromArray(cases(c)));
                parts = double(split(stampOf(cases{c}), "-"));
                testCase.assertNumElements(parts, 4);
                expected = [numel(bytes); sum(bytes); byteHash(bytes, 67108859, 1048583); ...
                    byteHash(bytes, 67108837, 786433)];
                testCase.verifyEqual(parts(:), expected, sprintf('Case %d', c));
            end
            testCase.verifyGreaterThan(numel(bytes), 2 ^ 20);
        end

        function pickReturnsTheCommittedResult(testCase)
            % The hook runs before the window would wait, so nothing blocks.
            previous = patworks.app.internal.AppWindow.pickHook(@(w) commitAfterChange(w, 4));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            before = findall(groot, 'Type', 'figure');
            value = testSupport.TallyWindow.pick(Visible="off");
            testCase.verifyEqual(value, 4);
            testCase.verifyEmpty(setdiff(findall(groot, 'Type', 'figure'), before), ...
                'The window closes after the pick.');

            patworks.app.internal.AppWindow.pickHook(@(w) close(w));
            testCase.verifyEqual(testSupport.TallyWindow.pick(Visible="off"), []);
            patworks.app.internal.AppWindow.pickHook(@(w) w.Figure.CloseRequestFcn(w.Figure, []));
            testCase.verifyEqual(testSupport.TallyWindow.pick(Visible="off"), []);
        end

        function closingReleasesTheWindow(testCase)
            % The idle timer and the one-shot navigation timer of showWindow.
            idle = @() numel(timerfindall('Tag', 'PATworksAppIdle')) + ...
                numel(timerfindall('Tag', 'PATworksAppNavigation'));
            before = idle();
            w = testCase.launch();
            w.setCount(1);   % uncommitted: a hidden window still closes without asking
            window = w.Figure;
            window.CloseRequestFcn(window, []);
            testCase.verifyFalse(isvalid(window));
            % The app stays: the result and the code of the state at closing.
            testCase.assertTrue(isvalid(w));
            testCase.verifyTrue(w.IsClosed);
            testCase.verifyEqual(w.result(), 1);
            testCase.verifyEqual(w.generateCode(), "count = 1;");
            testCase.verifyTrue(w.IsDirty);
            testCase.verifyEqual(idle(), before, 'Closing leaves no timer behind.');
            % Changes need the window.
            testCase.verifyError(@() w.setCount(2), 'patworks:app:Closed');
            testCase.verifyError(@() w.undo(), 'patworks:app:Closed');
            testCase.verifyError(@() w.redo(), 'patworks:app:Closed');
            testCase.verifyError(@() w.commit(), 'patworks:app:Closed');
            testCase.verifyError(@() w.showHelp(true), 'patworks:app:Closed');
            testCase.verifyEqual(w.count(), 1);
            w.settle();   % what a late idle timer does: nothing
            close(w);     % closing again does nothing
            testCase.verifyTrue(isvalid(w));
            delete(w);
            testCase.verifyFalse(isvalid(w));

            other = testCase.launch();
            window = other.Figure;
            close(other);
            testCase.verifyTrue(isvalid(other));
            testCase.verifyFalse(isvalid(window));
            testCase.verifyEqual(other.result(), 0);

            % A figure deleted behind the window's back leaves it usable.
            headless = testCase.launch();
            delete(headless.Figure);
            headless.setCount(2);
            testCase.verifyEqual(headless.count(), 2);
            testCase.verifyEqual(headless.Timings.Action(end), "set 2");
            headless.setCountFromControl(-1);
            testCase.verifyTrue(startsWith(headless.Status, "Not applied"));
        end

        function timingColoursFollowTheBudgets(testCase)
            % Muted within the budget, amber up to twice it (the worst
            % case: 600 ms for an edit), coral above.
            T = patworks.app.internal.AppTheme;
            colour = @(ms, budget) patworks.app.internal.AppWindow.timingColor(ms, budget);
            edit = patworks.app.internal.AppWindow.EditBudgetMs;
            select = patworks.app.internal.AppWindow.SelectBudgetMs;
            testCase.verifyEqual(edit, 300);
            testCase.verifyEqual(select, 150);
            testCase.verifyEqual(colour(210, edit), T.MutedText);
            testCase.verifyEqual(colour(300, edit), T.MutedText);
            testCase.verifyEqual(colour(458, edit), T.Warning);
            testCase.verifyEqual(colour(600, edit), T.Warning);
            testCase.verifyEqual(colour(622, edit), T.Error);
            testCase.verifyEqual(colour(200, select), T.Warning);
            testCase.verifyEqual(colour(301, select), T.Error);

            % The status bar uses it.
            w = testCase.launch();
            w.setCount(1);
            total = w.Timings.TotalMs(end);
            label = findall(w.Figure, 'Tag', 'Timing');
            testCase.verifyEqual(label.FontColor, colour(total, edit));
        end

        function onlineWindowsStayLeftOfTheFigureList(testCase)
            % Review of 2026-12-12: in MATLAB Online the room right of the
            % window is the figure list's, so the window is centred in what
            % is left, and narrower than 1024 px only when it must, saying so.
            T = patworks.app.internal.AppTheme;
            [position, note] = T.windowPosition([1280 800], Online=true, Screen=[1 1 1366 1024]);
            testCase.verifyLessThanOrEqual(position(1) + position(3), 1 + 1366 - T.OnlineMargin);
            testCase.verifyGreaterThanOrEqual(position(3), 1024);
            testCase.verifyEqual(note, "");
            [position, note] = T.windowPosition([1280 800], Online=true, Screen=[1 1 1180 820]);
            testCase.verifyLessThanOrEqual(position(1) + position(3), 1 + 1180 - T.OnlineMargin);
            testCase.verifySubstring(note, "MATLAB Online");
            [position, note] = T.windowPosition([1280 800], Online=false, Screen=[1 1 1920 1080]);
            testCase.verifyEqual(position, [321 141 1280 800]);
            testCase.verifyEqual(note, "");
        end

        function themeKeepsTheWindowOnTheScreen(testCase)
            T = patworks.app.internal.AppTheme;
            position = T.windowPosition([1280 800]);
            testCase.verifyNumElements(position, 4);
            testCase.verifyLessThanOrEqual(position(3:4), [1280 800]);
            testCase.verifyGreaterThan(position(3:4), 0);
            screen = get(groot, 'ScreenSize');
            if screen(3) >= 640 && screen(4) >= 480
                huge = T.windowPosition([1e5 1e5]);
                testCase.verifyLessThanOrEqual(huge(3:4), screen(3:4));
                testCase.verifyGreaterThanOrEqual(huge(1:2), screen(1:2));
            end
            testCase.verifyEqual(T.Accent, [78 121 167] / 255);
            testCase.verifyEqual(T.Error, [225 87 89] / 255);
            testCase.verifyEqual(mod([T.RowHeight, T.SidebarWidth, T.Spacing], 4), [0 0 0]);
        end
    end

    methods (Access = private)
        function w = launch(testCase)
            w = testSupport.TallyWindow(Visible="off");
            testCase.addTeardown(@() closeWindow(w));
        end
    end
end

function closeWindow(w)
    if isvalid(w)
        delete(w);
    end
end

function target = control(w, tag)
    target = findall(w.Figure, 'Tag', tag);
end

function value = byteHash(bytes, prime, base)
    % sum(bytes(i) * base^i) mod PRIME, one byte at a time.
    value = 0;
    power = 1;
    for k = 1:numel(bytes)
        power = mod(power * base, prime);
        value = mod(value + power * bytes(k), prime);
    end
end

function commitAfterChange(w, value)
    w.setCount(value);
    w.commit();
end

function recordInto(store, data)
    store(double(store.Count) + 1) = data;
end

function click(button)
    button.ButtonPushedFcn(button, []);
end

function press(w, key, modifiers)
    % What the window receives for a key press, without a keyboard.
    w.Figure.WindowKeyPressFcn(w.Figure, struct('Key', key, 'Modifier', {modifiers}));
end
