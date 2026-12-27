classdef AppCVSchemeTest < matlab.unittest.TestCase
    %AppCVSchemeTest - The CV-scheme window hands back makeSplits splits and reports leakage
    %   The window is driven through its methods, its controls' callbacks
    %   and its key handler, always hidden. Every scheme must be identical
    %   (isequal) to makeSplits called with the same options and to the
    %   result of its generated code.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensTheBundledBeerCalibrationRows(testCase)
            app = patworks.app.CVScheme(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | CV scheme");
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use splits");
            % The shared default of the app windows: venetian blinds, 5 splits.
            testCase.verifyEqual(app.Method, "venetian");
            testCase.verifyEqual(app.NumRows, 40);
            expected = patworks.modelSelection.makeSplits(40, Method="venetian", NumFolds=5);
            testCase.verifyEqual(app.result().Splits, expected);
            code = app.generateCode();
            testCase.verifySubstring(code, "data = patworks.datasets.load(""beer"");");
            testCase.verifySubstring(code, "cal = data.role(""calibration"");");
            testCase.verifyEqual(runScript(code, []), expected);
            % The map has one column per split and one row per sample.
            image = findall(app.Figure, 'Tag', 'SplitMap');
            testCase.verifySize(image.CData, [40 5]);
            testCase.verifyEqual(sort(unique(image.CData)).', uint8([1 2]));
            testCase.verifyEqual(height(app.Timings), 1);
            testCase.verifyEqual(app.Checks.TestSizes, [8; 8; 8; 8; 8]);
            testCase.verifyEqual(string(control(app, 'Summary3_2').Text), "5 · every row tested once");
        end

        function everyMethodIsMakeSplitsAndItsCode(testCase)
            d = exampleData();
            app = testCase.launch(d, Groups="Batch");
            cal = d.role("calibration");
            batch = cal.Samples.Batch;
            classes = cal.Samples.Class;
            cases = { ...
                @() app.setMethod("kfold"), {'Method', 'kfold', 'NumFolds', 5, 'Seed', 2300, 'Groups', batch}
                @() app.keepGroupsTogether(false), {'Method', 'kfold', 'NumFolds', 5, 'Seed', 2300}
                @() app.setOption("NumRepeats", 3), {'Method', 'kfold', 'NumFolds', 5, 'NumRepeats', 3, 'Seed', 2300}
                @() app.setMethod("random"), {'Method', 'random', 'NumFolds', 5, 'NumRepeats', 3, 'Seed', 2300}
                @() app.setClasses("Class"), {'Method', 'random', 'NumFolds', 5, 'NumRepeats', 3, 'Seed', 2300, 'Labels', classes}
                @() app.setMethod("stratified"), {'Method', 'stratified', 'NumFolds', 5, 'NumRepeats', 3, 'Seed', 2300, 'Labels', classes}
                @() app.setOption("Seed", 7), {'Method', 'stratified', 'NumFolds', 5, 'NumRepeats', 3, 'Seed', 7, 'Labels', classes}
                @() app.setMethod("venetian"), {'Method', 'venetian', 'NumFolds', 5, 'Labels', classes}
                @() app.setOption("BlockSize", 2), {'Method', 'venetian', 'NumFolds', 5, 'BlockSize', 2, 'Labels', classes}
                @() app.setMethod("contiguous"), {'Method', 'contiguous', 'NumFolds', 5, 'Labels', classes}
                @() app.setClasses(""), {'Method', 'contiguous', 'NumFolds', 5}
                @() app.setMethod("group"), {'Method', 'group', 'NumFolds', 5, 'NumRepeats', 3, 'Seed', 7, 'Groups', batch}
                @() app.setMethod("loo"), {'Method', 'loo'}
                @() app.keepGroupsTogether(true), {'Method', 'loo', 'Groups', batch}
                @() app.setMethod("holdout"), {'Method', 'holdout', 'NumRepeats', 3, 'TestFraction', 0.2, 'Seed', 7, 'Groups', batch}
                @() app.setOption("TestFraction", 0.35), {'Method', 'holdout', 'NumRepeats', 3, 'TestFraction', 0.35, 'Seed', 7, 'Groups', batch}
                @() app.setMethod("time"), {'Method', 'time', 'NumFolds', 5}
                @() app.setOption("NumFolds", 3), {'Method', 'time', 'NumFolds', 3}
                @() app.setOption("Gap", 1), {'Method', 'time', 'NumFolds', 3, 'Gap', 1}
                @() app.setOption("InitialTrainSize", 6), {'Method', 'time', 'NumFolds', 3, 'InitialTrainSize', 6, 'Gap', 1}
                @() app.setOption("TestSize", 3), {'Method', 'time', 'NumFolds', 3, 'InitialTrainSize', 6, 'TestSize', 3, 'Gap', 1}
                @() app.setMethod("group-time"), {'Method', 'group-time', 'NumFolds', 3, 'InitialTrainSize', 1, 'TestSize', 1, 'Gap', 1, 'Groups', batch}};
            for k = 1:size(cases, 1)
                if k == size(cases, 1)
                    app.setOption("InitialTrainSize", 1);
                    app.setOption("TestSize", 1);
                end
                cases{k, 1}();
                expected = patworks.modelSelection.makeSplits(cal.NumSamples, cases{k, 2}{:});
                testCase.verifyEqual(app.result().Splits, expected, "Case " + k);
                testCase.verifyEqual(runScript(app.generateCode(), d), expected, "Code of case " + k);
            end
            testCase.verifySubstring(app.generateCode(), "Groups=cal.Samples.Batch");
            % Gap rows are drawn in their own colour.
            image = findall(app.Figure, 'Tag', 'SplitMap');
            testCase.verifyTrue(any(image.CData(:) == 3));
            testCase.verifyEqual(string(app.Graphics.Spread.XLabel.String), "Fold (training before test)");
        end

        function groupsSplitAcrossTrainingAndTestAreFlagged(testCase)
            d = exampleData();
            app = testCase.launch(d, Method="kfold", Groups="Batch", KeepGroupsTogether=false, SortBy="group");
            checks = app.Checks;
            testCase.verifyNotEmpty(checks.LeakingGroups);
            testCase.verifyGreaterThan(sum(checks.GroupLeaksPerSplit), 0);
            T = patworks.app.internal.AppTheme;
            verdict = control(app, 'Verdict');
            testCase.verifySubstring(string(verdict.Text), "Leakage: ");
            testCase.verifySubstring(string(verdict.Text), "Keep groups together");
            testCase.verifyEqual(verdict.FontColor, T.Error, 'AbsTol', 1e-12);
            strip = findall(app.Figure, 'Tag', 'LeakStrip');
            testCase.verifyTrue(any(isfinite(strip.YData)));
            testCase.verifyLessThan(app.Graphics.Map.XLim(1), 0.5);
            legendText = string(app.Graphics.MapLegend.String);
            testCase.verifyTrue(any(startsWith(legendText, "Leaking rows · ")));
            testCase.verifyEqual(legendText(1:2), ["Training", "Test"]);
            testCase.verifyFalse(any(legendText == "Gap"), 'A k-fold design has no gap rows.');
            testCase.verifySubstring(app.generateCode(), "Seed=2300");
            % The checkbox keeps them together: no leak left.
            press(control(app, 'KeepGroups'), true);
            testCase.verifyTrue(app.KeepGroups);
            testCase.verifyEmpty(app.Checks.LeakingGroups);
            testCase.verifyEqual(string(verdict.Text), ...
                "No leakage found: no group and no replicate SampleID is in training and test of one split.");
            testCase.verifyTrue(all(isnan(strip.YData)));
            testCase.verifyEqual(app.Graphics.Map.XLim, [0.5 5.5]);
            testCase.verifySubstring(string(control(app, 'Summary6_2').Text), "none split");
        end

        function replicateScansAreCheckedByTheirSampleID(testCase)
            d = exampleData(true);   % pairs of replicate scans share a SampleID
            app = testCase.launch(d, Groups="");   % no groups: the check finds the leak
            testCase.verifyEqual(app.Method, "venetian");
            testCase.verifyTrue(app.Checks.Replicates);
            testCase.verifyNotEmpty(app.Checks.LeakingSampleIDs);
            testCase.verifySubstring(string(control(app, 'Verdict').Text), ...
                "so cross-validation will look better than it is; group the folds by SampleID.");
            testCase.verifySubstring(string(control(app, 'Summary7_2').Text), "SampleIDs in training and test");
            app.setGroups("SampleID");
            testCase.verifyEmpty(app.Checks.LeakingSampleIDs);
            testCase.verifyEqual(string(control(app, 'Summary7_2').Text), "replicates kept together");
            testCase.verifyEqual(runScript(app.generateCode(), d), app.result().Splits);
        end

        function replicatesAreKeptTogetherByDefault(testCase)
            % No Method and no Groups: the shared default design keeps the
            % scans of one SampleID in one fold.
            d = exampleData(true);
            app = testCase.launch(d);
            testCase.verifyEqual(app.Method, "venetian");
            testCase.verifyEqual(app.Groups, "SampleID");
            testCase.verifyTrue(app.KeepGroups);
            cal = d.role("calibration");
            expected = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", ...
                NumFolds=5, Groups=cal.Samples.SampleID);
            testCase.verifyEqual(app.result().Splits, expected);
            testCase.verifyEmpty(app.Checks.LeakingSampleIDs);
            code = app.generateCode();
            testCase.verifySubstring(code, "Groups=cal.Samples.SampleID");
            testCase.verifyEqual(runScript(code, d), expected);
            % A method given: no groups are chosen for you.
            other = testCase.launch(d, Method="kfold");
            testCase.verifyEqual(other.Groups, "");
        end

        function theDefaultIsTheSharedDesignOnSmallData(testCase)
            % Four specimens scanned in triplicate: 4 splits, as Model,
            % VariableSelection and Classification open (defaultSplits).
            sample = (1:12).';
            axisValues = linspace(1000, 2000, 20);
            X = (1 + 0.1 * sample) .* exp(-((axisValues - 1400) / 120) .^ 2);
            ids = compose("P%d", ceil(sample / 3));
            classes = categorical([repmat("a", 3, 1); repmat("b", 9, 1)]);
            d = patworks.SpectralData(X, Axis=axisValues, Y=sample, SampleIDs=ids, ...
                Samples=table(classes, 'VariableNames', {'Class'}), Name="small");
            app = testCase.launch(d);
            design = patworks.app.internal.defaultSplits(12, SampleIDs=d.SampleID);
            testCase.verifyEqual(app.Settings.NumFolds, 4);
            testCase.verifyEqual(app.Groups, "SampleID");
            testCase.verifyEqual(app.result().Splits, design.Splits);
            testCase.verifyEqual(runScript(app.generateCode(), d), design.Splits);
            % A class of three samples (no replicates): 3 splits, by class.
            single = patworks.SpectralData(X, Axis=axisValues, Y=sample, ...
                Samples=table(classes, 'VariableNames', {'Class'}), Name="classes");
            app = testCase.launch(single, Classes="Class");
            design = patworks.app.internal.defaultSplits(12, SampleIDs=single.SampleID, ...
                Classes=single.Samples.Class);
            testCase.verifyEqual(app.Settings.NumFolds, 3);
            testCase.verifyEqual(app.Groups, "");
            testCase.verifyEqual(app.result().Splits, design.Splits);
            % NumFolds given is kept.
            app = testCase.launch(d, NumFolds=2);
            testCase.verifyEqual(app.Settings.NumFolds, 2);
        end

        function aVectorWithReplicateSampleIDsIsGroupedByDefault(testCase)
            % CVScheme(y, SampleIDs=ids) opens the shared default: grouped by
            % the IDs, which the code names sampleIDs.
            y = (1:12).';
            sampleIDs = repelem((1:4).', 3);
            app = testCase.launch(y, SampleIDs=sampleIDs);
            design = patworks.app.internal.defaultSplits(12, SampleIDs=sampleIDs);
            testCase.verifyEqual(app.Groups, "sampleIDs");
            testCase.verifyEqual(app.Settings.NumFolds, 4);
            testCase.verifyEqual(app.result().Splits, design.Splits);
            testCase.verifyEmpty(app.Checks.LeakingSampleIDs);
            code = app.generateCode();
            testCase.verifySubstring(code, "Groups=sampleIDs");
            testCase.verifyTrue(isequal(app.result().Splits, runSampleIDScript(code, y, sampleIDs)));
            testCase.verifyTrue(ismember("sampleIDs", string(control(app, 'Groups').Items)), ...
                'The IDs can be chosen under Groups.');
            % Without repeats nothing is grouped.
            plain = testCase.launch(y, SampleIDs=(1:12).');
            testCase.verifyEqual(plain.Groups, "");
            testCase.verifyEqual(plain.Settings.NumFolds, 5);
        end

        function closingKeepsTheResultAndRefusesChanges(testCase)
            d = exampleData();
            app = testCase.launch(d);
            app.setOption("NumFolds", 3);
            expected = app.result().Splits;
            code = app.generateCode();
            close(app);
            testCase.assertTrue(isvalid(app));
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(app.result().Splits, expected);
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyEqual(app.Method, "venetian");
            testCase.verifyError(@() app.setMethod("kfold"), 'patworks:app:Closed');
            testCase.verifyError(@() app.sortRows("y"), 'patworks:app:Closed');
            testCase.verifyError(@() app.holdForCompare(), 'patworks:app:Closed');
            testCase.verifyError(@() app.undo(), 'patworks:app:Closed');
            testCase.verifyEqual(app.result().Splits, expected);
        end

        function rowsAndCohorts(testCase)
            d = exampleData();
            app = testCase.launch(d);
            testCase.verifyEqual(app.Rows, "calibration");
            testCase.verifyEqual(app.NumRows, 18);
            testCase.verifyEqual(string(control(app, 'Rows').Parent.Visible), "on");
            setDropdown(control(app, 'Rows'), 'all');
            testCase.verifyEqual(app.Rows, "all");
            testCase.verifyEqual(app.NumRows, 24);
            testCase.verifyEqual(app.Checks.CohortNames, ["Calibration", "Test"]);
            testCase.verifyEqual(sum(app.Checks.TestCohorts, 'all'), 24);
            testCase.verifySubstring(string(control(app, 'Summary9_2').Text), "Calibration ");
            code = app.generateCode();
            testCase.verifyFalse(contains(code, "role("));
            testCase.verifySubstring(code, "makeSplits(data.NumSamples");
            testCase.verifyEqual(runScript(code, d), app.result().Splits);
            testCase.verifySubstring(string(app.Graphics.Map.Subtitle.String), "24 rows (every role)");
            app.undo();
            testCase.verifyEqual(app.NumRows, 18);
            testCase.verifyError(@() app.setRows("test"), 'patworks:app:Rows');
        end

        function undoRedoAndTheViewIsNotAChange(testCase)
            d = exampleData();
            app = testCase.launch(d);
            first = app.result().Splits;
            app.setOption("NumFolds", 3);
            testCase.verifyTrue(app.IsDirty);
            testCase.verifyNumElements(app.result().Splits, 3);
            app.sortRows("y");
            testCase.verifyEqual(app.SortBy, "y");
            app.undo();
            testCase.verifyEqual(app.result().Splits, first);
            testCase.verifyFalse(app.IsDirty, 'Back at the opened scheme: nothing to hand back.');
            app.redo();
            testCase.verifyNumElements(app.result().Splits, 3);
            key(app, 'z', {'control'});
            testCase.verifyEqual(app.result().Splits, first);
            key(app, 'z', {'control', 'shift'});
            testCase.verifyNumElements(app.result().Splits, 3);
            % The same with Command (an iPad or Mac keyboard).
            key(app, 'z', {'command'});
            testCase.verifyEqual(app.result().Splits, first);
            key(app, 'y', {'command'});
            testCase.verifyNumElements(app.result().Splits, 3);
            % Undo recalls the cached scheme: the compute time is (almost) nothing.
            testCase.verifyEqual(app.Timings.Action(end), "Redo");
        end

        function aRejectedSettingLeavesTheSchemeAsItWas(testCase)
            d = exampleData();
            app = testCase.launch(d);
            before = app.result().Splits;
            testCase.verifyError(@() app.setOption("NumFolds", 100), 'patworks:modelSelection:InvalidSplitSettings');
            testCase.verifyEqual(app.result().Splits, before);
            % Through the settings form: reported under it and in the status bar.
            folds = control(app, 'option:NumFolds');
            folds.Value = 100;
            folds.ValueChangedFcn(folds, []);
            testCase.verifySubstring(app.Status, "Not applied");
            testCase.verifyNotEmpty(app.result().Splits);
            testCase.verifyEqual(app.result().Splits, before);
            folds = control(app, 'option:NumFolds');
            folds.Value = 4;
            folds.ValueChangedFcn(folds, []);
            testCase.verifyNumElements(app.result().Splits, 4);
            testCase.verifyError(@() app.setOption("Folds", 3), 'patworks:app:UnknownOption');
            testCase.verifyError(@() app.setMethod("bootstrap"), 'patworks:app:Method');
            testCase.verifyError(@() app.setMethod("supplied"), 'patworks:app:NoSuppliedSplits');
            testCase.verifyError(@() app.setMethod("group"), 'patworks:app:NeedsGroups');
            testCase.verifyError(@() app.setMethod("stratified"), 'patworks:app:NeedsClasses');
            testCase.verifyError(@() app.setGroups("Nope"), 'patworks:app:Groups');
            testCase.verifyError(@() app.setClasses("Nope"), 'patworks:app:Classes');
            testCase.verifyError(@() app.sortRows("random"), 'patworks:app:SortBy');
            testCase.verifyError(@() app.sortRows("group"), 'patworks:app:SortBy');
        end

        function controlsCallTheMethods(testCase)
            d = exampleData();
            app = testCase.launch(d, Time="Time");
            setDropdown(control(app, 'Groups'), 'Batch');
            testCase.verifyEqual(app.Groups, "Batch");
            testCase.verifyEqual(string(control(app, 'KeepGroups').Enable), "on");
            setDropdown(control(app, 'Method'), 'group');
            testCase.verifyEqual(app.Method, "group");
            testCase.verifyEqual(string(control(app, 'KeepGroups').Enable), "off");
            testCase.verifyTrue(control(app, 'KeepGroups').Value);
            testCase.verifyEqual(string(control(app, 'Classes').Enable), "off");
            setDropdown(control(app, 'Method'), 'stratified');   % needs classes: not applied
            testCase.verifySubstring(app.Status, "Not applied");
            testCase.verifyEqual(app.Method, "group");
            testCase.verifyEqual(string(control(app, 'Method').Value), "group");
            setDropdown(control(app, 'Method'), 'kfold');
            setDropdown(control(app, 'Classes'), 'Class');
            testCase.verifyEqual(app.Classes, "Class");
            setDropdown(control(app, 'SortBy'), 'group');
            testCase.verifyEqual(app.SortBy, "group");
            lines = findall(app.Figure, 'Tag', 'GroupSeparators');
            testCase.verifyTrue(any(isfinite(lines.YData)));
            testCase.verifySubstring(string(app.Graphics.Map.YLabel.String), "grouped by Batch");
            testCase.verifyNumElements(app.Graphics.Map.YTickLabel, numel(unique(d.role("calibration").Samples.Batch)));
            % Dropping the groups also drops the group order.
            setDropdown(control(app, 'Groups'), '(none)');
            testCase.verifyEqual(app.Groups, "");
            testCase.verifyEqual(app.SortBy, "row");
            setDropdown(control(app, 'SortBy'), 'fold');
            testCase.verifyEqual(app.SortBy, "fold");
            image = findall(app.Figure, 'Tag', 'SplitMap');
            [~, firstTest] = max(image.CData == 2, [], 2);
            testCase.verifyTrue(issorted(firstTest), 'Sorted by test fold: a staircase.');
            testCase.verifyEqual(string(control(app, 'Verdict').Text), ...
                "No groups to check: choose the batch or specimen column under Groups.");
            setDropdown(control(app, 'SortBy'), 'time');
            testCase.verifyEqual(app.SortBy, "time");
            testCase.verifySubstring(string(app.Graphics.Map.YLabel.String), "sorted by time");
        end

        function holdAndCompareTwoSchemes(testCase)
            d = exampleData();
            app = testCase.launch(d, Method="kfold", Groups="Batch", KeepGroupsTogether=false);
            testCase.verifyEqual(string(control(app, 'ClearCompare').Enable), "off");
            press(control(app, 'HoldCompare'));
            testCase.verifyNotEmpty(app.Held);
            testCase.verifyFalse(app.CanUndo, 'Holding is a view, not a change.');
            testCase.verifySubstring(string(control(app, 'Summary1_3').Text), "Held · k-fold · 5 folds");
            testCase.verifySubstring(string(control(app, 'Summary6_3').Text), "split across training and test");
            app.setMethod("group");
            testCase.verifySubstring(string(control(app, 'Summary6_2').Text), "none split");
            testCase.verifySubstring(string(control(app, 'Summary6_3').Text), "split across training and test");
            press(control(app, 'ClearCompare'));
            testCase.verifyEmpty(app.Held);
            testCase.verifyEqual(string(control(app, 'Summary2_3').Text), "");
        end

        function suppliedSplitsAreKeptAndReproduced(testCase)
            d = exampleData();
            cal = d.role("calibration");
            n = cal.NumSamples;
            designs = { ...
                patworks.modelSelection.makeSplits(n, Method="contiguous", NumFolds=3), "predefined"
                patworks.modelSelection.makeSplits(n, Method="kfold", NumFolds=4, Seed=11), "partition"
                patworks.modelSelection.makeSplits(n, Method="holdout", NumRepeats=2, Seed=3), "general"
                patworks.modelSelection.makeSplits(n, Method="kfold", NumRepeats=2, Seed=3), "general"
                patworks.modelSelection.makeSplits(n, Method="group-time", NumFolds=2, ...
                    Groups=cal.Samples.Batch, Gap=1), "general"};
            for k = 1:size(designs, 1)
                splits = designs{k, 1};
                app = testCase.launch(d, Splits=splits);
                testCase.verifyEqual(app.Method, "supplied");
                testCase.verifyEqual(app.result().Splits, splits, "Design " + k);
                code = app.generateCode();
                testCase.verifyEqual(runScript(code, d), splits, "Code of design " + k);
                if designs{k, 2} == "predefined"
                    testCase.verifySubstring(code, "Method=""predefined"", FoldIDs=foldIDs");
                end
                testCase.verifyEqual(string(app.Graphics.Map.Title.String), "Splits · supplied");
                % Another method, and back.
                app.setMethod("venetian");
                testCase.verifyEqual(app.result().Splits, patworks.modelSelection.makeSplits(n, ...
                    Method="venetian", NumFolds=5));
                setDropdown(control(app, 'Method'), 'supplied');
                testCase.verifyEqual(app.result().Splits, splits);
                close(app);
            end
            % Rows of another size, or not a split struct.
            testCase.verifyError(@() patworks.app.CVScheme(d, Splits=patworks.modelSelection.makeSplits(30), ...
                Visible="off"), 'patworks:app:Splits');
            testCase.verifyError(@() patworks.app.CVScheme(d, Splits=struct('Train', 1), ...
                Visible="off"), 'patworks:app:Splits');
            testCase.verifyError(@() patworks.app.CVScheme(d, Splits=42, Visible="off"), 'patworks:app:Splits');
            bad = rmfield(designs{4, 1}, 'Fold');
            testCase.verifyError(@() patworks.app.CVScheme(d, Splits=bad, Visible="off"), 'patworks:app:Splits');
            app = testCase.launch(d, Splits=designs{1, 1});
            testCase.verifyError(@() app.setRows("all"), 'patworks:app:Splits');
        end

        function aVectorOfResponsesWithGroupsIDsAndTime(testCase)
            y = [5 3 8 1 9 2 7 4 6 10 12 11].';
            groups = repelem(["A"; "B"; "C"; "D"; "E"; "F"], 2);
            ids = repelem((1:6).', 2);
            time = (12:-1:1).';
            app = patworks.app.CVScheme(y, Groups=groups, SampleIDs=ids, Time=time, ...
                Method="group", NumFolds=3, Visible="off");
            testCase.addTeardown(@() closeApp(app));
            expected = patworks.modelSelection.makeSplits(12, Method="group", NumFolds=3, ...
                Seed=2300, Groups=groups);
            testCase.verifyEqual(app.result().Splits, expected);
            code = app.generateCode();
            testCase.verifySubstring(code, "makeSplits(numel(y), Method=""group""");
            testCase.verifyEqual(runVectorScript(code, y, groups), expected);
            testCase.verifyTrue(app.Checks.Replicates);
            testCase.verifyEmpty(app.Checks.LeakingSampleIDs);
            testCase.verifySubstring(string(control(app, 'Summary').Text), "y · 12 values");
            % Time designs check the time order.
            app.setMethod("time");
            testCase.verifyFalse(app.Checks.InTimeOrder);
            testCase.verifySubstring(string(control(app, 'Verdict').Text), "not in time order (time)");
            testCase.verifyEqual(string(control(app, 'KeepGroups').Enable), "off");
            app.sortRows("time");
            image = findall(app.Figure, 'Tag', 'SplitMap');
            testCase.verifyEqual(image.CData(1, :), codesOf(app.result().Splits, 12), 'Row 12 is the earliest.');
            app.sortRows("y");
            % A click on the map names the sample and its role there; it
            % acts on release, and a drag (it pans) names nothing.
            before = app.Status;
            image.ButtonDownFcn(image, struct('IntersectionPoint', [1 1 0]));
            testCase.verifyEqual(app.Status, before, 'Nothing on press.');
            try
                start = double(app.Figure.CurrentPoint);
                app.Figure.CurrentPoint = start + [20 0];
                moved = norm(double(app.Figure.CurrentPoint) - start) > 3;
            catch
                moved = false;   % CurrentPoint not settable here: the drag check is skipped
            end
            app.Figure.WindowButtonUpFcn(app.Figure, []);
            testCase.verifyEmpty(app.Figure.WindowButtonUpFcn, 'The release restores the callback.');
            if moved
                testCase.verifyEqual(app.Status, before, 'A drag names nothing.');
            end
            clickOn(app, image, [1 1 0]);
            testCase.verifySubstring(app.Status, "2 · row 4 · y = 1 · groups B · split 1: test");
            clickOn(app, image, [99 1 0]);
            testCase.verifySubstring(app.Status, "split 1");
            % Bad vectors.
            testCase.verifyError(@() patworks.app.CVScheme(y, Groups=groups(1:3), Visible="off"), ...
                'patworks:app:Groups');
            testCase.verifyError(@() patworks.app.CVScheme(y, SampleIDs=1:3, Visible="off"), ...
                'patworks:app:SampleIDs');
            testCase.verifyError(@() patworks.app.CVScheme(y, Curation=patworks.Curation().excludeSamples("1"), ...
                Visible="off"), 'patworks:app:Curation');
            testCase.verifyError(@() patworks.app.CVScheme("abc", Visible="off"), 'patworks:app:Data');
            testCase.verifyError(@() patworks.app.CVScheme([1 2i], Visible="off"), 'patworks:app:Data');
        end

        function excludedScansAreInNoSplit(testCase)
            d = exampleData();
            curation = patworks.Curation().excludeSamples(["S02" "S05"], Reason="failed scan");
            app = testCase.launch(d, Curation=curation, Groups="Batch", Method="kfold");
            curated = curation.apply(d).role("calibration");
            testCase.verifyEqual(app.NumRows, curated.NumSamples);
            expected = patworks.modelSelection.makeSplits(curated.NumSamples, Method="kfold", ...
                NumFolds=5, Seed=2300, Groups=curated.Samples.Batch);
            testCase.verifyEqual(app.result().Splits, expected);
            code = app.generateCode();
            testCase.verifySubstring(code, "cal = dataCurated.role(""calibration"");");
            testCase.verifyEqual(runScript(code, d), expected);
            testCase.verifySubstring(string(app.Graphics.Map.Subtitle.String), "2 excluded scans in no split");
            testCase.verifyError(@() testCase.launch(d, SampleIDs=1:24), 'patworks:app:SampleIDs');
            testCase.verifyError(@() testCase.launch(d, Groups="Nope"), 'patworks:app:Groups');
            testCase.verifyError(@() testCase.launch(d, Time=3), 'patworks:app:Time');
        end

        function dataWithoutResponsesOrRoles(testCase)
            d = exampleData();
            plain = patworks.SpectralData(d.X, Samples=d.Samples(:, {'Batch'}));
            app = testCase.launch(plain, Rows="all");
            testCase.verifyEqual(app.Rows, "calibration");
            testCase.verifyEqual(app.NumRows, 24);
            testCase.verifyEqual(string(control(app, 'Rows').Parent.Visible), "off");
            testCase.verifyEqual(string(app.Graphics.Prompt.Visible), "on");
            testCase.verifyEqual(string(app.Graphics.SpreadLegend.Visible), "off");
            testCase.verifyEqual(string(control(app, 'Summary8_2').Text), "no y");
            testCase.verifyError(@() app.sortRows("y"), 'patworks:app:SortBy');
            testCase.verifyError(@() app.sortRows("time"), 'patworks:app:SortBy');
            testCase.verifyEqual(runScript(app.generateCode(), plain), app.result().Splits);
            testCase.verifySubstring(app.generateCode(), "makeSplits(data.NumSamples");
        end

        function manySplitsStayReadable(testCase)
            stream = RandStream('mt19937ar', 'Seed', 5);
            y = randn(stream, 300, 1);
            app = patworks.app.CVScheme(y, Method="kfold", NumFolds=10, NumRepeats=3, Visible="off");
            testCase.addTeardown(@() closeApp(app));
            testCase.verifyNumElements(app.result().Splits, 30);
            testCase.verifyNumElements(app.Graphics.Map.XTick, 10);
            testCase.verifyEqual(string(app.Graphics.Spread.XLabel.String), "Repeat · fold");
            % 300 rows on fewer pixel rows: the info line says so.
            testCase.verifySubstring(string(app.Graphics.Map.Subtitle.String), "zoom in for single rows");
            separators = findall(app.Figure, 'Tag', 'RepeatSeparators');
            testCase.verifyEqual(separators.XData(~isnan(separators.XData)), [10.5 10.5 20.5 20.5]);
            testCase.verifySubstring(string(control(app, 'Summary3_2').Text), "every row tested 3×");
            testCase.verifySubstring(string(control(app, 'Summary5_2').Text), "(mean 30)");
            app.setMethod("holdout");
            testCase.verifySubstring(string(control(app, 'Summary3_2').Text), "rows never tested");
            testCase.verifyEqual(string(app.Graphics.Spread.XLabel.String), "Repeat · fold");
            app.setMethod("loo");
            testCase.verifyNumElements(app.result().Splits, 300);
            testCase.verifyEqual(string(app.Graphics.Spread.XLabel.String), "Split (one left out)");
        end

        function linesBetweenGroupsNeverCoverTheMap(testCase)
            % 21 groups on a map of about 200 px: white lines hid the rows.
            app = patworks.app.CVScheme((1:84).', Groups=repelem((1:21).', 4), KeepGroupsTogether=false, ...
                Method="kfold", SortBy="group", Visible="off");
            testCase.addTeardown(@() closeApp(app));
            testCase.verifyEqual(app.SortBy, "group");
            lines = findall(app.Figure, 'Tag', 'GroupSeparators');
            testCase.verifyFalse(any(isfinite(lines.YData)));
            app = patworks.app.CVScheme((1:80).', Groups=repelem((1:20).', 4), KeepGroupsTogether=false, ...
                Method="kfold", SortBy="group", Visible="off");
            testCase.addTeardown(@() closeApp(app));
            lines = findall(app.Figure, 'Tag', 'GroupSeparators');
            testCase.verifyEqual(nnz(isfinite(lines.YData)), 2 * 19);
            % The median lies under the test rows, and the range is named.
            order = string(get(allchild(app.Graphics.Spread), 'Tag'));   % the topmost first
            testCase.verifyLessThan(find(order == "TestValues"), find(order == "TestMedians"));
            testCase.verifyTrue(ismember("Test range", string(app.Graphics.SpreadLegend.String)));
            % With many rows per split they hid it: then it lies over them.
            app = patworks.app.CVScheme((1:200).', Method="kfold", NumFolds=5, Visible="off");
            testCase.addTeardown(@() closeApp(app));
            order = string(get(allchild(app.Graphics.Spread), 'Tag'));
            testCase.verifyLessThan(find(order == "TestMedians"), find(order == "TestValues"));
            app.setMethod("loo");
            order = string(get(allchild(app.Graphics.Spread), 'Tag'));
            testCase.verifyLessThan(find(order == "TestValues"), find(order == "TestMedians"));
        end

        function theShareHeldOutIsShownPerSplit(testCase)
            y = (1:40).';
            groups = repelem((1:8).', 5);
            app = patworks.app.CVScheme(y, Groups=groups, KeepGroupsTogether=false, ...
                Method="contiguous", NumFolds=4, Visible="off");
            testCase.addTeardown(@() closeApp(app));
            held = @() string(control(app, 'Summary4_2').Text);
            testCase.verifyEqual(string(control(app, 'Summary4_1').Text), "Held out per split");
            testCase.verifyEqual(held(), "25 % (10 of 40 rows) · training 75 %");
            % One stacked bar per split above the map: test a quarter of it.
            test = findall(app.Figure, 'Tag', 'Share3');
            train = findall(app.Figure, 'Tag', 'Share2');
            testCase.verifySize(test.Faces, [4 4]);
            heights = @(p) abs(p.Vertices(p.Faces(:, 1), 2) - p.Vertices(p.Faces(:, 3), 2));
            testCase.verifyEqual(heights(test) * 3, heights(train), 'RelTol', 1e-12);
            labels = findall(app.Figure, 'Tag', 'ShareLabel', 'Visible', 'on');
            testCase.verifyEqual(sort(string(get(labels, 'String'))), repmat("25 %", 4, 1));
            testCase.verifyTrue(all(app.Graphics.Map.YTick >= 1), 'No tick in the strip.');
            clickOn(app, test, [3 0 0]);
            testCase.verifyEqual(app.Status, "Split 3: 10 test (25 %), 30 training (75 %)");
            clickOn(app, test, [9 0 0]);
            testCase.verifyEqual(app.Status, "Split 3: 10 test (25 %), 30 training (75 %)");

            app.setMethod("kfold");
            app.setOption("NumFolds", 3);
            testCase.verifyEqual(held(), "32.5–35 % (13–14 of 40 rows)");
            app.setMethod("holdout");
            testCase.verifyEqual(held(), "20 % (8 of 40 rows) · training 80 % · 32 never tested");
            app.setMethod("loo");
            testCase.verifyEqual(held(), "1 row (2.5 %) · training 97.5 %");
            testCase.verifyEmpty(findall(app.Figure, 'Tag', 'ShareLabel', 'Visible', 'on'), ...
                'Above 25 splits the bars have no labels.');
            app.setMethod("time");
            app.setOption("Gap", 2);
            testCase.verifyEqual(held(), "22.5 % (9 of 40 rows) · training 25–70 % · 13 never tested");
            clickOn(app, test, [1 0 0]);
            testCase.verifyEqual(app.Status, ...
                "Split 1: 9 test (22.5 %), 10 training (25 %), 21 unused (52.5 %)");
            app.setMethod("group-time");
            app.setOption("Gap", 1);
            gap = findall(app.Figure, 'Tag', 'Share4');
            testCase.verifySize(gap.Faces, [3 4]);
            clickOn(app, test, [1 0 0]);
            testCase.verifyEqual(app.Status, ...
                "Split 1: 5 test (12.5 %), 10 training (25 %), 20 unused (50 %), 5 gap (12.5 %)");
            % The held scheme keeps its line in the compare column.
            app.holdForCompare();
            app.setMethod("loo");
            testCase.verifySubstring(string(control(app, 'Summary4_3').Text), "12.5 % (5 of 40 rows)");
            testCase.verifyEqual(held(), "1 row (2.5 %) · training 97.5 %");
        end

        function resultCarriesTheChecksAndTheSchemeThatMakesTheSplits(testCase)
            d = exampleData();
            app = testCase.launch(d);
            app.setMethod("kfold");
            app.setOption("NumFolds", 4);
            r = app.result();
            testCase.verifyEqual(string(fieldnames(r)).', ["Splits" "Checks" "Scheme" "Restore"]);
            testCase.verifyEqual(r.Checks, app.Checks);
            testCase.verifyEqual(r.Scheme.Method, "kfold");
            testCase.verifyEqual(r.Scheme.NumFolds, 4);
            % The Scheme is the makeSplits call: it makes the splits again.
            pairs = namedargs2cell(r.Scheme);
            testCase.verifyEqual(patworks.modelSelection.makeSplits(app.NumRows, pairs{:}), r.Splits);

            % Supplied splits in fold order: a predefined scheme.
            supplied = patworks.modelSelection.makeSplits(app.NumRows, Method="venetian", NumFolds=3);
            inspected = testCase.launch(d, Splits=supplied);
            s = inspected.result();
            testCase.verifyEqual(s.Scheme.Method, "predefined");
            pairs = namedargs2cell(s.Scheme);
            testCase.verifyEqual(patworks.modelSelection.makeSplits(app.NumRows, pairs{:}), s.Splits);
            testCase.verifyEqual(s.Splits, supplied);
        end

        function useSplitsFiresCommittedAndPickReturnsIt(testCase)
            d = exampleData();
            app = testCase.launch(d);
            app.setOption("NumFolds", 3);
            received = containers.Map('KeyType', 'double', 'ValueType', 'any');
            listener = event.listener(app, 'Committed', @(~, data) recordInto(received, data));
            testCase.addTeardown(@() delete(listener));
            press(control(app, 'Primary'));
            testCase.assertEqual(double(received.Count), 1);
            testCase.verifyEqual(received(1).Result, app.result());
            testCase.verifyFalse(app.IsDirty);
            testCase.verifyEqual(app.Status, "Handed back 3 splits. result(app) returns it.");

            previous = patworks.app.internal.AppWindow.pickHook(@(w) w.commit());
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            s = patworks.app.CVScheme.pick(d, NumFolds=4, Visible="off");
            testCase.verifyNumElements(s.Splits, 4);
            patworks.app.internal.AppWindow.pickHook(@(w) close(w));
            testCase.verifyEqual(patworks.app.CVScheme.pick(d, Visible="off"), []);
        end

        function helpListsTheWindowsKeysAndMouse(testCase)
            app = testCase.launch(exampleData());
            app.showHelp(true);
            content = findall(app.Figure, 'Tag', 'HelpContent');
            texts = string(get(findall(content, 'Type', 'uilabel'), 'Text'));
            testCase.verifyTrue(any(texts == "Copy the makeSplits call"));
            testCase.verifyTrue(any(texts == "Click the map"));
        end

        function someBlankRolesSplitEveryRowWithRowsAll(testCase)
            % Rows="all" needs no calibration rows: blank roles among
            % others are split as "No role", never guessed; the calibration
            % rows are still refused (the shared rule).
            d = exampleData();
            samples = d.Samples(:, {'Role', 'Batch', 'Class', 'Time'});
            samples.Role(20:21) = "";
            partly = patworks.SpectralData(d.X, Axis=d.Axis, Y=d.Y, SampleIDs=d.SampleID, ...
                Samples=samples, Name="partly");
            testCase.verifyError(@() testCase.launch(partly), 'patworks:app:MissingRole');
            app = testCase.launch(partly, Rows="all");
            testCase.verifyEqual(app.Rows, "all");
            testCase.verifyEqual(app.NumRows, 24);
            testCase.verifyEqual(string(control(app, 'Rows').Parent.Visible), "off");
            testCase.verifyEqual(app.Checks.CohortNames, ["Calibration", "Test", "No role"]);
            testCase.verifyEqual(sum(app.Checks.TestCohorts(:, 3)), 2);
            expected = patworks.modelSelection.makeSplits(24, Method="venetian", NumFolds=5);
            testCase.verifyEqual(app.result().Splits, expected);
            code = app.generateCode();
            testCase.verifyFalse(contains(code, "role("));
            testCase.verifyEqual(runScript(code, partly), expected);
            testCase.verifyError(@() app.setRows("calibration"), 'patworks:app:MissingRole');
            testCase.verifyEqual(app.Rows, "all");
            % Restore= reopens it the same way.
            again = testCase.launch(partly, Rows="all", Restore=app.result().Restore);
            testCase.verifyEqual(again.result().Splits, expected);
        end

        function aClassOfOneSampleNamesTheRemedy(testCase)
            % The default design balances classes over the splits: a class
            % of one sample cannot be in training and test, so the window
            % refuses it with what to do; without Classes it opens.
            d = exampleData();
            samples = d.Samples(:, {'Role', 'Batch', 'Class', 'Time'});
            samples.Class(1) = categorical("rare");
            single = patworks.SpectralData(d.X, Axis=d.Axis, Y=d.Y, SampleIDs=d.SampleID, ...
                Samples=samples, Name="rare");
            try
                testCase.launch(single, Classes="Class");
                testCase.verifyFail("A class of one sample was accepted.");
            catch problem
                testCase.verifyEqual(problem.identifier, 'patworks:app:ClassSize');
                testCase.verifySubstring(problem.message, "rare");
                testCase.verifySubstring(problem.message, "Merge or exclude that class");
            end
            app = testCase.launch(single);
            testCase.verifyEqual(app.Settings.NumFolds, 5);
        end

        function dataNamedLikeACurationVariableIsCopied(testCase)
            % The curation lines assign excluded, ids, scan and cut before
            % they last read the data: data of such a name is copied first.
            d = exampleData(true);
            interior = patworks.Curation().excludeRange(1300, 1400);
            both = interior.excludeRows(d, 2);   % scan 2 of S01: the ids and scan lines
            for name = ["cut" "excluded" "ids" "scan"]
                curation = both;
                if name == "cut"
                    curation = interior;   % the mask reads the data itself
                end
                app = testCase.launch(d, Curation=curation, VariableName=name);
                code = app.generateCode();
                testCase.verifySubstring(code, name + "Data = " + name + ";");
                testCase.verifySubstring(code, "cal = " + name + "DataCurated.role(""calibration"");");
                testCase.verifyEqual(runNamedScript(code, name, d), app.result().Splits, name);
            end
            % Without a curation nothing assigns the name: no copy.
            app = testCase.launch(d, VariableName="cut");
            testCase.verifyFalse(contains(app.generateCode(), "cutData"));
            testCase.verifyEqual(runNamedScript(app.generateCode(), "cut", d), app.result().Splits);
        end

        function dataNamedLikeTheSuppliedFoldIDsIsCopied(testCase)
            % The script of supplied splits assigns foldIDs before it reads
            % the number of samples: data of that name is copied first.
            cal = exampleData().role("calibration");   % no other roles: the script reads the data itself
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="contiguous", NumFolds=3);
            app = testCase.launch(cal, Splits=splits, VariableName="foldIDs");
            code = app.generateCode();
            testCase.verifySubstring(code, "foldIDsData = foldIDs;");
            testCase.verifySubstring(code, "makeSplits(foldIDsData.NumSamples, Method=""predefined""");
            testCase.verifyEqual(runNamedScript(code, "foldIDs", cal), splits);
            % Any other name is read as it is.
            app = testCase.launch(cal, Splits=splits, VariableName="spectra");
            testCase.verifyFalse(contains(app.generateCode(), "spectraData"));
            testCase.verifyEqual(runNamedScript(app.generateCode(), "spectra", cal), splits);
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.CVScheme(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end
    end
end

function d = exampleData(replicates)
    % 24 rows: 18 calibration (batches 1-5) and 6 test; two classes; no
    % random numbers. REPLICATES makes pairs of rows share a SampleID.
    if nargin < 1
        replicates = false;
    end
    sample = (1:24).';
    axisValues = linspace(1000, 2000, 30);
    X = (1 + 0.1 * sample) .* exp(-((axisValues - 1400) / 120) .^ 2) + 0.02 * sample;
    roles = [repmat("calibration", 18, 1); repmat("test", 6, 1)];
    batch = ceil(sample / 4);
    classes = categorical(repmat(["a"; "b"], 12, 1));
    ids = compose("S%02d", sample);
    if replicates
        ids = compose("S%02d", ceil(sample / 2));
    end
    samples = table(roles, batch, classes, sample, 'VariableNames', {'Role', 'Batch', 'Class', 'Time'});
    d = patworks.SpectralData(X, Axis=axisValues, Y=mod(7 * sample, 24) / 2, ResponseNames="API", ...
        SampleIDs=ids, Samples=samples, Name="example");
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
    if nargin > 1
        button.Value = value;
        button.ValueChangedFcn(button, []);
    else
        button.ButtonPushedFcn(button, []);
    end
end

function setDropdown(dropdown, value)
    dropdown.Value = value;
    dropdown.ValueChangedFcn(dropdown, []);
end

function key(app, name, modifiers)
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end

function recordInto(store, data)
    store(double(store.Count) + 1) = data;
end

function splits = runScript(code, data) %#ok<INUSD>
    % Run generated code on the name it documents (data).
    eval(code);
end

function splits = runNamedScript(code, name, value) %#ok<INUSD>
    % Run generated code with the data in a variable called NAME.
    eval(name + " = value;");
    eval(code);
end

function splits = runVectorScript(code, y, groups) %#ok<INUSD>
    eval(code);
end

function splits = runSampleIDScript(code, y, sampleIDs) %#ok<INUSD>
    eval(code);
end

function codes = codesOf(splits, row)
    % Role codes (0 unused, 1 training, 2 test, 3 gap) of ROW in each split.
    codes = zeros(1, numel(splits), 'uint8');
    for k = 1:numel(splits)
        if ismember(row, splits(k).TrainIndices)
            codes(k) = 1;
        elseif ismember(row, splits(k).TestIndices)
            codes(k) = 2;
        elseif isfield(splits, 'GapIndices') && ismember(row, splits(k).GapIndices)
            codes(k) = 3;
        end
    end
end

function clickOn(app, target, point)
    % A press on TARGET at POINT and its release without a move.
    target.ButtonDownFcn(target, struct('IntersectionPoint', point));
    app.Figure.WindowButtonUpFcn(app.Figure, []);
end
