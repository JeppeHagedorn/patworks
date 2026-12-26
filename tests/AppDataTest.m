classdef AppDataTest < matlab.unittest.TestCase
    %AppDataTest - The data window records cuts and exclusions by hand and hands back what Curation gives
    %   The window is driven through its methods, its controls' callbacks,
    %   the events of its spectra view and its key handler, always hidden
    %   and with IdleDelay=Inf (settle is called explicitly; nothing
    %   depends on a timer). Display transforms are checked against closed
    %   forms; result() and the generated code must agree exactly.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensOnSpectralDataWithNothingCurated(testCase)
            d = exampleData();
            app = testCase.launch(d);

            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Visible), "off");
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Data");
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use data");
            testCase.verifyEqual(app.Original, d);
            testCase.verifyEqual(app.View, "raw");
            testCase.verifyEqual(app.Selected, zeros(1, 0));
            testCase.verifyTrue(isnan(app.Guide));
            r = app.result();
            testCase.verifyEqual(fieldnames(r), {'Data'; 'Curation'; 'SuggestedFirstStep'; 'Restore'});
            testCase.verifyEqual(r.Data, d);
            testCase.verifyEqual(r.Restore.Window, "patworks.app.Data");
            testCase.verifyGreaterThan(strlength(r.Restore.InputStamp), 0);
            testCase.verifyEqual(r.Curation, patworks.Curation());
            testCase.verifyEmpty(r.SuggestedFirstStep);
            % Every spectrum is drawn, coloured by its cohort.
            view = app.Views.Spectra;
            testCase.verifyEqual(view.Mode, "lines");
            testCase.verifyEqual(sort(drawnValues(view.Axes)), sort(reshape(d.X, 1, [])));
            testCase.verifyEqual(legendText(view), ["Calibration · 8", "Test · 4"]);
            testCase.verifyEqual(string(view.Axes.Title.String), "Raw spectra");
            testCase.verifyEqual(string(view.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(height(app.Timings), 1);
            % The sample list names every spectrum with its response.
            list = control(app, 'SampleList');
            testCase.verifyEqual(list.ItemsData, 1:12);
            testCase.verifyEqual(string(list.Items{3}), "S03 · API 1.5");
        end

        function opensTheBundledBeerWithoutInputs(testCase)
            app = patworks.app.Data(Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(app));
            beer = patworks.datasets.load("beer");
            testCase.verifyEqual(app.Original, beer);
            testCase.verifySubstring(app.generateCode(), "data = patworks.datasets.load(""beer"");");
            app.cutRange(1880, 2250);
            [curated, ~, original] = runScript(app.generateCode(), "data", [], [], [], []);
            testCase.verifyEqual(curated, app.result().Data);
            testCase.verifyEqual(original, beer);
        end

        function cutsAreRecordedShadedAndRemovable(testCase)
            d = exampleData();
            app = testCase.launch(d);
            view = app.Views.Spectra;

            app.cutRange(1250, 1100);   % either order
            testCase.verifyEqual(app.Curation.ExcludedRanges, [1100 1250]);
            keep = ~(d.Axis >= 1100 & d.Axis <= 1250);
            testCase.verifyEqual(app.result().Data, d.select(':', keep));
            testCase.verifyEqual(app.Timings.Action(end), "Cut 1100–1250 nm");
            regions = findall(view.Axes, 'Tag', 'PATworksCutRange');
            testCase.assertNumElements(regions, 1);
            testCase.verifyEqual(regions.Value, [1100 1250]);
            testCase.verifyEqual(string(regions.Visible), "on");
            testCase.verifyEqual(control(app, 'CutList').ItemsData, 1);
            testCase.verifyTrue(app.IsDirty);
            % The raw view still draws every variable: the cut is shaded, not hidden.
            testCase.verifyEqual(numel(drawnValues(view.Axes)), numel(d.X));

            % A range beyond the axis is clipped on the plot, kept as typed.
            app.cutRange(1900, 2600);
            testCase.verifyEqual(app.Curation.ExcludedRanges, [1100 1250; 1900 2600]);
            regions = findall(view.Axes, 'Tag', 'PATworksCutRange');
            values = sortrows(cell2mat(get(regions, {'Value'})));
            testCase.verifyEqual(values, [1100 1250; 1900 max(d.Axis)]);

            % Typed into the fields, as a user would.
            set(control(app, 'CutLow'), 'Value', '1500');
            set(control(app, 'CutHigh'), 'Value', '1520');
            press(control(app, 'CutButton'));
            testCase.verifyEqual(app.Curation.ExcludedRanges, [1100 1250; 1500 1520; 1900 2600]);
            testCase.verifyEqual(string(control(app, 'CutLow').Value), "");

            % Remove a cut from the list; undo brings it back.
            list = control(app, 'CutList');
            list.Value = 2;
            press(control(app, 'RemoveCut'));
            testCase.verifyEqual(app.Curation.ExcludedRanges, [1100 1250; 1900 2600]);
            app.undo();
            testCase.verifyEqual(app.Curation.ExcludedRanges, [1100 1250; 1500 1520; 1900 2600]);
            app.removeCut(1);
            app.removeCut(1);
            app.removeCut(1);
            testCase.verifyEmpty(app.Curation.ExcludedRanges);
            regions = findall(view.Axes, 'Tag', 'PATworksCutRange');
            testCase.verifyFalse(any(arrayfun(@(r) logical(r.Visible), regions)));
            testCase.verifyFalse(app.IsDirty, 'Back to nothing curated: nothing to hand back.');
        end

        function aRejectedCutLeavesTheCurationAsItWas(testCase)
            d = exampleData();
            app = testCase.launch(d);
            app.cutRange(1100, 1200);
            testCase.verifyError(@() app.cutRange(0, 5000), 'patworks:curation:EmptyResult');
            testCase.verifyEqual(app.Curation.ExcludedRanges, [1100 1200]);
            % From the window, the same change is reported, not thrown.
            set(control(app, 'CutLow'), 'Value', '0');
            set(control(app, 'CutHigh'), 'Value', '5000');
            press(control(app, 'CutButton'));
            testCase.verifySubstring(app.Status, "Not applied: Every axis value is cut.");
            testCase.verifyEqual(app.Curation.ExcludedRanges, [1100 1200]);
            set(control(app, 'CutLow'), 'Value', 'abc');
            press(control(app, 'CutButton'));
            testCase.verifySubstring(app.Status, "Not applied");
        end

        function selectingAndExcludingSpectra(testCase)
            d = exampleData();
            app = testCase.launch(d);
            view = app.Views.Spectra;

            app.selectSpectra(3);
            testCase.verifyEqual(app.Selected, 3);
            testCase.verifyEqual(view.Highlighted, 3);
            testCase.verifyEqual(app.Status, "S03 · row 3 · API = 1.5");
            testCase.verifyFalse(app.CanUndo, 'Selecting is not a change.');
            app.selectSpectra(7, true);
            testCase.verifyEqual(app.Selected, [3 7]);
            testCase.verifyEqual(listValue(control(app, 'SampleList')), [3 7]);

            set(control(app, 'Reason'), 'Value', 'air spectrum');
            press(control(app, 'ExcludeSelected'));
            samples = app.Curation.ExcludedSamples;
            testCase.verifyEqual(samples.SampleID, ["S03"; "S07"]);
            testCase.verifyEqual(samples.Reason, ["air spectrum"; "air spectrum"]);
            testCase.verifyEmpty(app.Selected);
            testCase.verifyEqual(app.result().Data, d.rows(setdiff(1:12, [3 7])));
            % Excluded spectra stay visible, muted and behind the others.
            testCase.verifyEqual(view.Excluded, [3 7]);
            mark = findall(view.Axes, 'Tag', 'PATworksExcludedMark');
            testCase.verifyEqual(mark.YData(~isnan(mark.YData)), reshape(d.X([3 7], :).', 1, []));
            testCase.verifyEqual(sort(drawnValues(view.Axes)), ...
                sort(reshape(d.X(setdiff(1:12, [3 7]), :), 1, [])));
            testCase.verifyEqual(legendText(view), ["Calibration · 6", "Test · 4", "Excluded · 2"]);
            testCase.verifyEqual(string(view.InfoLabel.String), "10 included · 2 excluded (dashed)");
            excludedList = control(app, 'ExcludedList');
            testCase.verifyEqual(string(excludedList.Items), ["S03 — air spectrum", "S07 — air spectrum"]);
            testCase.verifyEqual(string(control(app, 'SampleList').Items{3}), "⊘ S03 · API 1.5");
            % Picking in the Excluded list selects the spectrum (Selected style).
            setListValue(excludedList, 2);
            excludedList.ValueChangedFcn(excludedList, []);
            testCase.verifyEqual(app.Selected, 7);
            testCase.verifyEqual(view.Highlighted, 7);
            app.clearSelection();
            testCase.verifyEqual(string(control(app, 'Undo').Tooltip), ...
                "Undo: Excluded S03, S07 (air spectrum) (Ctrl+Z)");

            % Include back from the list.
            setListValue(excludedList, 1);
            press(control(app, 'IncludeBack'));
            testCase.verifyEqual(app.Curation.ExcludedSamples.SampleID, "S07");
            app.includeSamples("S07");
            testCase.verifyEqual(app.result().Data, d);
            testCase.verifyEqual(view.Excluded, zeros(1, 0));
            testCase.verifyError(@() app.excludeSelected(), 'patworks:app:NoSelection');
            testCase.verifyError(@() app.includeSamples("S01"), 'patworks:curation:NotExcluded');
        end

        function replicateScansAreExcludedOneByOne(testCase)
            % Exclusion is per scan: the rows picked go, other scans with
            % the same SampleID stay (owner decision).
            base = exampleData();
            ids = ["P1"; "P2"; "P2"; "P3"; "P2"; "P4"; "P5"; "P6"; "P7"; "P8"; "P9"; "P10"];
            cal = patworks.SpectralData(base.X, Axis=base.Axis, SampleIDs=ids);
            app = patworks.app.Data(cal, Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(app));
            app.selectSpectra(3);
            app.excludeSelected("air spectrum");
            samples = app.Curation.ExcludedSamples;
            testCase.verifyEqual(samples.SampleID, "P2");
            testCase.verifyEqual(samples.Occurrence, 2);
            testCase.verifyEqual(app.result().Data, cal.rows([1 2 4:12]));
            testCase.verifyEqual(app.Views.Spectra.Excluded, 3);
            excludedList = control(app, 'ExcludedList');
            testCase.verifyEqual(string(excludedList.Items), "P2 (scan 2) — air spectrum");
            testCase.verifyEqual(string(control(app, 'ExcludedCount').Text), "1 spectrum excluded");

            % A whole sample is all its scans selected.
            app.selectSpectra([2 5]);
            app.excludeSelected();
            testCase.verifyEqual(app.Curation.ExcludedSamples.Occurrence, [2; 1; 3]);
            r = app.result();
            testCase.verifyEqual(r.Data, cal.rows([1 4 6:12]));
            [curated, ~, original] = runScript(app.generateCode(), "cal", [], [], [], cal);
            testCase.verifyEqual(curated, r.Data);
            testCase.verifyEqual(original, cal);

            % Include back one scan from the list.
            setListValue(excludedList, 2);
            press(control(app, 'IncludeBack'));
            testCase.verifyEqual(app.Curation.ExcludedSamples.Occurrence, [2; 3]);
            testCase.verifyEqual(app.Views.Spectra.Excluded, [3 5]);
            app.includeSamples("P2");
            testCase.verifyEqual(app.result().Data, cal);
        end

        function legendNamesEverythingDrawn(testCase)
            d = exampleData();   % axis in nm
            app = testCase.launch(d);
            view = app.Views.Spectra;
            app.cutRange(1100, 1150);
            testCase.verifyEqual(legendText(view), ["Calibration · 8", "Test · 4", "Cut · 1100–1150 nm"]);
            app.cutRange(1300, 1350);
            testCase.verifyEqual(legendText(view), ["Calibration · 8", "Test · 4", ...
                "Cut · 1100–1150 nm", "Cut · 1300–1350 nm"]);
            app.cutRange(1500, 1550);
            testCase.verifyEqual(legendText(view), ["Calibration · 8", "Test · 4", "Cuts · 3 ranges"]);
            lgd = view.Axes.Legend;
            testCase.verifyEqual(string(lgd.Location), "northoutside");
            testCase.verifyEqual(string(lgd.Orientation), "horizontal");
        end

        function viewButtonsShowTheActiveView(testCase)
            d = exampleData();
            app = testCase.launch(d);
            T = patworks.app.internal.AppTheme;
            names = ["ViewRaw", "ViewSNV", "ViewAutoscaled", "ViewMeanCentred"];
            testCase.verifyEqual(arrayfun(@(n) string(control(app, n).Text), names), ...
                ["Raw", "SNV", "Autoscale", "Centre"]);
            raw = control(app, 'ViewRaw');
            testCase.verifyEqual(raw.BackgroundColor, T.ListSelection, AbsTol=1e-12);
            testCase.verifyEqual(raw.FontColor, T.Accent, AbsTol=1e-12);
            testCase.verifyEqual(string(raw.FontWeight), "bold");
            app.setView("snv");
            testCase.verifyEqual(string(raw.FontWeight), "normal");
            testCase.verifyEqual(string(control(app, 'ViewSNV').FontWeight), "bold");
            testCase.verifySubstring(string(app.Views.Spectra.Axes.Title.String), ...
                "SNV view (per spectrum, display only)");
            testCase.verifyEqual(string(control(app, 'UseView').Text), "Start the recipe with SNV");
            app.useViewAsFirstStep(true);
            testCase.verifySubstring(app.Status, "SNV becomes step 1 when this data goes to Preprocessing");
            app.setView("autoscaled");
            testCase.verifySubstring(string(app.Views.Spectra.Axes.Title.String), ...
                "Autoscale view · fitted on the 8 included calibration spectra");
        end

        function colourByCohortOrResponse(testCase)
            d = exampleData();   % two cohorts and a y: cohort by default
            app = testCase.launch(d);
            view = app.Views.Spectra;
            testCase.verifyEqual(app.ColorBy, "cohort");
            testCase.verifyFalse(view.ColoredByValue);
            testCase.verifyEqual(string(control(app, 'ColorBy').Parent.Visible), "on");
            testCase.verifyEqual(string(control(app, 'ColorBy').Items), ["Cohort", "API"]);
            app.setColorBy("y");
            testCase.verifyTrue(view.ColoredByValue);
            testCase.verifyNumElements(findall(app.Figure, 'Tag', 'ColorScale'), 1);
            app.setColorBy("cohort");
            testCase.verifyFalse(view.ColoredByValue);
            testCase.verifyEmpty(findall(app.Figure, 'Tag', 'ColorScale'));
            testCase.verifyError(@() app.setColorBy("batch"), 'patworks:app:ColorBy');

            % One cohort with a y: by y. No y: no choice.
            single = testCase.launch(d.role("calibration"));
            testCase.verifyEqual(single.ColorBy, "y");
            testCase.verifyTrue(single.Views.Spectra.ColoredByValue);
            bare = testCase.launch(patworks.SpectralData(d.X));
            testCase.verifyEqual(bare.ColorBy, "cohort");
            testCase.verifyEqual(string(control(bare, 'ColorBy').Parent.Visible), "off");
            testCase.verifyError(@() bare.setColorBy("y"), 'patworks:app:ColorBy');
        end

        function everyMethodAndControlReportsWhatItDid(testCase)
            d = exampleData();
            app = testCase.launch(d);
            testCase.verifyFalse(app.UseViewAsFirstStep);
            testCase.verifyEqual(app.SortOrder, "row");
            app.setView("snv");
            app.useViewAsFirstStep();
            testCase.verifyTrue(app.UseViewAsFirstStep);
            app.setCutMode();
            testCase.verifyTrue(app.CutMode);
            app.setCutMode(false);
            app.showAllLines();
            testCase.verifySubstring(app.Status, "Every line drawn while editing");
            app.showAllLines(false);
            testCase.verifySubstring(app.Status, "Density view while editing");
            app.resetView();
            testCase.verifyEqual(string(app.Views.Spectra.Axes.XLimMode), "auto");
            app.setGuide(2);
            app.setGuide([]);
            testCase.verifyTrue(isnan(app.Guide));

            % The status names the selection, and says when it is excluded.
            app.selectSpectra(zeros(1, 0));
            testCase.verifySubstring(app.Status, "No spectrum selected");
            app.selectSpectra(5);
            app.excludeSelected("x");
            app.selectSpectra(5);
            testCase.verifySubstring(app.Status, " · excluded");
            app.selectSpectra(1:4);
            app.excludeSelected();
            testCase.verifySubstring(app.Status, "Excluded 4 samples (S01, S02, S03, …)");

            % A control whose input is rejected says so in the status bar.
            guide = control(app, 'GuideLevel');
            guide.Value = 'abc';
            guide.ValueChangedFcn(guide, []);
            testCase.verifySubstring(app.Status, "Not applied");
            testCase.verifyTrue(isnan(app.Guide));
            press(control(app, 'RemoveCut'));
            testCase.verifySubstring(app.Status, "Not applied");
            excludedList = control(app, 'ExcludedList');
            setListValue(excludedList, zeros(1, 0));
            press(control(app, 'IncludeBack'));
            testCase.verifySubstring(app.Status, "Not applied");
            testCase.verifyEqual(height(app.Curation.ExcludedSamples), 5);
            % Picking in the sample list selects; an empty pick clears.
            list = control(app, 'SampleList');
            setListValue(list, [7 8]);
            list.ValueChangedFcn(list, []);
            testCase.verifyEqual(app.Selected, [7 8]);
            setListValue(list, zeros(1, 0));
            list.ValueChangedFcn(list, []);
            testCase.verifyEmpty(app.Selected);
        end

        function matrixNamesInTheCode(testCase)
            % A matrix called data is wrapped as spectra; an expression as X.
            d = exampleData();
            data = d.X;
            named = patworks.app.Data(data, Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(named));
            testCase.verifySubstring(named.generateCode(), "spectra = patworks.SpectralData(data");
            unnamed = patworks.app.Data(d.X * 1, Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(unnamed));
            testCase.verifySubstring(unnamed.generateCode(), "data = patworks.SpectralData(X");
        end

        function interiorCutsBreakTheLines(testCase)
            % A transformed view is drawn on the full axis with NaN in the
            % cut columns: the lines stop at a cut instead of bridging it.
            d = exampleData();
            app = testCase.launch(d);
            app.cutRange(1400, 1600);
            app.setView("snv");
            view = app.Views.Spectra;
            lines = findall(view.Axes, 'Tag', 'PATworksSpectra');
            x = [lines.XData];
            y = [lines.YData];
            inCut = x >= 1400 & x <= 1600;
            testCase.assertNotEmpty(find(inCut, 1));
            testCase.verifyTrue(all(isnan(y(inCut))), 'No line crosses the cut.');
            testCase.verifyTrue(all(isfinite(y(~inCut & ~isnan(x)))));
            testCase.verifyEqual(view.NonFinite, false(12, 1), 'A cut is not a NaN spectrum.');
        end

        function plotGesturesSelectAndCut(testCase)
            d = exampleData();
            app = testCase.launch(d);
            view = app.Views.Spectra;
            axisValues = d.Axis;

            % A click selects the nearest spectrum; Shift+click adds one.
            view.clickAt(axisValues(10), d.X(4, 10));
            testCase.verifyEqual(app.Selected, 4);
            view.clickAt(axisValues(10), d.X(9, 10), true);
            testCase.verifyEqual(app.Selected, [4 9]);
            view.clickAt(axisValues(10), d.X(2, 10));
            testCase.verifyEqual(app.Selected, 2);
            % Shift+drag adds every spectrum crossing the box.
            view.brush(axisValues([1 end]), [-Inf Inf], true);
            testCase.verifyEqual(app.Selected, 1:12);
            % A brushed range is a cut.
            view.brushRange([1700 1600]);
            testCase.verifyEqual(app.Curation.ExcludedRanges, [1600 1700]);
            % Brush to cut switches the plot's left-drag from MATLAB's
            % pan to a range: the default interactions are off meanwhile.
            press(control(app, 'CutMode'), true);
            testCase.verifyTrue(app.CutMode);
            testCase.verifyTrue(view.RangeMode);
            testCase.verifyFalse(view.Interactive);
            key(app, 'escape');
            testCase.verifyFalse(app.CutMode);
            testCase.verifyFalse(view.RangeMode);
            testCase.verifyEqual(app.Selected, zeros(1, 0), 'Esc clears the selection.');
            testCase.verifyTrue(view.Interactive);
        end

        function keysMoveSelectAndExclude(testCase)
            d = exampleData();
            app = testCase.launch(d);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Selected, 1);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Selected, 2);
            key(app, 'uparrow');
            testCase.verifyEqual(app.Selected, 1);
            set(control(app, 'Reason'), 'Value', 'failed scan');
            key(app, 'delete');
            testCase.verifyEqual(app.Curation.ExcludedSamples.SampleID, "S01");
            testCase.verifyEqual(app.Curation.ExcludedSamples.Reason, "failed scan");
            key(app, 'z', {'control'});
            testCase.verifyEmpty(app.Curation.ExcludedSamples.SampleID);
            key(app, 'z', {'control', 'shift'});
            testCase.verifyEqual(app.Curation.ExcludedSamples.SampleID, "S01");
        end

        function spectraUseMatlabsOwnNavigation(testCase)
            % iPad check 2026-12-13: MATLAB's own axes toolbar and default
            % interactions, no PATworks zoom keys. A zoom is view-only:
            % it changes neither the result nor the generated code.
            d = exampleData();
            app = testCase.launch(d);
            ax = app.Views.Spectra.Axes;
            testCase.verifyEqual(string(ax.Toolbar.Visible), "on");
            testCase.verifyEmpty(findobj(ax.Toolbar.Children, '-regexp', 'Tag', '^PATworksNav'));
            testCase.verifyTrue(app.Views.Spectra.Interactive);
            full = ax.XLim;
            code = app.generateCode();
            key(app, 'equal');
            testCase.verifyEqual(ax.XLim, full, 'The + key no longer zooms.');
            ax.XLim = full(1) + [0.25 0.75] * diff(full);   % what a native zoom does
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyEmpty(app.Selected);
        end

        function viewsFitOnIncludedCalibrationSpectraOnly(testCase)
            % Test rows never enter a fit, the display's included.
            d = exampleData();   % rows 1-8 calibration, 9-12 test
            app = testCase.launch(d);
            app.setView("meancentred");
            testCase.verifySubstring(app.Status, "fitted on the 8 included calibration spectra");
            view = app.Views.Spectra;
            expected = d.X - mean(d.X(1:8, :), 1);
            testCase.verifyEqual(allDrawn(view), sort(expected(:).'), AbsTol=1e-12);
            % The atypical sort ranks every row against the calibration median.
            app.sortSamples("atypical");
            order = patworks.app.internal.SpectraView.rankAtypical(expected, [true(8, 1); false(4, 1)]);
            testCase.verifyEqual(reshape(double(control(app, 'SampleList').ItemsData), 1, []), order);

            % Excluding every calibration spectrum returns to the raw view.
            app.selectSpectra(1:8);
            app.excludeSelected("all calibration");
            testCase.verifyEqual(app.View, "raw");
            testCase.verifySubstring(app.Status, "No calibration spectra to fit the view on");
            % A fitted view cannot be chosen then; SNV fits nothing and can.
            app.setView("autoscaled");
            testCase.verifyEqual(app.View, "raw");
            testCase.verifySubstring(app.Status, "No calibration spectra to fit the view on");
            press(control(app, 'ViewAutoscaled'), true);
            testCase.verifyEqual(app.View, "raw");
            testCase.verifyFalse(logical(control(app, 'ViewAutoscaled').Value));
            app.setView("snv");
            testCase.verifyEqual(app.View, "snv");
            % Undo brings the calibration spectra and the fitted view back.
            app.undo();
            app.undo();
            testCase.verifyEqual(app.View, "meancentred");
        end

        function viewTransformsAreDisplayOnly(testCase)
            d = exampleData();
            app = testCase.launch(d);
            app.cutRange(1900, 2000);
            app.selectSpectra([2 11]);
            app.excludeSelected("odd");
            before = decisions(app.result());
            view = app.Views.Spectra;
            included = setdiff(1:12, [2 11]);
            keep = ~(d.Axis >= 1900 & d.Axis <= 2000);
            X = d.X(:, keep);
            Xin = X(setdiff(1:8, 2), :);   % included calibration rows: the fit's rows

            app.setView("snv");
            expected = (X - mean(X, 2)) ./ std(X, 1, 2);   % row-wise: every spectrum
            testCase.verifyEqual(allDrawn(view), sort(expected(:).'), AbsTol=1e-12);
            testCase.verifyEqual(view.NumSpectra, 12);
            testCase.verifySubstring(string(view.Axes.Title.String), "SNV view");
            testCase.verifyEqual(decisions(app.result()), before, 'A view changes no result.');

            app.setView("autoscaled");
            scale = std(Xin, 1, 1);
            expected = (X - mean(Xin, 1)) ./ scale;   % fitted on the included calibration spectra
            testCase.verifyEqual(allDrawn(view), sort(expected(:).'), AbsTol=1e-10);
            app.setView("meancentred");
            expected = X - mean(Xin, 1);
            testCase.verifyEqual(allDrawn(view), sort(expected(:).'), AbsTol=1e-12);
            testCase.verifyEqual(decisions(app.result()), before);

            % Only "Use as first recipe step" puts the transform in the result.
            press(control(app, 'UseView'), true);
            r = app.result();
            testCase.verifyEqual(r.SuggestedFirstStep, patworks.preprocessing.MeanCenter());
            testCase.verifyEqual(r.Data, before.Data, 'Suggested, never applied.');
            testCase.verifySubstring(app.generateCode(), "firstStep = patworks.preprocessing.MeanCenter();");
            app.setView("raw");
            testCase.verifyEmpty(app.result().SuggestedFirstStep);
            testCase.verifyEqual(string(control(app, 'UseView').Enable), "off");
            press(control(app, 'ViewSNV'), true);
            testCase.verifyEqual(app.View, "snv");
            testCase.verifyEqual(app.result().SuggestedFirstStep, patworks.preprocessing.SNV());
            testCase.verifyTrue(logical(control(app, 'ViewSNV').Value));
            testCase.verifyFalse(logical(control(app, 'ViewRaw').Value));
            % Raw again: every spectrum on the full axis.
            app.setView("raw");
            testCase.verifyEqual(allDrawn(view), sort(d.X(:).'));
        end

        function aidsActOnNothing(testCase)
            d = exampleData(true);   % spectrum 7 has an offset
            app = testCase.launch(d);
            app.selectSpectra(4);
            app.setGuide(2.5);
            guide = findall(app.Views.Spectra.Axes, 'Tag', 'PATworksGuide');
            testCase.assertNumElements(guide, 1);
            testCase.verifyEqual(guide.Value, 2.5);
            testCase.verifyEqual(string(guide.Visible), "on");
            testCase.verifyEqual(app.Selected, 4);
            testCase.verifyEqual(app.result().Data, d);
            view = app.Views.Spectra;
            testCase.verifyEqual(legendText(view), ["Calibration · 8", "Test · 4", "Selected · S04", "Guide · 2.5"]);

            app.sortSamples("atypical");
            list = control(app, 'SampleList');
            Xf = d.X;
            % Distances from the median of the calibration spectra (rows 1-8).
            distance = sum((Xf - median(Xf(1:8, :), 1)) .^ 2, 2);
            [~, expected] = sort(distance, 'descend');
            testCase.verifyEqual(list.ItemsData(1), 7);
            testCase.verifyEqual(list.ItemsData, reshape(expected, 1, []));
            testCase.verifyEqual(app.Selected, 4);
            testCase.verifyEqual(app.result().Data, d);
            testCase.verifyEqual(patworks.app.internal.SpectraView.rankAtypical(Xf, (1:12).' <= 8), ...
                reshape(expected, 1, []));
            % The ten most atypical are drawn dark.
            testCase.verifyEqual(view.TopAtypical, sort(reshape(expected(1:10), 1, [])));
            testCase.verifyEqual(legendText(view), ["Calibration · 8", "Test · 4", "10 most atypical", ...
                "Selected · S04", "Guide · 2.5"]);
            app.sortSamples("row");
            testCase.verifyEmpty(view.TopAtypical);

            % Typed guide level; an empty field removes the line.
            field = control(app, 'GuideLevel');
            field.Value = '1.25';
            field.ValueChangedFcn(field, []);
            testCase.verifyEqual(app.Guide, 1.25);
            field.Value = '';
            field.ValueChangedFcn(field, []);
            testCase.verifyTrue(isnan(app.Guide));
            testCase.verifyEqual(string(guide.Visible), "off");
            testCase.verifyEqual(app.result().Data, d);
        end

        function undoCoversTheCurationAndTheViewSettings(testCase)
            d = exampleData();
            app = testCase.launch(d);
            app.cutRange(1100, 1150);
            app.selectSpectra(5);
            app.excludeSelected();
            app.setView("snv");
            app.setGuide(1);
            app.sortSamples("atypical");   % not recorded
            app.undo();
            testCase.verifyTrue(isnan(app.Guide));
            app.undo();
            testCase.verifyEqual(app.View, "raw");
            app.undo();
            testCase.verifyEmpty(app.Curation.ExcludedSamples.SampleID);
            app.undo();
            testCase.verifyEmpty(app.Curation.ExcludedRanges);
            testCase.verifyFalse(app.CanUndo);
            testCase.verifyFalse(app.IsDirty);
            app.redo();
            app.redo();
            testCase.verifyEqual(app.Curation.ExcludedSamples.SampleID, "S05");
            testCase.verifyEqual(app.result().Data, d.rows(setdiff(1:12, 5)).select(':', ...
                ~(d.Axis >= 1100 & d.Axis <= 1150)));
            testCase.verifyEqual(app.Views.Spectra.Excluded, 5);
        end

        function resultIsIdenticalToTheGeneratedCode(testCase)
            % Optional-GUI guarantee (GUI_SPEC section 4).
            d = exampleData();
            cal = d;
            app = patworks.app.Data(cal, Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(app));
            app.cutRange(1900, 2000);
            app.cutRange(1100, 1120);
            app.selectSpectra([2 9]);
            app.excludeSelected("failed scan");
            app.setView("snv");
            app.useViewAsFirstStep(true);
            code = app.generateCode();
            testCase.verifySubstring(code, "calCurated = cal.rows(~ismember(string(cal.SampleID), excluded));");
            testCase.verifySubstring(code, "% S02: failed scan; S09: failed scan");
            r = app.result();
            [curated, firstStep, original] = runScript(code, "cal", [], [], [], cal);
            testCase.verifyEqual(curated, r.Data);
            testCase.verifyEqual(firstStep, r.SuggestedFirstStep);
            testCase.verifyEqual(original, app.Original);
            testCase.verifyEqual(r.Data, r.Curation.apply(app.Original));

            % A matrix with y and an axis is wrapped as the code wraps it.
            X = d.X;
            y = d.Y;
            axisValues = d.Axis;
            fromMatrix = patworks.app.Data(X, y, Axis=axisValues, Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(fromMatrix));
            fromMatrix.cutRange(1000, 1100);
            fromMatrix.selectSpectra(4);
            fromMatrix.excludeSelected();
            code = fromMatrix.generateCode();
            testCase.verifySubstring(code, "data = patworks.SpectralData(X, Axis=axisValues, Y=y);");
            testCase.verifySubstring(code, "excluded = [""4""];");
            r = fromMatrix.result();
            [curated, firstStep, original] = runScript(code, "data", X, y, axisValues, []);
            testCase.verifyEqual(curated, r.Data);
            testCase.verifyEqual(original, fromMatrix.Original);
            testCase.verifyEmpty(firstStep);
            testCase.verifyEqual(r.Data.X, X(setdiff(1:12, 4), ~(axisValues >= 1000 & axisValues <= 1100)));

            % A bare matrix: no axis, no responses.
            bare = testCase.launch(X, VariableName="spectra");
            bare.cutRange(1, 3);
            code = bare.generateCode();
            testCase.verifySubstring(code, "data = patworks.SpectralData(spectra);");
            testCase.verifyEqual(runScriptBare(code, X), bare.result().Data);
        end

        function dataNamedLikeACurationVariableIsCopied(testCase)
            % The curation lines assign excluded, ids, scan and cut (and the
            % suggested step firstStep): data of that name is copied first.
            base = exampleData();
            ids = ["P1"; "P2"; "P2"; "P3"; "P2"; "P4"; "P5"; "P6"; "P7"; "P8"; "P9"; "P10"];
            d = patworks.SpectralData(base.X, Axis=base.Axis, SampleIDs=ids);
            for name = ["cut", "excluded", "ids", "scan", "firstStep"]
                app = testCase.launch(d, VariableName=name);
                app.cutRange(1400, 1500);   % inside the axis: a column mask, cut
                app.selectSpectra(3);       % one scan of three: ids and scan
                app.excludeSelected("air spectrum");
                app.setView("snv");
                app.useViewAsFirstStep(true);
                code = app.generateCode();
                testCase.verifySubstring(code, name + "Data = " + name + ";");
                testCase.verifySubstring(code, "cut = (" + name + "DataCurated.Axis >= 1400");
                r = app.result();
                [curated, firstStep] = runNamed(code, name, d);
                testCase.verifyEqual(curated, r.Data, name);
                testCase.verifyEqual(firstStep, r.SuggestedFirstStep, name);
            end
            % The bundled data under such a name.
            bundled = patworks.app.Data(VariableName="cut", Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(bundled));
            bundled.cutRange(1400, 1500);
            testCase.verifyEqual(runNamed(bundled.generateCode(), "cut", []), bundled.result().Data);
        end

        function atypicalOrderIsRankedAgainAfterAnExclusion(testCase)
            % Flat spectra at 0, 1, 2 and 10: about the median 1.5 of all
            % four the distances rank 4 1 2 3 (ties in row order), about
            % the median 1 of the first three 4 1 3 2. The raw view draws
            % the same spectra before and after.
            d = patworks.SpectralData([0; 1; 2; 10] * ones(1, 6));
            app = testCase.launch(d);
            app.sortSamples("atypical");
            testCase.verifyEqual(control(app, 'SampleList').ItemsData, [4 1 2 3]);
            app.selectSpectra(4);
            app.excludeSelected("off scale");
            testCase.verifyEqual(app.View, "raw");
            testCase.verifyEqual(control(app, 'SampleList').ItemsData, [4 1 3 2]);
            % As the window opened again, and as one that never saw row 4 in.
            restored = testCase.launch(d, Restore=app.result().Restore);
            testCase.verifyEqual(control(restored, 'SampleList').ItemsData, [4 1 3 2]);
            fresh = testCase.launch(d, Curation=app.Curation);
            fresh.sortSamples("atypical");
            testCase.verifyEqual(control(fresh, 'SampleList').ItemsData, [4 1 3 2]);
            % Undo and taking the scan back rank about all four again.
            app.undo();
            testCase.verifyEqual(control(app, 'SampleList').ItemsData, [4 1 2 3]);
            app.redo();
            testCase.verifyEqual(control(app, 'SampleList').ItemsData, [4 1 3 2]);
            app.includeSamples(d.SampleID(4));
            testCase.verifyEqual(control(app, 'SampleList').ItemsData, [4 1 2 3]);
        end

        function selectionIsNotTakenToOtherData(testCase)
            % Selected spectra are row numbers: on other data they would
            % name (and "Exclude selected" would exclude) other spectra.
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            app.cutRange(1880, 2250);
            app.selectSpectra([3 5]);
            restore = app.result().Restore;
            other = testCase.launch(d.rows(2:60), Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.Selected, zeros(1, 0));
            testCase.verifyEqual(other.Curation, app.Curation);
            same = testCase.launch(d, Restore=restore);
            testCase.verifyEqual(same.Restored, "state+cache");
            testCase.verifyEqual(same.Selected, [3 5]);
        end

        function reopeningWithACurationShowsEveryDecision(testCase)
            d = exampleData();
            first = testCase.launch(d);
            first.cutRange(1900, 2000);
            first.selectSpectra(6);
            first.excludeSelected("air spectrum");
            handed = first.commit();

            again = testCase.launch(d, Curation=handed.Curation);
            testCase.verifyEqual(again.result().Data, handed.Data);
            testCase.verifyFalse(again.IsDirty);
            testCase.verifyEqual(again.Views.Spectra.Excluded, 6);
            testCase.verifyEqual(string(control(again, 'ExcludedList').Items), "S06 — air spectrum");
            testCase.verifyNumElements(control(again, 'CutList').Items, 1);
            % Every decision can be reversed.
            again.includeSamples("S06");
            again.removeCut(1);
            testCase.verifyEqual(again.result().Data, d);

            % A record that does not belong to the data is refused.
            foreign = patworks.Curation().excludeSamples("Nope");
            testCase.verifyError(@() patworks.app.Data(d, Curation=foreign, Visible="off"), ...
                'patworks:curation:UnknownSampleID');
        end

        function invalidRequestsHaveIdentifiers(testCase)
            d = exampleData();
            create = @(varargin) patworks.app.Data(varargin{:}, Visible="off", IdleDelay=Inf);
            testCase.verifyError(@() create(d, Axis=d.Axis), 'patworks:app:AxisWithData');
            testCase.verifyError(@() create(d, d.Y), 'patworks:app:TargetWithData');
            testCase.verifyError(@() create(d.X, Axis=1:3), 'patworks:app:AxisSize');
            testCase.verifyError(@() create(d.X, 1:3), 'patworks:app:TargetSize');
            testCase.verifyError(@() create(d.X(:, 1)), 'patworks:app:TooFewVariables');
            testCase.verifyError(@() create("spectra"), 'patworks:app:DataType');

            app = testCase.launch(d);
            testCase.verifyError(@() app.selectSpectra(13), 'patworks:app:SpectrumIndex');
            testCase.verifyError(@() app.selectSpectra(1.5), 'patworks:app:SpectrumIndex');
            testCase.verifyError(@() app.removeCut(1), 'patworks:app:CutIndex');
            testCase.verifyError(@() app.setView("PCA"), 'patworks:app:UnknownView');
            testCase.verifyError(@() app.sortSamples("random"), 'patworks:app:SortOrder');
            testCase.verifyError(@() app.setGuide(Inf), 'patworks:app:GuideLevel');
            testCase.verifyError(@() app.cutRange(NaN, 3), 'patworks:curation:InvalidRange');
            testCase.verifyFalse(app.CanUndo);
        end

        function useDataFiresCommittedAndPickReturnsIt(testCase)
            d = exampleData();
            app = testCase.launch(d);
            app.cutRange(1900, 2000);
            received = containers.Map('KeyType', 'double', 'ValueType', 'any');
            listener = event.listener(app, 'Committed', @(~, data) recordInto(received, data));
            testCase.addTeardown(@() delete(listener));
            press(control(app, 'Primary'));
            testCase.assertEqual(double(received.Count), 1);
            testCase.verifyEqual(received(1).Result, app.result());
            testCase.verifyFalse(app.IsDirty);
            testCase.verifyEqual(app.Status, ...
                "Handed back the curated data (12 of 12 spectra, 45 of 50 variables). result(app) returns it.");

            previous = patworks.app.internal.AppWindow.pickHook(@(w) cutAndUse(w));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.Data.pick(d, Visible="off", IdleDelay=Inf);
            testCase.verifyEqual(r.Data, d.select(':', ~(d.Axis >= 1000 & d.Axis <= 1100)));
            patworks.app.internal.AppWindow.pickHook(@(w) close(w));
            testCase.verifyEqual(patworks.app.Data.pick(d, Visible="off"), []);
        end

        function aboveTheBudgetEverySpectrumStaysVisible(testCase)
            d = exampleData();
            app = testCase.launch(d, LineBudget=100);   % 600 values > 100
            view = app.Views.Spectra;
            testCase.verifyEqual(view.Mode, "density");
            app.settle();
            testCase.verifyEqual(view.Mode, "lines");
            testCase.verifyEqual(string(control(app, 'AllLines').Visible), "on");

            app.selectSpectra(5);
            app.excludeSelected();
            % The exclusion is shown at once in the density view; the
            % excluded spectrum is a muted line, never hidden.
            testCase.verifyEqual(view.Mode, "density");
            mark = findall(view.Axes, 'Tag', 'PATworksExcludedMark');
            testCase.verifyEqual(mark.YData(~isnan(mark.YData)), d.X(5, :));
            testCase.verifyEqual(sum(view.Density.Counts(:, 1)) > 0, true);
            app.settle();
            testCase.verifyEqual(view.Mode, "lines");
            testCase.verifyEqual(sort(drawnValues(view.Axes)), sort(reshape(d.X(setdiff(1:12, 5), :), 1, [])));
            testCase.verifyEqual(app.Timings.Action(end), "Settled: every line drawn");
        end

        function helpListsTheMouseActions(testCase)
            app = testCase.launch(exampleData());
            app.showHelp(true);
            panel = findall(app.Figure, 'Tag', 'HelpPanel');
            labels = findall(panel, 'Type', 'uilabel');
            text = string(get(labels, 'Text'));
            for gesture = ["Click", "Shift+click", "Shift+drag", "Right-drag", "Esc", "Delete"]
                testCase.verifyTrue(any(text == gesture), gesture);
            end
            testCase.verifyTrue(any(contains(text, "Brush to cut")));
        end

        function closingLeavesNoTimersOrFigures(testCase)
            before = timerfindall('Tag', 'PATworksAppIdle');
            app = patworks.app.Data(exampleData(), Visible="off", LineBudget=100);
            fig = app.Figure;
            app.selectSpectra(1);
            app.excludeSelected();
            expected = app.result();
            code = app.generateCode();
            close(app);
            testCase.verifyFalse(isvalid(fig));
            testCase.verifyEqual(numel(timerfindall('Tag', 'PATworksAppIdle')), numel(before));
            % The app stays for its result and code; changes need the window.
            testCase.assertTrue(isvalid(app));
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(app.result(), expected);
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyEqual(app.Curation, expected.Curation);
            testCase.verifyError(@() app.selectSpectra(2), 'patworks:app:Closed');
            testCase.verifyError(@() app.cutRange(1100, 1200), 'patworks:app:Closed');
            testCase.verifyError(@() app.showAllLines(true), 'patworks:app:Closed');
            testCase.verifyError(@() app.setCutMode(true), 'patworks:app:Closed');
            testCase.verifyError(@() app.undo(), 'patworks:app:Closed');
            testCase.verifyEqual(app.result(), expected);
            delete(app);
        end

        function closingWithTheCloseButtonKeepsTheResult(testCase)
            app = patworks.app.Data(exampleData(), Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(app));
            summary = control(app, 'Summary');
            testCase.verifyEqual(string(summary.Text), "example  ·  12 spectra × 50 variables");
            app.cutRange(1100, 1200);
            expected = app.result();
            % Short enough for the sidebar at 1024 x 768; the tooltip in full.
            kept = expected.Data.NumVariables;
            testCase.verifyEqual(string(summary.Text), "example  ·  12 × 50  →  12 × " + kept);
            testCase.verifyEqual(string(summary.Tooltip), ...
                "example: 12 spectra × 50 variables, curated to 12 spectra × " + kept + " variables");
            code = app.generateCode();
            window = app.Figure;
            window.CloseRequestFcn(window, []);   % hidden: closes without asking
            testCase.verifyFalse(isvalid(window));
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(app.result(), expected);
            testCase.verifyEqual(app.generateCode(), code);
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Data(varargin{:}, Visible="off", IdleDelay=Inf);
            testCase.addTeardown(@() closeApp(app));
        end
    end
end

function d = exampleData(withOutlier)
    % Twelve smooth spectra on 50 points, 8 calibration and 4 test; no
    % random numbers. WITHOUTLIER adds an offset to spectrum 7.
    if nargin < 1
        withOutlier = false;
    end
    axisValues = linspace(1000, 2000, 50);
    sample = (1:12).';
    X = (1 + 0.1 * sample) .* exp(-((axisValues - 1400) / 120) .^ 2) + ...
        (0.5 + 0.3 * cos(sample)) .* exp(-((axisValues - 1750) / 80) .^ 2) + 0.02 * sample;
    if withOutlier
        X(7, :) = X(7, :) + 3;
    end
    roles = [repmat("calibration", 8, 1); repmat("test", 4, 1)];
    d = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
        Y=0.5 * sample, ResponseNames="API", SampleIDs=compose("S%02d", sample), ...
        Samples=table(roles, 'VariableNames', {'Role'}), Name="example");
end

function value = decisions(r)
    % The result without its Restore (which keeps the view as well).
    value = rmfield(r, 'Restore');
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end

function target = control(app, tag)
    target = findall(app.Figure, 'Tag', tag);
end

function press(button, value)
    % A push button, or a state button or check box set to VALUE.
    if nargin > 1
        button.Value = value;
        button.ValueChangedFcn(button, []);
    else
        button.ButtonPushedFcn(button, []);
    end
end

function key(app, name, modifiers)
    if nargin < 3
        modifiers = {};
    end
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end

function recordInto(store, data)
    store(double(store.Count) + 1) = data;
end

function cutAndUse(app)
    app.cutRange(1000, 1100);
    app.commit();
end

function values = drawnValues(ax)
    % Vertices of the spectrum line objects, without the NaN separators.
    lines = findall(ax, 'Tag', 'PATworksSpectra');
    values = zeros(1, 0);
    for k = numel(lines):-1:1
        y = lines(k).YData;
        values = [values, y(~isnan(y))]; %#ok<AGROW>
    end
end

function values = allDrawn(view)
    % Every drawn spectrum value, sorted: the cohort lines and the muted
    % line of the excluded spectra.
    mark = findall(view.Axes, 'Tag', 'PATworksExcludedMark');
    values = [drawnValues(view.Axes), mark.YData(~isnan(mark.YData))];
    values = sort(values);
end

function value = listValue(list)
    value = list.Value;
    if iscell(value)
        value = cell2mat(value);
    end
    value = reshape(double(value), 1, []);
end

function setListValue(list, value)
    try
        list.Value = value;
    catch
        list.Value = num2cell(value);
    end
end

function text = legendText(view)
    lgd = view.Axes.Legend;
    text = reshape(string(lgd.String), 1, []);
end

function [curated, firstStep, original] = runScript(code, name, X, y, axisValues, cal) %#ok<INUSD>
    % Run generated code on the names it documents.
    firstStep = [];
    data = []; %#ok<NASGU>
    eval(code);
    curated = eval(name + "Curated");
    original = eval(name);
end

function [curated, firstStep] = runNamed(code, name, source) %#ok<INUSD>
    % Run generated code on SOURCE held in a variable called NAME, which
    % the code copies to NAME + "Data" first.
    firstStep = [];
    eval(name + " = source;");
    eval(code);
    curated = eval(name + "DataCurated");
end

function curated = runScriptBare(code, spectra) %#ok<INUSD>
    eval(code);
    curated = dataCurated;
end
