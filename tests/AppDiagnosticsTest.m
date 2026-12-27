classdef AppDiagnosticsTest < matlab.unittest.TestCase
    %AppDiagnosticsTest - The diagnostics window shows what each model can show and hands back what a script gives
    %   One model per tier, for regression and classification: PLS, PCR,
    %   PLS-DA, RobustPLS and KernelPLS (the sampleDiagnostics triage with
    %   the views each model defines, the others disabled with their
    %   reason), LS-SVM, SVM-DA, SIMCA, k-NN and a random forest (parameter
    %   views), every model's permutation importance and Shapley values,
    %   partial dependence and ALE; SIMCA contributions per class model; Esc
    %   stopping importance and a refit Cook's distance, whose chunked
    %   results equal the single calls. result() is compared with
    %   eval(generateCode()) (isequal) and with the public API called
    %   directly; the flag proposal is a Curation that is never applied;
    %   Restore reopens the window without computing again.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensTheBundledBeerModel(testCase)
            app = patworks.app.Diagnostics(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            fitted = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=4, Scale=false)}), ...
                cal, cal.Y(:, 1));

            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Diagnostics");
            testCase.verifyEqual(app.ModelLabel, "PLS · 4 LV");
            testCase.verifyEqual(app.Task, "regression");
            testCase.verifyEqual(app.MapKind, "williams");
            testCase.verifyEqual(app.Timings.Action(1), "opened");
            [T, limits] = patworks.diagnostics.sampleDiagnostics(fitted, d, NJobs=1);
            r = app.result();
            testCase.verifyTrue(isequaln(r.Table, T));
            testCase.verifyTrue(isequaln(r.Limits, limits));
            testCase.verifyEmpty(r.CV);
            testCase.verifyEmpty(r.Importance);
            testCase.verifyEqual(height(r.Flags), 0);
            testCase.verifyEqual(r.Curation, patworks.Curation());
            testCase.verifyEqual(decisions(r), runScript(app.generateCode()));
            % The T² axis names this model, never Explore's PCA.
            app.showMap("t2q");
            testCase.verifyEqual(string(app.Axes.Map.XLabel.String), "PLS · 4 LV T²");
            % The prediction axes name the response with its unit.
            testCase.verifyEqual(string(app.Axes.Predictions.XLabel.String), "Reference " + d.responseLabel(1));
            testCase.verifyEqual(string(app.Axes.Predictions.YLabel.String), "Predicted " + d.responseLabel(1));
            % Nothing explained before Compute: the lower plot says how.
            app.showDrill("shapley");
            testCase.verifySubstring(string(control(app, 'DrillPrompt').String), "Press Shapley");
        end

        function aPromptReplacesTheLowerPlot(testCase)
            % The message stood in an empty frame, with grid lines through
            % it and the toolbar above it: the frame hides under a prompt
            % and is back with the plot. The axes themselves stay visible:
            % hidden ones keep no room for the title, which then lay on the
            % x label of the plot above.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            ax = app.Axes.Drill;
            app.showDrill("qcontrib");                  % nothing selected yet
            testCase.verifySubstring(string(control(app, 'DrillPrompt').String), "Select a sample");
            frame = @() string({ax.XAxis.Visible, ax.YAxis.Visible, ax.Box, ax.XGrid, ax.YGrid, ax.Visible});
            testCase.verifyEqual(frame(), ["off" "off" "off" "off" "off" "on"]);
            testCase.verifyTrue(isappdata(ax, 'PATworksPromptShown'));
            app.showDrill("shapley");                   % from one message to another
            testCase.verifyEqual(string(control(app, 'DrillPrompt').Visible), "on");
            testCase.verifyEqual(frame(), ["off" "off" "off" "off" "off" "on"]);
            app.showDrill("qcontrib");
            app.selectSample(1);
            testCase.verifyEqual(string(control(app, 'DrillPrompt').Visible), "off");
            testCase.verifyEqual(frame(), repmat("on", 1, 6));
            testCase.verifyFalse(isappdata(ax, 'PATworksPromptShown'));
        end

        function plsResultIsIdenticalToTheGeneratedCode(testCase)
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.setExplain("Intervals", 6);
            app.setExplain("Permutations", 4);
            app.setExplain("Repeats", 2);
            app.setExplain("Background", 8);
            row = testRow(d, 5);
            app.selectSample(row);
            app.computeShapley();
            app.computeImportance();
            app.flag(row);                      % a test row: its statistics, "seen in test"
            app.flag(3, "Cuvette ""smudged""");
            r = app.result();
            testCase.verifyEqual(r.ShapleyRows, row);
            testCase.verifyNumElements(r.Shapley, 1);
            testCase.verifyEqual(r.Flags.Row, [3; row]);
            testCase.verifySubstring(r.Flags.Reason(2), "Q/Qlim");
            testCase.verifySubstring(r.Flags.Reason(2), "seen in test");
            testCase.verifyEqual(r.Flags.Reason(1), "Cuvette ""smudged""");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));

            % The Shapley call of the public API, with the groups and background of the code.
            [groups, names] = intervals(d, 6);
            calRows = find(r.Table.Training);
            pick = randperm(RandStream("mt19937ar", "Seed", 2300), numel(calRows), 8);
            expected = patworks.explain.permutationShapley(fitted, d.X(row, :), d.X(calRows(sort(pick)), :), ...
                VariableGroups=groups, VariableGroupNames=names, NumPermutations=4, Seed=2300, ...
                Metadata=axisOf(d), MaxEvaluations=200000);
            testCase.verifyTrue(isequaln(r.Shapley{1}, expected));
            testCase.verifyEqual(r.Shapley{1}.BaseValue + sum(r.Shapley{1}.Values), r.Table.Predicted(row), ...
                AbsTol=1e-8);
            testCase.verifyEqual(r.Shapley{1}.GroupNames(1), names(1));
        end

        function flagsAreAProposalNeverApplied(testCase)
            [d, fitted] = beerPLS();
            % The data was curated before (one scan out): rows are rows of the curated data.
            curation = patworks.Curation().excludeRows(d, 50, Reason="air");
            curated = apply(curation, d);
            cal = curated.role("calibration");
            fitted = fit(patworks.regression.PLS(NumComponents=3), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d, Curation=curation);
            testCase.verifyEqual(height(app.Table), d.NumSamples - 1);
            app.flag([2 52], "odd");
            r = app.result();
            % The proposal adds to the given curation; the window's data is unchanged.
            testCase.verifyEqual(height(r.Table), d.NumSamples - 1);
            roles = lower(string(d.Samples.Role([2 53])));
            reasons = ["odd"; "odd"];
            reasons(roles ~= "calibration") = reasons(roles ~= "calibration") + "; seen in " + ...
                roles(roles ~= "calibration");
            testCase.verifyEqual(r.Flags.Reason, reasons);
            expected = curation.excludeRows(d, [2 53], Reason=reasons);
            testCase.verifyEqual(r.Curation, expected);
            testCase.verifyEqual(apply(r.Curation, d).NumSamples, d.NumSamples - 3);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d, ...
                curation=curation));
            % Unflag, undo, redo.
            app.unflag(2);
            testCase.verifyEqual(app.Flags.Row, 52);
            app.undo();
            testCase.verifyEqual(app.Flags.Row, [2; 52]);
            testCase.verifyTrue(app.IsDirty);
            app.commit();
            testCase.verifyFalse(app.IsDirty);
        end

        function aFlagNamesItsScanInTheOriginalData(testCase)
            % Two scans per SampleID; the curation removed the first scan of
            % S1, so row 1 of the diagnosed data is scan 2 of S1 in the
            % original, and the proposal must name that scan.
            [d, ~] = beerPLS();
            samples = d.Samples;
            samples.SampleID = "S" + ceil((1:d.NumSamples).' / 2);
            d = patworks.SpectralData(d.X, Axis=d.Axis, AxisUnits=d.AxisUnits, Y=d.Y, Samples=samples);
            curation = patworks.Curation().excludeRows(d, 1, Reason="failed scan");
            curated = apply(curation, d);
            cal = curated.role("calibration");
            fitted = fit(patworks.regression.PLS(NumComponents=3), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d, Curation=curation);
            app.flag(1, "odd");
            r = app.result();
            testCase.verifyEqual(r.Flags.SampleID, "S1");
            testCase.verifyEqual(r.Flags.Row, 1);
            testCase.verifyEqual(r.Flags.Occurrence, 2, 'The scan is counted over the original data.');
            app.selectSample(1);
            testCase.verifySubstring(string(control(app, 'SampleText').Text), "S1 · row 1 · scan 2");
            testCase.verifyEqual(r.Curation, curation.excludeRows(d, 2, Reason=r.Flags.Reason));
            testCase.verifyEqual(r.Curation.ExcludedSamples.Occurrence, [1; 2]);
            testCase.verifyEqual(apply(r.Curation, d).NumSamples, d.NumSamples - 2);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d, ...
                curation=curation));
        end

        function flagsOfARestoreFollowTheirScans(testCase)
            % Flags of a Restore reopened on other rows (flag, review in
            % Data, refit, reopen) name the scans that were flagged, never
            % the scans that have their row numbers now.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.flag([3 5], "check the cuvette");
            r = app.result();
            same = testCase.launch(fitted, d, Restore=r.Restore);
            testCase.verifyEqual(same.Restored, "state+cache");
            testCase.verifyEqual(same.Flags, r.Flags);

            % Another scan (row 1) went out meanwhile: rows 3 and 5 are 2 and 4 now.
            curation = patworks.Curation().excludeRows(d, 1, Reason="air bubble");
            moved = testCase.launch(plsOn(d, curation), d, Curation=curation, Restore=r.Restore);
            testCase.verifyEqual(moved.Restored, "state");
            testCase.verifyEqual(moved.Flags.Row, [2; 4]);
            testCase.verifyEqual(moved.Flags.SampleID, r.Flags.SampleID);
            testCase.verifyEqual(moved.Flags.Occurrence, r.Flags.Occurrence);
            testCase.verifyEqual(moved.Flags.Reason, r.Flags.Reason);
            testCase.verifyFalse(contains(string(moved.Status), "dropped"));
            again = moved.result();
            testCase.verifyEqual(again.Curation, curation.excludeRows(d, [3 5], Reason=r.Flags.Reason));
            testCase.verifyEqual(decisions(again), runScript(moved.generateCode(), ...
                fitted=plsOn(d, curation), data=d, curation=curation));

            % The flagged scans went out: no flag is left, and the bar says so.
            gone = testCase.launch(plsOn(d, r.Curation), d, Curation=r.Curation, Restore=r.Restore);
            testCase.verifyEqual(gone.Restored, "state");
            testCase.verifyEqual(height(gone.Flags), 0);
            testCase.verifyEqual(gone.result().Curation, r.Curation);
            testCase.verifySubstring(string(gone.Status), "2 flag(s) dropped");

            % Two scans per SampleID: the scan is counted over the original data.
            twice = twoScansEach(d);
            app = testCase.launch(plsOn(twice, patworks.Curation()), twice);
            app.flag([2 3], "odd");
            curation = patworks.Curation().excludeRows(twice, 1, Reason="failed scan");
            moved = testCase.launch(plsOn(twice, curation), twice, Curation=curation, ...
                Restore=app.result().Restore);
            testCase.verifyEqual(moved.Flags.Row, [1; 2]);
            testCase.verifyEqual(moved.Flags.SampleID, ["S1"; "S2"]);
            testCase.verifyEqual(moved.Flags.Occurrence, [2; 1]);
        end

        function flagsOfAnOlderRestoreNeverMoveToAnotherScan(testCase)
            % A Restore of 1.2.0 holds its flags by row number only. The
            % SampleIDs of its sample table find them again when every
            % SampleID has one scan; with replicate scans they are kept on
            % the same rows only, and otherwise dropped.
            [d, fitted] = beerPLS();
            cal = d.role("calibration");
            curation = patworks.Curation().excludeRows(d, 1, Reason="air bubble");
            app = testCase.launch(fitted, d);
            app.flag([3 5], "check the cuvette");
            flags = app.Flags;
            older = withoutFlagKeys(app.result().Restore);
            other = testCase.launch(fit(patworks.regression.PLS(NumComponents=2), cal, cal.Y(:, 1)), d, ...
                Restore=older);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.Flags.Row, [3; 5]);
            moved = testCase.launch(plsOn(d, curation), d, Curation=curation, Restore=older);
            testCase.verifyEqual(moved.Flags.Row, [2; 4]);
            testCase.verifyEqual(moved.Flags.SampleID, flags.SampleID);
            testCase.verifyEqual(moved.Flags.Reason, flags.Reason);

            % Replicate scans: the same rows keep their flags, other rows lose them.
            twice = twoScansEach(d);
            curation = patworks.Curation().excludeRows(twice, 1, Reason="failed scan");
            app = testCase.launch(plsOn(twice, patworks.Curation()), twice);
            app.flag([2 3], "odd");
            older = withoutFlagKeys(app.result().Restore);
            calTwice = twice.role("calibration");
            other = testCase.launch(fit(patworks.regression.PLS(NumComponents=2), calTwice, calTwice.Y(:, 1)), ...
                twice, Restore=older);
            testCase.verifyEqual(other.Flags.Row, [2; 3]);
            moved = testCase.launch(plsOn(twice, curation), twice, Curation=curation, Restore=older);
            testCase.verifyEqual(height(moved.Flags), 0);
            testCase.verifySubstring(string(moved.Status), "2 flag(s) dropped");

            % A curation that left one scan per SampleID, reopened on every
            % scan: which scan was meant is not known.
            oneEach = patworks.Curation().excludeRows(twice, 1:2:twice.NumSamples);
            app = testCase.launch(plsOn(twice, oneEach), twice, Curation=oneEach);
            app.flag([2 4], "odd");
            every = testCase.launch(plsOn(twice, patworks.Curation()), twice, ...
                Restore=withoutFlagKeys(app.result().Restore));
            testCase.verifyEqual(height(every.Flags), 0);
            testCase.verifySubstring(string(every.Status), "2 flag(s) dropped");

            % A model without a sample table kept no SampleIDs: its older
            % Restore loses the flags, a Restore with the keys does not.
            curation = patworks.Curation().excludeRows(d, 1, Reason="air bubble");
            curated = apply(curation, d).role("calibration");
            app = testCase.launch(fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1)), d);
            app.flag([3 5], "odd");
            restore = app.result().Restore;
            refitted = fit(patworks.regression.LSSVM(Gamma=10), curated, curated.Y(:, 1));
            moved = testCase.launch(refitted, d, Curation=curation, Restore=withoutFlagKeys(restore));
            testCase.verifyEqual(height(moved.Flags), 0);
            testCase.verifySubstring(string(moved.Status), "2 flag(s) dropped");
            moved = testCase.launch(refitted, d, Curation=curation, Restore=restore);
            testCase.verifyEqual(moved.Flags.Row, [2; 4]);
        end

        function flagsOfAMatrixAreDroppedWhenItsRowsChange(testCase)
            % The SampleIDs of a matrix are its row numbers: with a row
            % removed they name other scans, so no flag is taken over. The
            % same matrix with a Curation keeps its numbers.
            d = patworks.datasets.load("beer");
            X = d.X;
            y = d.Y(:, 1);
            model = patworks.regression.PLS(NumComponents=4);
            app = testCase.launch(fit(model, X, y), X, y);
            app.flag([3 5], "check the cuvette");
            restore = app.result().Restore;
            curation = patworks.Curation().excludeRows(patworks.SpectralData(X, Y=y), 1, Reason="air bubble");
            fewer = fit(model, X(2:end, :), y(2:end));
            for saved = {restore, withoutFlagKeys(restore)}   % as now, and as 1.2.0 wrote it
                other = testCase.launch(fit(patworks.regression.PLS(NumComponents=2), X, y), X, y, ...
                    Restore=saved{1});
                testCase.verifyEqual(other.Restored, "state");
                testCase.verifyEqual(other.Flags.Row, [3; 5]);
                testCase.verifyFalse(contains(string(other.Status), "dropped"));

                moved = testCase.launch(fewer, X(2:end, :), y(2:end), Restore=saved{1});
                testCase.verifyEqual(moved.Restored, "state");
                testCase.verifyEqual(height(moved.Flags), 0);
                testCase.verifySubstring(string(moved.Status), "2 flag(s) dropped");

                curated = testCase.launch(fewer, X, y, Curation=curation, Restore=saved{1});
                testCase.verifyEqual(curated.Flags.Row, [2; 4]);
                testCase.verifyEqual(curated.Flags.SampleID, ["3"; "5"]);
                testCase.verifyEqual(curated.Flags.Reason, repmat("check the cuvette", 2, 1));
            end
        end

        function aRestoreThatIsNotUsedSaysOnlyWhy(testCase)
            % A Restore the window cannot apply (a selected row above the
            % rows of now) opens as usual: the status bar gives that
            % reason, not a count of flags that were never taken.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.flag(1, "odd");
            restore = app.result().Restore;
            restore.Fields = rmfield(restore.Fields, {'SelectedIDs', 'SelectedScans', 'FlagIDs', 'FlagScans'});
            restore.State.Selected = d.NumSamples;
            restore.State.Selection = d.NumSamples;
            fewer = d.rows(2:d.NumSamples);
            opened = testCase.launch(plsOn(fewer, patworks.Curation()), fewer, Restore=restore);
            testCase.verifyEqual(opened.Restored, "no");
            testCase.verifySubstring(string(opened.Status), "Not reopened as it was");
            testCase.verifyFalse(contains(string(opened.Status), "dropped"));
            testCase.verifyEqual(height(opened.Flags), 0);
        end

        function pcrHasTheTriageOfItsPCAPart(testCase)
            % Tier 2 for PCR: the sampleDiagnostics triage (T² and Q of its
            % PCA part), labelled with the model; contributions and inner
            % relations say why not; scores and loadings of the fitted object.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PCR(NumComponents=3)}), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d, Recipe=recipe);
            testCase.verifyEqual(app.ModelLabel, "PCR · 3 PC");
            testCase.verifyEqual(app.MapKind, "williams");
            for view = ["williams", "t2q", "cooks", "lvpath"]
                testCase.verifyEqual(app.Available.(view), "", view);
            end
            testCase.verifySubstring(app.Available.qcontrib, "modelContributions");
            testCase.verifySubstring(app.Available.inner, "PLS regression");
            [T, limits] = patworks.diagnostics.sampleDiagnostics(fitted, d, NJobs=1);
            r = app.result();
            testCase.verifyTrue(isequaln(r.Table, T));
            testCase.verifyTrue(isequaln(r.Limits, limits));
            app.showMap("t2q");
            testCase.verifyEqual(string(app.Axes.Map.XLabel.String), "PCR · 3 PC T²");
            testCase.verifyEqual(app.Views.Map.X, T.T2, AbsTol=1e-12);
            app.showDrill("qcontrib");
            testCase.verifySubstring(string(control(app, 'DrillPrompt').String), "modelContributions");
            app.showMap("scores");
            scores = transform(fitted.Steps{2}, transform(fitted.Steps{1}, d.X, Metadata=struct('XAxis', d.Axis)));
            testCase.verifyEqual(app.Views.Map.X, scores(:, 1), AbsTol=1e-10);
            app.showDrill("coefficients");
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData, fitted.Steps{2}.Coef(1, :), AbsTol=1e-12);
            % Cross-validation refits Recipe + PCR with the fitted settings.
            app.runCrossValidation();
            r = app.result();
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            model = patworks.Pipeline([recipe.Steps, {patworks.regression.PCR(NumComponents=3, Scale=false)}]);
            testCase.verifyTrue(isequaln(r.CV, patworks.modelSelection.crossValidate(model, cal, ...
                cal.Y(:, 1), Splits=splits, Scoring="rmse", NJobs=1)));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d, recipe=recipe));
        end

        function componentPathHasTheLimitsOfEachCount(testCase)
            % Q and T² of the selected sample with 1, 2, ..., A components,
            % each over the limits HotellingT2 (PredictionLimit, a new
            % sample) and QResiduals (Jackson-Mudholkar) set when fitted
            % on a model of that many components (PLS and PCR nest their
            % components; for PCR a PCA of the same input, its PCA part);
            % at A those of the influence plot.
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            calRows = find(lower(string(d.Samples.Role)) == "calibration");
            rows = [testRow(d, 3), calRows(7)];
            makers = {@(a) patworks.regression.PLS(NumComponents=a), ...
                @(a) patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PCR(NumComponents=a)})};
            detectors = {@(a) fit(patworks.regression.PLS(NumComponents=a), cal, cal.Y(:, 1)), ...
                @(a) fit(patworks.Pipeline({patworks.preprocessing.SNV(), patworks.decomposition.PCA(NumComponents=a)}), cal)};
            count = 4;
            for k = 1:numel(makers)
                fitted = fit(makers{k}(count), cal, cal.Y(:, 1));
                app = testCase.launch(fitted, d);
                [T, L] = patworks.diagnostics.sampleDiagnostics(fitted, d, NJobs=1);
                % Written out: a model of a components and its detectors.
                qRatio = zeros(numel(rows), count);
                t2Ratio = qRatio;
                qLimits = zeros(1, count);
                t2Limits = qLimits;
                for a = 1:count
                    model = detectors{k}(a);
                    t2 = fit(patworks.outliers.HotellingT2(model, Confidence=0.95), cal);
                    q = fit(patworks.outliers.QResiduals(model, Confidence=0.95), cal);
                    t2Limits(a) = t2.PredictionLimit;
                    qLimits(a) = q.CriticalValue;
                    t2Ratio(:, a) = t2.predictResiduals(d.X(rows, :)) / t2.PredictionLimit;
                    qRatio(:, a) = q.predictResiduals(d.X(rows, :)) / q.CriticalValue;
                end
                % At A they are the influence plot's limits.
                testCase.verifyEqual(t2Limits(end), L.T2PredictionLimit, RelTol=1e-10);
                testCase.verifyEqual(qLimits(end), L.QCritical, RelTol=1e-8);
                for j = 1:numel(rows)
                    label = sprintf('%s row %d', class(fitted), rows(j));
                    app.selectSample(rows(j));
                    app.showDrill("lvpath");
                    main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
                    second = findall(app.Axes.Drill, 'Tag', 'DrillSecond');
                    testCase.verifyEqual(main.XData, 1:count, label);
                    testCase.verifyEqual(main.YData, qRatio(j, :), label, RelTol=1e-6);
                    testCase.verifyEqual(second.YData, t2Ratio(j, :), label, RelTol=1e-6);
                    testCase.verifyEqual(main.YData(end), T.Q(rows(j)) / L.QCritical, label, RelTol=1e-7);
                    testCase.verifyEqual(second.YData(end), T.T2(rows(j)) / L.T2PredictionLimit, ...
                        label, RelTol=1e-7);
                    limit = findall(app.Axes.Drill, 'Tag', 'DrillLimit');
                    testCase.verifyEqual(string(limit.DisplayName), "95 % limit", label);
                    testCase.verifySubstring(string(app.Graphics.Header.Info), "Jackson-Mudholkar Q", label);
                    testCase.verifySubstring(string(app.Graphics.Header.Info), ...
                        "T² for a new sample (" + numel(calRows) + " rows the model was fitted on)", label);
                end
                closeApp(app);
            end
        end

        function robustAndKernelPLSShowWhatTheyDefine(testCase)
            % RobustPLS: T² vs Q of its robust distances, no Williams plot
            % or Cook's distance; KernelPLS: the Williams plot only. Each
            % missing view gives the reason of sampleDiagnosticsSupport.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            robust = fit(patworks.regression.RobustPLS(NumComponents=2), cal, cal.Y(:, 1));
            app = testCase.launch(robust, d);
            % Its outlier map (Hubert & Vanden Branden 2003) takes the place
            % of the Williams plot; no Cook's distance.
            testCase.verifyEqual(app.MapKind, "williams");
            testCase.verifyEqual(app.Available.williams, "");
            testCase.verifySubstring(app.Available.cooks, "Cook");
            testCase.verifyEqual(app.Available.t2q, "");
            [T, limits] = patworks.diagnostics.sampleDiagnostics(robust, d, NJobs=1);
            testCase.verifyEqual(app.Views.Map.X, T.ScoreDistance, AbsTol=1e-12);
            testCase.verifyEqual(app.Views.Map.Y, T.StandardizedResidual, AbsTol=1e-12);
            % The cutoffs under the title; what the regions mean is in the
            % tooltip (it does not fit in the tile).
            testCase.verifySubstring(string(app.Views.Map.InfoString), ...
                sprintf('distance %.3g', limits.ScoreCutoff));
            % Each cutoff stays on one line with its name.
            info = findall(app.Axes.Map, 'Tag', app.Axes.Map.Tag + "Info");
            testCase.verifyTrue(any(contains(string(info.String), ...
                sprintf('|residual| %.3g', limits.StandardizedResidualCutoff))));
            testCase.verifySubstring(string(control(app, 'MapKind').Tooltip), "bad leverage");
            testCase.verifyTrue(infoFits(app.Views.Map));
            app.showMap("t2q");
            testCase.verifyEqual(string(app.Axes.Map.XLabel.String), ...
                app.ModelLabel + " T² (squared robust score distance)");
            r = app.result();
            % isequaln: the columns a model does not define are NaN.
            testCase.verifyTrue(isequaln(r.Table, T));
            testCase.verifyTrue(isequaln(r.Limits, limits));
            testCase.verifyError(@() app.setMethod("refit"), 'patworks:app:NotAvailable');
            app.flag(3);
            testCase.verifySubstring(app.Flags.Reason, "standardized");
            testCase.verifySubstring(app.Flags.Reason, "orthogonal distance");
            testCase.verifyEqual(string(control(app, 'SampleTable').Data.Properties.VariableNames(6:7)), ...
                ["SD/cutoff" "OD/cutoff"]);
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=robust, data=d));
            % Q and T² by components: its robust distances have no
            % parametric limit by count, so the calibration percentiles of
            % latentDiagnostics, named as such.
            calRows = find(lower(string(d.Samples.Role)) == "calibration");
            app.selectSample(calRows(5));
            app.showDrill("lvpath");
            path = patworks.diagnostics.latentDiagnostics(robust, cal.X);
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            second = findall(app.Axes.Drill, 'Tag', 'DrillSecond');
            testCase.verifyEqual(main.YData, path.Calibration.Q(5, :) ./ path.QLimit, RelTol=1e-10);
            testCase.verifyEqual(second.YData, path.Calibration.T2(5, :) ./ path.T2Limit, RelTol=1e-10);
            limit = findall(app.Axes.Drill, 'Tag', 'DrillLimit');
            testCase.verifyEqual(string(limit.DisplayName), "95 % calibration percentile");
            testCase.verifySubstring(string(app.Graphics.Header.Info), "no parametric limit");

            kernel = fit(patworks.regression.KernelPLS(NumComponents=2, Kernel="rbf"), cal, cal.Y(:, 1));
            other = testCase.launch(kernel, d);
            testCase.verifyEqual(other.ModelLabel, "KernelPLS · 2 LV");
            testCase.verifyEqual(other.MapKind, "williams");
            testCase.verifySubstring(other.Available.t2q, "KernelPLS");
            testCase.verifySubstring(other.Available.cooks, "kernel PLS");
            [T, limits] = patworks.diagnostics.sampleDiagnostics(kernel, d, NJobs=1);
            r = other.result();
            testCase.verifyTrue(isequaln(r.Table, T));
            testCase.verifyTrue(isequaln(r.Limits, limits));
            testCase.verifyEqual(other.Views.Map.X, T.Leverage, AbsTol=1e-12);
            % No T², Q or Cook's: the table is ordered by |studentized|, never NaN first.
            [~, worst] = max(T.AbsStudentizedY);
            testCase.verifyEqual(other.Order(1), worst);
            testCase.verifyEqual(decisions(r), runScript(other.generateCode(), fitted=kernel, data=d));
        end

        function rangesOfTheRecipeAreShapleyGroups(testCase)
            % A RangeSelector (as VariableSelection hands it back): its ranges
            % and the gaps between them are the groups, in axis units.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            ranges = [1100 1400; 1600 1900];
            fitted = fit(patworks.Pipeline({patworks.preprocessing.RangeSelector(Ranges=ranges), ...
                patworks.regression.PLS(NumComponents=3)}), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d);
            app.setExplain("GroupBy", "ranges");
            app.setExplain("Repeats", 2);
            app.computeImportance();
            r = app.result();
            groups = r.Importance.VariableGroups;
            testCase.verifyEqual(sort([groups{:}]), 1:d.NumVariables, 'Every column in one group.');
            inRange = @(g) all(d.Axis(g) >= 1100 & d.Axis(g) <= 1400);
            testCase.verifyEqual(nnz(cellfun(inRange, groups)), 1);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
        end

        function defaultTemplateKeepsTheFittedKernelScale(testCase)
            % Without Model= the cross-validation refits the fitted model:
            % a KernelScale given as a number stays that number, "auto" is
            % chosen again in every fold.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            y = cal.Y(:, 1);
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            given = patworks.regression.LSSVM(Gamma=100, KernelScale=3.2);
            automatic = patworks.regression.LSSVM(Gamma=100);
            fitted = fit(given, cal, y);
            app = testCase.launch(fitted, d, Splits=splits);
            app.runCrossValidation();
            r = app.result();
            expected = patworks.modelSelection.crossValidate(given, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
            other = patworks.modelSelection.crossValidate(automatic, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
            testCase.assertGreaterThan(abs(expected.Score - other.Score), 1e-6);
            testCase.verifyEqual(r.CV.Score, expected.Score, RelTol=1e-12);
            testCase.verifyEqual(r.CV.OutOfFoldPredictions, expected.OutOfFoldPredictions, RelTol=1e-12);
            testCase.verifySubstring(string(app.generateCode()), "KernelScale=3.2");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d, splits=splits));

            fitted = fit(automatic, cal, y);
            app = testCase.launch(fitted, d, Splits=splits);
            app.runCrossValidation();
            testCase.verifyEqual(app.result().CV.Score, other.Score, RelTol=1e-12);
            testCase.verifyFalse(contains(string(app.generateCode()), "KernelScale"));

            iris = irisWithTest();
            cal = iris.role("calibration");
            y = string(cal.classLabels());
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            given = patworks.classification.SVMDA(Kernel="rbf", KernelScale=0.2, NJobs=1);
            automatic = patworks.classification.SVMDA(Kernel="rbf", NJobs=1);
            fitted = fit(given, cal, y);
            app = testCase.launch(fitted, iris, Splits=splits);
            app.runCrossValidation();
            r = app.result();
            expected = patworks.modelSelection.crossValidate(given, cal, y, Splits=splits, ...
                Scoring="accuracy", NJobs=1);
            other = patworks.modelSelection.crossValidate(automatic, cal, y, Splits=splits, ...
                Scoring="accuracy", NJobs=1);
            testCase.assertNotEqual(expected.OutOfFoldPredictions, other.OutOfFoldPredictions);
            testCase.verifyEqual(r.CV.Score, expected.Score, RelTol=1e-12);
            testCase.verifyEqual(r.CV.OutOfFoldPredictions, expected.OutOfFoldPredictions);
            testCase.verifySubstring(string(app.generateCode()), "KernelScale=0.2");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=iris, splits=splits));
        end

        function defaultTemplateHasEverySettingOfTheFittedModel(testCase)
            % Without Model= the cross-validation refits the model on screen:
            % options the app catalogue does not show are kept too.
            d = beerPLS();
            cal = d.role("calibration");
            y = cal.Y(:, 1);
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            lssvm = patworks.regression.LSSVM(Gamma=100, Kernel="polynomial", KernelScale=20, Degree=2, Coef0=0.5);
            testCase.verifyDefaultCV(patworks.regression.PLS(NumComponents=3, Algorithm="simpls", StoreCovariance=true), ...
                cal, y, d, splits, ["Algorithm=""simpls""" "StoreCovariance=true"]);
            cv = testCase.verifyDefaultCV(lssvm, cal, y, d, splits, ...
                ["Kernel=""polynomial""" "KernelScale=20" "Degree=2" "Coef0=0.5"]);
            other = patworks.modelSelection.crossValidate(patworks.regression.LSSVM(Gamma=100, Kernel="polynomial"), ...
                cal, y, Splits=splits, Scoring="rmse", NJobs=1);
            testCase.verifyGreaterThan(abs(cv.Score - other.Score), 1e-6);
            testCase.verifyDefaultCV(patworks.regression.KNN(NumNeighbors=3, Distance="mahalanobis", Regularization=0.2), ...
                cal, y, d, splits, ["Distance=""mahalanobis""" "Regularization=0.2"]);

            iris = irisWithTest();
            cal = iris.role("calibration");
            y = string(cal.classLabels());
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            testCase.verifyDefaultCV(patworks.classification.SVMDA(Kernel="polynomial", KernelScale=2, Degree=2, ...
                Coef0=0.5, ClassWeights=[1 5 1], NJobs=1), cal, y, iris, splits, ...
                ["Kernel=""polynomial""" "KernelScale=2" "Degree=2" "Coef0=0.5" "ClassWeights=[1, 5, 1]"]);
            % One component count per class, and the rule that rejects no sample.
            cv = testCase.verifyDefaultCV(patworks.classification.SIMCA(NumComponents=[1 2 3], ...
                PredictionRule="mostprobable"), cal, y, iris, splits, ...
                ["NumComponents=[1, 2, 3]" "PredictionRule=""mostprobable"""]);
            other = patworks.modelSelection.crossValidate(patworks.classification.SIMCA(NumComponents=[1 2 3]), ...
                cal, y, Splits=splits, Scoring="accuracy", NJobs=1);
            testCase.verifyNotEqual(cv.OutOfFoldPredictions, other.OutOfFoldPredictions);
        end

        function everyConstructorOptionReachesTheTemplate(testCase)
            % fromFitted keeps every option of every catalogue class. The
            % option names are read here from the constructor's own arguments
            % block: an option added to a class fails this test until a
            % value of it that is not the default is given below.
            C = patworks.app.internal.EstimatorCatalogue;
            R = struct('PLS', {{patworks.regression.PLS(NumComponents=3, Scale=true, Algorithm="dspls", ...
                    DType="single", MissingY="omit", StoreCovariance=true, MissingX="em", MaxIterations=77, ...
                    Tolerance=1e-6)}}, ...
                'PCR', {{patworks.regression.PCR(NumComponents=3, FitIntercept=false, Scale=true, NJobs=1)}}, ...
                'LSSVM', {{patworks.regression.LSSVM(Gamma=1/3, Kernel="sigmoid", KernelScale=4.5, Degree=2, ...
                    Coef0=-0.3, Scale=false, CacheSizeMB=64)}}, ...
                'KNN', {{patworks.regression.KNN(NumNeighbors=3, Distance="mahalanobis", ...
                    DistanceWeight="inverse", Scale=true, Regularization=0.2)}});
            K = struct('PLSDA', {{patworks.classification.PLSDA(NumComponents=3, Scale=true, Algorithm=2, ...
                    DType="single", MissingX="em", MaxIterations=77, Tolerance=1e-6)}}, ...
                'SIMCA', {{patworks.classification.SIMCA(NumComponents=[1 2 3], Scale=true, Confidence=0.9, ...
                    Rule="q", PredictionRule="mostprobable", NJobs=2)}}, ...
                'SVMDA', {{patworks.classification.SVMDA(Kernel="sigmoid", KernelScale=2.5, Degree=2, ...
                    Coef0=-0.5, BoxConstraint=3, Scale=false, Tolerance=1e-4, MaxIterations=5000, ...
                    CacheSizeMB=64, ClassWeights=[1; 2.5; 3], Probability=true, Seed=7, Solver="wss2", NJobs=2), ...
                    patworks.classification.SVMDA(Type="nu", Nu=0.3), ...
                    patworks.classification.SVMDA(ClassWeights="balanced")}}, ...
                'KNN', {{patworks.classification.KNN(NumNeighbors=3, Distance="mahalanobis", ...
                    DistanceWeight="inverse", Scale=true, Regularization=0.2)}});
            entries = [C.entries("regression"), C.entries("classification")];
            for entry = entries
                models = R;
                if entry.Task == "classification"
                    models = K;
                end
                testCase.assertTrue(isfield(models, entry.Name), "Add a model of " + entry.Class);
                models = models.(entry.Name);
                options = constructorOptions(entry.Class);
                testCase.assertGreaterThan(numel(options), 3, entry.Class);
                standard = feval(char(entry.Class));
                covered = false(size(options));
                for k = 1:numel(models)
                    [model, text] = C.fromFitted(entry, models{k});
                    testCase.verifyTrue(isequaln(model, models{k}), entry.Class);
                    testCase.verifyTrue(isequaln(eval(text), models{k}), text);
                    for o = 1:numel(options)
                        covered(o) = covered(o) || ~isequaln(models{k}.(options(o)), standard.(options(o)));
                    end
                end
                testCase.verifyEmpty(options(~covered), entry.Class);
                % The defaults write the settings the catalogue shows only.
                [model, text] = C.fromFitted(entry, standard);
                testCase.verifyTrue(isequaln(model, standard), entry.Class);
                testCase.verifyEqual(count(text, "="), ...
                    1 + numel(entry.Settings) + numel(fieldnames(entry.Fixed)), text);
            end
        end

        function anotherRecipeThanTheFittedOneIsNotCrossValidated(testCase)
            % The recipe is refitted in every fold, so its settings must be
            % those of the fitted steps; the window says which one is not.
            d = beerPLS();
            cal = d.role("calibration");
            y = cal.Y(:, 1);
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            recipeOf = @(window) patworks.Pipeline({patworks.preprocessing.PQN(), ...
                patworks.preprocessing.SavGol(Window=window, PolyOrder=2)});
            pls = patworks.regression.PLS(NumComponents=3);
            given = patworks.Pipeline([recipeOf(11).Steps, {pls}]);
            fitted = fit(given, cal, y);
            app = testCase.launch(fitted, d, Recipe=recipeOf(15), Splits=splits);
            testCase.verifyError(@() app.runCrossValidation(), 'patworks:app:NoCV');
            button = control(app, 'RunCV');
            testCase.verifyEqual(string(button.Enable), "off");
            testCase.verifySubstring(string(button.Tooltip), "step 2, SavGol: another Window");
            testCase.verifyEmpty(app.result().CV);
            % The fitted recipe is taken, although PQN has learned its Reference.
            testCase.assertNotEmpty(fitted.Steps{1}.Reference);
            app = testCase.launch(fitted, d, Recipe=recipeOf(11), Splits=splits);
            app.runCrossValidation();
            expected = patworks.modelSelection.crossValidate(given, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
            testCase.verifyTrue(isequaln(app.result().CV, expected));
            % The steps of a nested Pipeline are steps of the model as well.
            snv = patworks.Pipeline({patworks.preprocessing.SNV()});
            nested = patworks.Pipeline({patworks.Pipeline([snv.Steps, {pls}])});
            fitted = fit(nested, cal, y);
            app = testCase.launch(fitted, d, Splits=splits);
            testCase.verifyError(@() app.runCrossValidation(), 'patworks:app:NoCV');
            app = testCase.launch(fitted, d, Recipe=snv, Splits=splits);
            app.runCrossValidation();
            expected = patworks.modelSelection.crossValidate(nested, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
            testCase.verifyEqual(app.result().CV.OutOfFoldPredictions, expected.OutOfFoldPredictions, RelTol=1e-12);
            % A model without steps has no recipe.
            bare = fit(pls, cal, y);
            testCase.verifyError(@() patworks.app.Diagnostics(bare, d, Recipe=snv, Visible="off"), ...
                'patworks:app:RecipeMismatch');
        end

        function everyInputOfARecipeStepIsCompared(testCase)
            % Inputs that are not in the option list of a step, or are stored
            % under another name, are settings of the recipe as well.
            d = beerPLS();
            cal = d.role("calibration");
            y = cal.Y(:, 1);
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            pls = patworks.regression.PLS(NumComponents=3);
            baseline = @(indices) patworks.preprocessing.PolynomialBaseline(Order=2, Indices=indices);
            spline = @(indices) patworks.preprocessing.SplineBaseline(Indices=indices);
            pqn = @(reference) patworks.preprocessing.PQN(Reference=reference);
            recursive = @(threshold) patworks.featureSelection.RecursivePLSSelector(MaxIterations=2, Threshold=threshold);
            vip = @(count) patworks.featureSelection.VIPSelector(fit(patworks.regression.PLS(NumComponents=count), cal.X, y));
            scaled = @(factor) patworks.adaptation.MetadataFunctionTransformer(Func=@(x) x * factor);
            branch = @(factor) patworks.compose.ColumnTransformer({"scaled", scaled(factor), "all"});
            p = cal.NumVariables;
            % Fitted step, step of the recipe, what the window names.
            cases = {baseline([1 300 600 p]), baseline([1 100 200 300]), "PolynomialBaseline: another Indices"; ...
                spline([1 300 600 p]), spline([1 100 600 p]), "SplineBaseline: another Indices"; ...
                pqn(mean(cal.X, 1)), pqn(cal.X(1, :)), "PQN: another ReferenceSpectrum"; ...
                pqn(mean(cal.X, 1)), pqn([]), "PQN: another ReferenceSpectrum"; ...
                recursive(0.01), recursive(0.2), "RecursivePLSSelector: another Threshold"; ...
                vip(3), vip(1), "VIPSelector: another "; ...
                scaled(2), scaled(3), "MetadataFunctionTransformer: another Func"; ...
                branch(2), branch(3), "ColumnTransformer: another Branches"};
            for k = 1:size(cases, 1)
                fitted = fit(patworks.Pipeline({cases{k, 1}, pls}), cal, y);
                app = testCase.launch(fitted, d, Recipe=patworks.Pipeline(cases(k, 2)), Splits=splits);
                button = control(app, 'RunCV');
                testCase.verifyEqual(string(button.Enable), "off", cases{k, 3});
                testCase.verifySubstring(string(button.Tooltip), "step 1, " + cases{k, 3});
            end
            % The same recipe written twice is the same: its two function
            % handles have one text and captured one value.
            same = {scaled(2), scaled(2); branch(2), branch(2); baseline([1 300 600 p]), baseline([1 300 600 p])};
            for k = 1:size(same, 1)
                given = patworks.Pipeline({same{k, 1}, pls});
                app = testCase.launch(fit(given, cal, y), d, Recipe=patworks.Pipeline(same(k, 2)), Splits=splits);
                app.runCrossValidation();
                expected = patworks.modelSelection.crossValidate(given, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
                testCase.verifyEqual(app.result().CV.OutOfFoldPredictions, expected.OutOfFoldPredictions, ...
                    class(same{k, 1}), RelTol=1e-12);
            end
        end

        function aSchemaFirstPipelineHasEveryView(testCase)
            % A leading FeatureSchema fitted on data with axis units
            % requires them again: every view and explanation gets them. On
            % the calibration axis the schema changes nothing, so the same
            % Pipeline without it is the reference.
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            testCase.assertGreaterThan(strlength(d.AxisUnits), 0);
            pls = patworks.regression.PLS(NumComponents=4);
            fitted = fit(patworks.Pipeline({patworks.io.FeatureSchema(), patworks.preprocessing.SNV(), pls}), cal);
            plain = fit(patworks.Pipeline({patworks.preprocessing.SNV(), pls}), cal);
            testCase.assertTrue(isfield(fitted.Steps{1}.Schema, 'XAxisUnits'));
            app = testCase.launch(fitted, d);
            reference = testCase.launch(plain, d);
            testCase.verifyTrue(isequaln(app.Table, reference.Table));
            row = find(app.Table.Training, 1) + 4;
            for each = [app, reference]
                each.selectSample(row);
                each.setExplain("Intervals", 4);
                each.setExplain("Repeats", 2);
                each.setExplain("Permutations", 2);
                each.setExplain("Background", 4);
            end
            for kind = ["spectrum" "qcontrib" "t2contrib" "lvpath" "inner" "cookspath" "spectra"]
                app.showDrill(kind);
                reference.showDrill(kind);
                prompt = control(app, 'DrillPrompt');
                testCase.verifyEqual(string(prompt.Visible), "off", kind + ": " + string(prompt.String));
                testCase.verifyEqual(drawnLines(app), drawnLines(reference), kind);
            end
            for kind = ["williams" "t2q" "cooks" "scores" "qresidual" "free"]
                app.showMap(kind);
                testCase.verifyEqual(app.Views.Map.Prompt, "", kind);
                testCase.verifyTrue(infoFits(app.Views.Map), kind + ": " + app.Views.Map.InfoString);
            end
            for each = [app, reference]
                each.computeImportance();
                each.computeShapley();
                each.computeEffects();
            end
            r = app.result();
            expected = reference.result();
            testCase.verifyEqual(r.Importance.MeanImportance, expected.Importance.MeanImportance, AbsTol=1e-12);
            testCase.verifyEqual(r.Shapley{1}.Values, expected.Shapley{1}.Values, AbsTol=1e-12);
            testCase.verifyEqual(r.ALE.Effects, expected.ALE.Effects, AbsTol=1e-12);
            testCase.verifySubstring(string(app.generateCode()), "rmfield(data.metadata(), ""SampleIDs"")");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
            app.setMethod("refit");
            T = patworks.diagnostics.sampleDiagnostics(fitted, d, Method="refit", NJobs=1);
            testCase.verifyTrue(isequaln(app.Table, T));
        end

        function kernelAndTreeModelsShowTheirParameters(testCase)
            % Tier 1 and 3 for models without latent variables.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            lssvm = fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1));
            app = testCase.launch(lssvm, d);
            testCase.verifyEqual(app.MapKind, "alphas");
            testCase.verifyEqual(app.Views.Map.Y, lssvm.Alpha(:, 1), AbsTol=1e-12);
            testCase.verifySubstring(string(control(app, 'ModelText').Text), "Gamma 10");
            testCase.verifyNotEmpty(app.Available.scores);
            app.setExplain("Intervals", 4);
            app.setExplain("Repeats", 2);
            app.computeImportance();
            r = app.result();
            T = r.Table;
            testCase.verifyEqual(T.Predicted, predict(lssvm, d), AbsTol=1e-12);
            testCase.verifyEqual(T.Residual, T.Reference - T.Predicted);
            testCase.verifyEqual(T.Properties.VariableNames, ...
                {'Row', 'SampleID', 'Occurrence', 'Cohort', 'Training', 'Reference', 'Predicted', 'Residual'});
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=lssvm, data=d));
            % The importance is on the test rows, the held-out ones.
            testCase.verifyEqual(size(r.Importance.Importance), [4 2]);

            forest = fit(patworks.regression.RandomForest(NumTrees=10, NJobs=1), cal, cal.Y(:, 1));
            trees = testCase.launch(forest, d);
            testCase.verifyEqual(trees.DrillKind, "treeimportance");
            main = findall(trees.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData, reshape(forest.ImpurityImportance, 1, []));
            testCase.verifySubstring(string(control(trees, 'ModelText').Text), "OOBError");
            testCase.verifySubstring(trees.Available.alphas, "dual coefficients");
            testCase.verifySubstring(trees.Available.williams, "sampleDiagnostics");
            testCase.verifyEqual(decisions(trees.result()), runScript(trees.generateCode(), fitted=forest, data=d));
        end

        function classifiersExplainOneClassScore(testCase)
            d = irisWithTest();
            cal = d.role("calibration");
            y = string(cal.classLabels());
            fitted = fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)}), cal, y);
            app = testCase.launch(fitted, d);
            testCase.verifyEqual(app.Task, "classification");
            % The PLS-DA triage: T² vs Q of its latent space; no studentized
            % residual and no Cook's distance, each with its reason.
            testCase.verifyEqual(app.MapKind, "t2q");
            testCase.verifySubstring(app.Available.williams, "PLSDA");
            testCase.verifySubstring(app.Available.cooks, "PLS-DA");
            testCase.verifyEqual(app.Available.qcontrib, "");
            testCase.verifyEqual(app.Available.shapley, "");
            testCase.verifyEqual(app.PredictionKind, "score");
            app.setClass("virginica");
            testCase.verifyEqual(app.ClassLabel, "virginica");
            % The triage of the class indicator of virginica (Response = its index).
            index = find(string(fitted.Steps{end}.Classes) == "virginica");
            [T, limits] = patworks.diagnostics.sampleDiagnostics(fitted, d, Response=index, NJobs=1);
            testCase.verifyTrue(isequaln(app.Table, T));
            testCase.verifyTrue(isequaln(app.Limits, limits));
            testCase.verifyEqual(app.Views.Map.X, T.T2, AbsTol=1e-12);
            gateway = patworks.explain.PredictionGateway(fitted, ClassLabel="virginica", ...
                Metadata=struct("XAxis", d.Axis));
            testCase.verifyEqual(app.Views.Predictions.Y, predict(gateway, d.X), AbsTol=1e-12);
            app.selectSample(5);
            app.computeShapley();
            app.computeImportance();
            r = app.result();
            testCase.verifyEqual(r.Table.PredictedClass, string(predict(fitted, d)));
            testCase.verifyEqual(r.Table.Class, string(d.classLabels()));
            testCase.verifyEqual(r.Shapley{1}.Provenance.ClassLabel, "virginica");
            testCase.verifySubstring(lower(string(r.Importance.Scoring)), "accuracy");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
            % Cross-validation: stratified default splits, accuracy. Its
            % out-of-fold labels are no class scores: the CV toggle is off
            % and says why.
            app.runCrossValidation();
            testCase.verifyFalse(app.UseCV);
            testCase.verifyEqual(string(control(app, 'UseCV').Enable), "off");
            testCase.verifySubstring(string(control(app, 'UseCV').Tooltip), "not class scores");
            testCase.verifyError(@() app.useCrossValidated(true), 'patworks:app:NotAvailable');
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=fitted, data=d));
        end

        function classifierParametersAreReadFromTheFittedObject(testCase)
            d = irisWithTest();
            cal = d.role("calibration");
            y = string(cal.classLabels());
            simca = fit(patworks.classification.SIMCA(NumComponents=2), cal, y);
            app = testCase.launch(simca, d);
            testCase.verifyEqual(app.MapKind, "simca");
            info = simca.diagnostics(d.X);
            testCase.verifyEqual(app.Views.Map.X, info.ReducedT2(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(app.Views.Map.Y, info.ReducedQ(:, 1), AbsTol=1e-12);
            testCase.verifySubstring(app.Available.williams, "SIMCA");
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=simca, data=d));
            % A sample that no class, or more than one, accepts reads "None" in the table, not an empty cell.
            shown = control(app, 'SampleTable').Data;
            predicted = string(predict(simca, d));
            testCase.assertTrue(any(predicted == ""));
            testCase.verifyEqual(shown.Predicted == "None", predicted(shown.Row) == "");

            svm = fit(patworks.classification.SVMDA(Kernel="rbf", NJobs=1), cal, y);
            machines = testCase.launch(svm, d);
            testCase.verifyEqual(machines.MapKind, "alphas");
            counts = machines.Views.Map.Y;
            testCase.verifyEqual(numel(counts), cal.NumSamples);
            testCase.verifyTrue(all(counts >= 0 & counts <= numel(svm.BinaryModels)));
            used = sum(cellfun(@(m) numel(m.SupportIndices), svm.BinaryModels));
            testCase.verifyEqual(sum(counts), used);
            testCase.verifySubstring(string(control(machines, 'ModelText').Text), "binary machines");
        end

        function nestedPipelineShowsTheFlatModel(testCase)
            % Pipeline({SNV, Pipeline({SavGol, PLS})}) is the model
            % Pipeline({SNV, SavGol, PLS}): the same views, tables and code.
            d = denseSpectra(40, 60);
            cal = d.role("calibration");
            snv = patworks.preprocessing.SNV();
            savgol = patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1);
            pls = patworks.regression.PLS(NumComponents=3);
            recipe = patworks.Pipeline({snv, savgol});
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=4);
            flat = fit(patworks.Pipeline({snv, savgol, pls}), cal);
            nested = fit(patworks.Pipeline({snv, patworks.Pipeline({savgol, pls})}), cal);
            reference = testCase.launch(flat, d, Recipe=recipe, Splits=splits);
            app = testCase.launch(nested, d, Recipe=recipe, Splits=splits);
            testCase.verifyEqual(app.Available, reference.Available);
            for window = [reference app]
                window.selectSample(7);
            end
            for map = ["williams" "t2q" "cooks" "scores"]
                reference.showMap(map);
                app.showMap(map);
                testCase.verifyEqual(app.Views.Map.X, reference.Views.Map.X, 'AbsTol', 1e-12, map);
                testCase.verifyEqual(app.Views.Map.Y, reference.Views.Map.Y, 'AbsTol', 1e-12, map);
            end
            for drill = ["spectrum" "spectra" "qcontrib" "t2contrib" "inner" "loadings" "variance" ...
                    "coefficients" "xweights" "rotations"]
                reference.showDrill(drill);
                app.showDrill(drill);
                testCase.verifyTrue(isequaln(drawnLines(app), drawnLines(reference)), drill);
            end
            testCase.verifyEqual(app.summary().Steps, reference.summary().Steps);
            testCase.verifyEqual(height(app.summary().Steps), 3);

            reference.runCrossValidation();
            app.runCrossValidation();
            r = app.result();
            testCase.verifyTrue(isequaln(r.Table, reference.result().Table));
            testCase.verifyTrue(isequaln(r.Limits, reference.result().Limits));
            testCase.verifyEqual(r.CV.OutOfFoldPredictions, reference.result().CV.OutOfFoldPredictions, AbsTol=1e-12);
            code = app.generateCode();
            testCase.verifyEqual(code, reference.generateCode());
            testCase.verifyTrue(isequaln(decisions(r), ...
                runScript(code, fitted=nested, data=d, recipe=recipe, splits=splits)));

            % StepNames= names the steps as they are counted.
            named = testCase.launch(nested, d, StepNames=["scatter" "derivative" "model"]);
            testCase.verifyEqual(named.summary().Steps.Name, ["scatter"; "derivative"; "model"]);
            testCase.verifyError(@() patworks.app.Diagnostics(nested, d, StepNames=["scatter" "rest"], ...
                Visible="off"), 'patworks:app:StepNames');
        end

        function simcaShowsTheContributionsOfOneClassModel(testCase)
            % Item: SIMCA per-class contributions and its class score.
            d = irisWithTest();
            cal = d.role("calibration");
            y = string(cal.classLabels());
            simca = fit(patworks.classification.SIMCA(NumComponents=2), cal, y);
            app = testCase.launch(simca, d);
            testCase.verifyEqual(app.Available.qcontrib, "");
            testCase.verifyEqual(app.Available.shapley, "");
            app.setClass("versicolor");
            app.selectSample(7);
            app.showDrill("qcontrib");
            C = patworks.diagnostics.modelContributions(simca, d.X, Class="versicolor", ...
                Metadata=struct('XAxis', d.Axis));
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData, C.QAmplitude(7, :), AbsTol=1e-12);
            app.showDrill("t2contrib");
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData, C.T2Amplitude(7, :), AbsTol=1e-12);
            testCase.verifySubstring(app.Graphics.Header.Info, "versicolor");
            % The definition of the class score, short under the title and
            % whole in the tooltip.
            testCase.verifyTrue(infoFits(app.Views.Predictions), app.Views.Predictions.InfoString);
            testCase.verifyTrue(infoFits(app.Views.Map), app.Views.Map.InfoString);
            testCase.verifySubstring(string(control(app, 'PredictionKind').Tooltip), "negative reduced distance");
            % The class score is the negative reduced distance (PredictionGateway).
            info = simca.diagnostics(d.X);
            c = find(string(simca.Classes) == "versicolor");
            testCase.verifyEqual(app.Views.Predictions.Y, -hypot(info.ReducedQ(:, c), info.ReducedT2(:, c)), ...
                AbsTol=1e-12);
            app.setExplain("Permutations", 2);
            app.computeShapley();
            r = app.result();
            testCase.verifyEqual(r.Shapley{1}.BaseValue + sum(r.Shapley{1}.Values), ...
                -hypot(info.ReducedQ(7, c), info.ReducedT2(7, c)), AbsTol=1e-8);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=simca, data=d));
        end

        function knnExplainsItsVoteShare(testCase)
            % Item: the k-NN class score is the vote share, so Tier 1 runs on it.
            d = irisWithTest();
            cal = d.role("calibration");
            knn = fit(patworks.classification.KNN(NumNeighbors=5), cal, string(cal.classLabels()));
            app = testCase.launch(knn, d);
            testCase.verifyEqual(app.Available.shapley, "");
            testCase.verifyEqual(app.Available.pdp, "");
            app.setClass("virginica");
            shares = predictProba(knn, d.X);
            c = find(string(knn.Classes) == "virginica");
            testCase.verifyEqual(app.Views.Predictions.Y, shares(:, c), AbsTol=1e-12);
            app.setExplain("Intervals", 2);
            app.setExplain("Interval", 2);
            app.setExplain("GridPoints", 4);
            app.setExplain("Bins", 3);
            app.computeEffects();
            r = app.result();
            testCase.verifyEqual(r.PartialDependence.Provenance.ClassLabel, "virginica");
            testCase.verifyTrue(all(r.PartialDependence.ICE >= 0 & r.PartialDependence.ICE <= 1, 'all'));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=knn, data=d));
        end

        function effectsOfAPickedIntervalOnCalibrationRows(testCase)
            % Item: partial dependence and ALE of one interval, on Compute only,
            % with the calibration rows; equal to the public calls.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            testCase.verifyEmpty(app.result().PartialDependence, 'Nothing before Compute.');
            app.showDrill("pdp");
            testCase.verifySubstring(string(control(app, 'DrillPrompt').String), "Press Effects");
            app.setExplain("Intervals", 6);
            app.setExplain("Interval", 3);
            app.setExplain("GridPoints", 5);
            app.setExplain("Bins", 4);
            testCase.verifyEmpty(app.result().ALE, 'Settings compute nothing.');
            key(app, 'e');
            r = app.result();
            edges = round(linspace(1, d.NumVariables + 1, 7));
            columns = edges(3):edges(4) - 1;
            column = columns(ceil(numel(columns) / 2));
            cal = d.role("calibration");
            meta = axisOf(d);
            testCase.verifyTrue(isequaln(r.PartialDependence, patworks.explain.partialDependence(fitted, ...
                cal.X, Feature=column, NumGridPoints=5, Metadata=meta, MaxEvaluations=200000)));
            testCase.verifyTrue(isequaln(r.ALE, patworks.explain.accumulatedLocalEffects(fitted, ...
                cal.X, Feature=column, NumBins=4, Metadata=meta, MaxEvaluations=200000)));
            testCase.verifyEqual(r.PartialDependence.ReferenceCount, cal.NumSamples);
            testCase.verifyEqual(app.DrillKind, "pdp");
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData(:), r.PartialDependence.PartialDependence, AbsTol=1e-12);
            app.showDrill("ale");
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData(:), r.ALE.Effects, AbsTol=1e-12);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
            % Another interval: the effects go until computed again; undo brings them back.
            app.setExplain("Interval", 4);
            testCase.verifyEmpty(app.result().PartialDependence);
            app.undo();
            testCase.verifyTrue(isequaln(app.result().PartialDependence, r.PartialDependence));
        end

        function escStopsImportanceAndTheGroupsEqualTheSingleCall(testCase)
            % Item: permutation importance runs one group at a time; Esc
            % stops between groups, a second press resumes, and the result
            % is identical to one permutationImportance call.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.setExplain("Intervals", 5);
            app.setExplain("Repeats", 3);
            app.ProgressFcn = @(a, k, ~) escapeAt(a, k, 2);
            app.computeImportance();
            testCase.verifyFalse(app.IsRunning);
            testCase.verifyEmpty(app.result().Importance, 'Stopped: nothing shown.');
            testCase.verifySubstring(string(app.Status), "Stopped");
            seen = containers.Map('KeyType', 'double', 'ValueType', 'logical');
            app.ProgressFcn = @(~, k, ~) remember(seen, k);
            app.computeImportance();
            testCase.verifyEqual(sort(cell2mat(keys(seen))), 3:5, 'Resumed: groups 1 and 2 are not run again.');
            r = app.result();
            rows = find(~r.Table.Training & isfinite(r.Table.Reference));   % the held-out rows
            [groups, names] = intervals(d, 5);
            expected = patworks.explain.permutationImportance(fitted, d.X(rows, :), r.Table.Reference(rows), ...
                VariableGroups=groups, VariableGroupNames=names, NumRepeats=3, Seed=2300, ...
                Metadata=axisOf(d), MaxEvaluations=200000);
            testCase.verifyTrue(isequaln(r.Importance, expected));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
            % The budget of the whole call is checked before any group.
            app.setExplain("Repeats", 100);
            app.setExplain("MaxEvaluations", 1000);
            testCase.verifyError(@() app.computeImportance(), 'patworks:explain:Budget');
        end

        function stopButtonAndCommandPeriodStopARun(testCase)
            % iPad check 2026-12-12: no Esc key. The Stop button of the
            % status bar is on while a run is in progress (off otherwise)
            % and stops it, as Ctrl+. does; the compute buttons take two
            % rows and the sample text wraps in a sidebar that scrolls.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            stop = control(app, 'StopRun');
            testCase.verifyEqual(string(stop.Visible), "on");
            testCase.verifyEqual(string(stop.Enable), "off");
            app.setExplain("Intervals", 5);
            app.setExplain("Repeats", 3);
            states = containers.Map('KeyType', 'double', 'ValueType', 'any');
            app.ProgressFcn = @(a, k, ~) stopAt(a, k, 2, states);
            app.computeImportance();
            testCase.verifyEqual(states(2), "on", 'Stop is on during the run.');
            testCase.verifyFalse(app.IsRunning);
            testCase.verifyEqual(string(stop.Enable), "off");
            testCase.verifyEmpty(app.result().Importance, 'Stopped: nothing shown.');
            testCase.verifySubstring(string(app.Status), "Stopped");
            app.ProgressFcn = @(a, k, ~) commandPeriodAt(a, k, 3);   % groups 1 and 2 are kept
            app.computeImportance();
            testCase.verifyEmpty(app.result().Importance, 'Ctrl+. stops it too.');
            app.ProgressFcn = [];
            % The sidebar: two rows of compute buttons, the sample text in
            % a taller row, and it scrolls.
            importance = control(app, 'ComputeImportance');
            testCase.verifyNumElements(importance.Parent.RowHeight, 2);
            testCase.verifyNumElements(importance.Parent.ColumnWidth, 3);
            testCase.verifyEqual(string(importance.Parent.Parent.Scrollable), "on");
            testCase.verifyEqual(string(control(app, 'SampleText').WordWrap), "on");
        end

        function escStopsARefitCooksDistanceThatEqualsTheSingleCall(testCase)
            % Item: Cook's distance "refit" one deleted row at a time; Esc
            % stops between rows, choosing Refit again resumes, and the
            % table is identical to sampleDiagnostics(Method="refit").
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.ProgressFcn = @(a, k, ~) escapeAt(a, k, 3);
            app.setMethod("refit");
            testCase.verifyEqual(app.Method, "conditional", 'Stopped: the method is unchanged.');
            testCase.verifyFalse(app.IsRunning);
            app.ProgressFcn = [];
            app.setMethod("refit");
            testCase.verifyEqual(app.Method, "refit");
            [T, limits] = patworks.diagnostics.sampleDiagnostics(fitted, d, Method="refit", NJobs=1);
            r = app.result();
            testCase.verifyTrue(isequaln(r.Table, T));
            testCase.verifyTrue(isequaln(r.Limits, limits));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
            app.showMap("cooks");
            expected = T.CooksDistance;
            expected(~isfinite(expected)) = 0;   % new rows: on the axis, marked not applicable
            testCase.verifyEqual(app.Views.Map.Y, expected, AbsTol=1e-12);
        end

        function newRowsGetTheirOwnLimitsAndNoInventedCooks(testCase)
            % Cook's distance is defined for calibration rows only: new
            % rows (NaN) stay on the map, on the axis in grey and keyed
            % "not applicable", never dropped; T² vs Q draws each cohort's
            % limit and names both.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            T = app.Table;
            testCase.verifyTrue(all(isnan(T.CooksDistance(~T.Training))), 'Cook''s is NaN for new rows.');
            testCase.verifyTrue(all(isfinite(T.CooksDistance(T.Training))));
            app.showMap("cooks");
            testCase.verifyEqual(app.Views.Map.X, T.Row, 'Every row on the map.');
            testCase.verifyEqual(app.Views.Map.Y(T.Training), T.CooksDistance(T.Training), AbsTol=1e-12);
            testCase.verifyEqual(app.Views.Map.Y(~T.Training), zeros(nnz(~T.Training), 1));
            info = string(app.Views.Map.InfoString);
            testCase.verifySubstring(info, "Calibration rows only");
            testCase.verifySubstring(info, nnz(~T.Training) + " new rows grey");
            testCase.verifySubstring(info, "|studentized| > 2");
            testCase.verifySubstring(string(control(app, 'MapKind').Tooltip), ...
                "not applicable to the " + nnz(~T.Training) + " new rows");
            app.selectSample(testRow(d, 1));
            testCase.verifySubstring(string(control(app, 'SampleText').Text), "Cook's not defined for new rows");
            % Two T² limits: ReducedT2 divides each cohort by its own.
            L = app.Limits;
            testCase.verifyEqual(T.ReducedT2(T.Training), T.T2(T.Training) / L.T2CalibrationLimit, RelTol=1e-12);
            testCase.verifyEqual(T.ReducedT2(~T.Training), T.T2(~T.Training) / L.T2PredictionLimit, RelTol=1e-12);
            testCase.verifyNotEqual(L.T2PredictionLimit, L.T2CalibrationLimit);
            app.showMap("t2q");
            vertical = findall(app.Axes.Map, 'Tag', 'PATworksLimitX');
            testCase.verifyEqual(vertical.Value, L.T2CalibrationLimit, RelTol=1e-12);
            curve = findall(app.Axes.Map, 'Tag', 'PATworksSecondCurve');
            testCase.verifyEqual(curve.XData, [L.T2PredictionLimit L.T2PredictionLimit], RelTol=1e-12);
            upright = findall(app.Axes.Map, 'Tag', 'PATworksSecondX');
            testCase.verifyEqual(upright.Value, L.T2PredictionLimit, RelTol=1e-12);
            testCase.verifyEqual(string(upright.Visible), "on");
            % Dotted, with a legend entry that says which rows it is for.
            testCase.verifyEqual(string(curve.LineStyle), ":");
            testCase.verifyTrue(any(string(app.Axes.Map.Legend.String) == "T² 95 % (new rows)"));
            % The legend names the limits briefly; the info line has their values.
            key = findall(app.Axes.Map, 'Tag', 'PATworksLimitKey');
            testCase.verifyEqual(string(key.DisplayName), "95 % limits");
            info = string(app.Views.Map.InfoString);
            testCase.verifySubstring(info, sprintf('T² %.3g calibration', L.T2CalibrationLimit));
            testCase.verifySubstring(info, sprintf('%.3g new rows', L.T2PredictionLimit));
            % Each upper tile has its own legend, inside its axes, in the
            % corner its points leave clearest as MATLAB works it out
            % (never "best", which the browser places).
            for name = ["Map", "Predictions"]
                testCase.verifyTrue(ismember(string(app.Axes.(name).Legend.Location), ...
                    ["northeast", "northwest", "southeast", "southwest"]), name);
                verifyLegendIsClear(testCase, app.Views.(name), name);
            end
            % Without new rows there is one limit, the calibration one.
            cal = d.role("calibration");
            only = testCase.launch(fitted, cal);
            only.showMap("t2q");
            curve = findall(only.Axes.Map, 'Tag', 'PATworksSecondCurve');
            testCase.verifyTrue(all(isnan(curve.XData)));
            vertical = findall(only.Axes.Map, 'Tag', 'PATworksLimitX');
            testCase.verifyEqual(vertical.Value, only.Limits.T2CalibrationLimit, RelTol=1e-12);
        end

        function aSingleResponseModelOnSeveralResponsesOpens(testCase)
            % Review: a PLS1 on data with two Y columns gets the triage of
            % its own response (the data's other column is not its Y); a
            % PLS2 on both is cross-validated as a PLS2.
            [d, ~] = beerPLS();
            d2 = patworks.SpectralData(d.X, Axis=d.Axis, AxisUnits=d.AxisUnits, ...
                Y=[d.Y(:, 1), sqrt(abs(d.Y(:, 1))) + 0.01 * (1:d.NumSamples).'], Samples=d.Samples);
            cal = d2.role("calibration");
            pls1 = fit(patworks.regression.PLS(NumComponents=3), cal, cal.Y(:, 2));
            app = testCase.launch(pls1, d2, Response=2);
            [T, limits] = patworks.diagnostics.sampleDiagnostics(pls1, d2.response(2), NJobs=1);
            r = app.result();
            testCase.verifyTrue(isequaln(r.Table, T));
            testCase.verifyTrue(isequaln(r.Limits, limits));
            testCase.verifySubstring(string(app.generateCode()), ".response(2)");
            app.setMethod("refit");
            [T, ~] = patworks.diagnostics.sampleDiagnostics(pls1, d2.response(2), Method="refit", NJobs=1);
            testCase.verifyTrue(isequaln(app.Table, T));
            app.runCrossValidation();
            r = app.result();
            testCase.verifySize(r.CV.OutOfFoldPredictions, [cal.NumSamples 1]);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=pls1, data=d2));

            pls2 = fit(patworks.regression.PLS(NumComponents=3), cal, cal.Y);
            both = testCase.launch(pls2, d2, Response=2);
            [T, ~] = patworks.diagnostics.sampleDiagnostics(pls2, d2, Response=2, NJobs=1);
            testCase.verifyTrue(isequaln(both.Table, T));
            both.runCrossValidation();
            r = both.result();
            testCase.verifySize(r.CV.OutOfFoldPredictions, [cal.NumSamples 2], ...
                'Refitted on both responses, as the model was.');
            testCase.verifyEqual(both.Views.Predictions.Y(find(T.Training, 1)), ...
                r.CV.OutOfFoldPredictions(1, 2), AbsTol=1e-12);
            testCase.verifyEqual(decisions(r), runScript(both.generateCode(), fitted=pls2, data=d2));
        end

        function importanceSaysWhichRowsItUses(testCase)
            % Review: without held-out rows the importance is on the
            % training rows and says so; a held-out row without a label is
            % left out (and not ranked as misclassified).
            [d, fitted] = beerPLS();
            cal = d.role("calibration");
            X = cal.X;
            y = cal.Y(:, 1);
            app = testCase.launch(fitted, X, y);
            app.setExplain("Intervals", 4);
            app.setExplain("Repeats", 2);
            app.computeImportance();
            r = app.result();
            testCase.verifyEqual(r.ImportanceOn, cal.NumSamples + " calibration rows (training data: optimistic)");
            testCase.verifySubstring(app.Graphics.Header.Info, "training data: optimistic");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, X=X, y=y));

            iris = irisWithTest();
            samples = iris.Samples;
            samples.Class = string(samples.Class);
            samples.Class(5) = missing;   % a test row without a label
            iris = patworks.SpectralData(iris.X, Axis=iris.Axis, Samples=samples, Name="iris");
            irisCal = iris.role("calibration");
            knn = fit(patworks.classification.KNN(NumNeighbors=5), irisCal, string(irisCal.classLabels()));
            other = testCase.launch(knn, iris);
            testCase.verifyNotEqual(other.Order(1), 5, 'An unlabelled row is not misclassified.');
            other.setExplain("Repeats", 2);
            other.computeImportance();
            r = other.result();
            testCase.verifyEqual(r.ImportanceOn, (numel(5:5:iris.NumSamples) - 1) + " held-out rows");
            testCase.verifyEqual(decisions(r), runScript(other.generateCode(), fitted=knn, data=iris));
        end

        function rankDeficientPLSIsDiagnosedOnItsStableComponents(testCase)
            % Review num-1: SNV on three kept variables has rank 2; a PLS
            % with 3 components keeps 2 stable ones. The triage must open,
            % with the studentized residual on those, and say how many.
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'patworks:regression:UnstableComponents'));
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            window = [d.Axis(10) d.Axis(12)];
            fitted = fit(patworks.Pipeline({patworks.preprocessing.RangeSelector(Ranges=window), ...
                patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=3)}), cal, cal.Y(:, 1));
            testCase.assumeLessThan(fitted.Steps{end}.MaxStableComponents, 3, 'The X must be rank-deficient.');
            [T, limits] = patworks.diagnostics.sampleDiagnostics(fitted, d, NJobs=1);
            testCase.verifyEqual(limits.StableComponents, double(fitted.Steps{end}.MaxStableComponents));
            testCase.verifyEqual(limits.NumComponents, 3);
            testCase.verifyTrue(all(isfinite(T.StudentizedResidual)));
            app = testCase.launch(fitted, d);
            testCase.verifyTrue(isequaln(app.Table, T));
            % The label, the score pair and the variance use the stable
            % components only (the others have zero scores).
            stable = limits.StableComponents;
            testCase.verifyEqual(app.ModelLabel, "PLS · 3 LV (" + stable + " stable)");
            testCase.verifyEqual(app.Variance.Component, (1:stable).');
            testCase.verifyError(@() app.showComponents([1 stable + 1]), 'patworks:app:Components');
            testCase.verifyEqual(control(app, 'ScoreX').Limits, [1 max(2, stable)]);
            % The refit Cook's distance is that of the stable components
            % too, as the call the generated code writes gives it.
            app.setMethod("refit");
            [T, limits] = patworks.diagnostics.sampleDiagnostics(fitted, d, Method="refit", NJobs=1);
            testCase.assertTrue(any(isfinite(T.CooksDistance)), 'The refits must keep the stable components.');
            testCase.verifyTrue(isequaln(app.Table, T));
            testCase.verifyTrue(isequaln(app.Limits, limits));
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=fitted, data=d));
        end

        function aRestoreFromOlderNumericsDropsItsCaches(testCase)
            % A Restore saved before the numerics changed (its InputStamp
            % without this version) reopens with its view and decisions,
            % but computes the tables again instead of reusing them.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.runCrossValidation();
            app.showMap("t2q");
            app.selectSamples([4 9]);
            restore = app.result().Restore;
            testCase.verifySubstring(restore.InputStamp, "|numerics ");
            same = testCase.launch(fitted, d, Restore=restore);
            testCase.verifyEqual(same.Restored, "state+cache");
            testCase.verifyNotEmpty(same.result().CV);
            old = restore;
            old.InputStamp = extractBefore(restore.InputStamp, "|numerics");
            again = testCase.launch(fitted, d, Restore=old);
            testCase.verifyEqual(again.Restored, "state");
            testCase.verifyEqual(again.MapKind, "t2q");
            testCase.verifyEqual(again.Selection, [4; 9]);
            testCase.verifyEmpty(again.result().CV, 'The old cross-validation is not reused.');
            [T, limits] = patworks.diagnostics.sampleDiagnostics(fitted, d, NJobs=1);
            testCase.verifyTrue(isequaln(again.Table, T));
            testCase.verifyTrue(isequaln(again.Limits, limits));
        end

        function robustRowsAtRoundingLevelAreInliers(testCase)
            % Review num-2: with X of rank A every orthogonal distance is
            % rounding noise and the cutoff 0; those rows are inliers with
            % Q = 0, as RobustPLS counts them, never orthogonal outliers.
            % Two well-conditioned variables and two components: the
            % residual of every row is rounding noise (a near-collinear pair
            % of wavelengths is not: there OD is a real, small distance).
            stream = RandStream('mt19937ar', 'Seed', 17);
            X = randn(stream, 50, 2);
            y = X * [1; -0.5] + 0.1 * randn(stream, 50, 1);
            roles = repmat("calibration", 50, 1);
            roles(5:5:end) = "test";
            d = patworks.SpectralData(X, Y=y, Samples=table(roles, 'VariableNames', {'Role'}));
            cal = d.role("calibration");
            robust = fit(patworks.regression.RobustPLS(NumComponents=2), cal, cal.Y);
            [T, limits] = patworks.diagnostics.sampleDiagnostics(robust, d, NJobs=1);
            testCase.verifyEqual(T.Q, zeros(height(T), 1));
            testCase.verifyEqual(T.ReducedQ, zeros(height(T), 1));
            testCase.verifyFalse(any(T.Archetype == "spectral-residual"));
            testCase.verifyGreaterThan(limits.QCritical, 0);
        end

        function newRowsAndRobustResidualsCountInTheOrder(testCase)
            % Review: the table order (and so the default Shapley rows)
            % counts the prediction-form |studentized| / 2 of a row without
            % Cook's distance, and RobustPLS's |standardized residual| over
            % its cutoff.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            T = app.Table;
            influence = T.NormalizedCooksD;
            influence(isnan(influence)) = T.AbsStudentizedY(isnan(influence)) / 2;
            key = max([T.ReducedT2, T.ReducedQ, influence], [], 2);
            key(isnan(key)) = -Inf;
            [~, expected] = sort(key, 'descend');
            testCase.verifyEqual(app.Order, expected);
            testCase.verifyTrue(all(isfinite(key(~T.Training))), 'New rows count with their residual.');

            cal = d.role("calibration");
            robust = fit(patworks.regression.RobustPLS(NumComponents=2), cal, cal.Y(:, 1));
            other = testCase.launch(robust, d);
            T = other.Table;
            L = other.Limits;
            key = max([T.ReducedT2, T.ReducedQ, abs(T.StandardizedResidual) / L.StandardizedResidualCutoff], [], 2);
            key(isnan(key)) = -Inf;
            [~, expected] = sort(key, 'descend');
            testCase.verifyEqual(other.Order, expected);
        end

        function aRestoredRefitIsNotComputedOnOpening(testCase)
            % Review: a Restore with Method "refit" whose table is not in
            % its cache (other inputs, or keys of an older Restore) opens
            % with "conditional" and says so; nothing is computed.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.setMethod("refit");
            restore = app.result().Restore;
            same = testCase.launch(fitted, d, Restore=restore);
            testCase.verifyEqual(same.Method, "refit", 'Same inputs: the cached refit comes back.');
            cal = d.role("calibration");
            other = fit(patworks.regression.PLS(NumComponents=2), cal, cal.Y(:, 1));
            changed = testCase.launch(other, d, Restore=restore);
            testCase.verifyEqual(changed.Method, "conditional");
            testCase.verifySubstring(string(changed.Status), "not computed on opening");
            older = restore;
            older.Fields.TriageKeys = regexprep(older.Fields.TriageKeys, '\|.*$', '');
            old = testCase.launch(fitted, d, Restore=older);
            testCase.verifyEqual(old.Method, "conditional", 'Keys of an older Restore are not used.');
        end

        function mismatchedResponsesAreRefused(testCase)
            % Review: a model with 2 outputs on data with 3 responses has
            % no known pairing; the window refuses instead of pairing by position.
            [d, ~] = beerPLS();
            d3 = patworks.SpectralData(d.X, Axis=d.Axis, Y=[d.Y(:, 1), 2 * d.Y(:, 1) + 1, ...
                d.Y(:, 1).^2], Samples=d.Samples);
            cal = d3.role("calibration");
            two = fit(patworks.regression.PLS(NumComponents=3), cal, cal.Y(:, 2:3));
            testCase.verifyError(@() patworks.app.Diagnostics(two, d3, Visible="off"), ...
                'patworks:app:ResponseMismatch');
        end

        function cvIsIgnoredDuringARun(testCase)
            % Review: R during a refit run starts nothing and leaves the CV
            % view as it was.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.ProgressFcn = @(a, k, ~) pressAt(a, k, 2, 'r');
            app.setMethod("refit");
            testCase.verifyEmpty(app.result().CV);
            testCase.verifyFalse(app.UseCV);
            testCase.verifyEqual(app.Method, "refit");
        end

        function classifiersWithNumericAndCategoricalLabelsExplain(testCase)
            % Review cls-1: permutation importance of every catalogue
            % classifier with numeric and with categorical class labels,
            % in the window and in the generated code.
            base = irisWithTest();
            samples = base.Samples;
            samples.Code = double(categorical(string(samples.Class)));
            numeric = patworks.SpectralData(base.X, Axis=base.Axis, Samples=samples, ClassColumn="Code");
            samples.Class = categorical(string(samples.Class));
            named = patworks.SpectralData(base.X, Axis=base.Axis, Samples=samples, ClassColumn="Class");
            models = {patworks.classification.PLSDA(NumComponents=2), ...
                patworks.classification.SIMCA(NumComponents=2), ...
                patworks.classification.SVMDA(Kernel="rbf", NJobs=1), ...
                patworks.classification.KNN(NumNeighbors=5)};
            for data = {numeric, named}
                d = data{1};
                cal = d.role("calibration");
                for k = 1:numel(models)
                    fitted = fit(models{k}, cal, cal.classLabels());
                    app = testCase.launch(fitted, d);
                    app.setExplain("Intervals", 2);
                    app.setExplain("Repeats", 1);
                    app.computeImportance();
                    r = app.result();
                    testCase.verifyNotEmpty(r.Importance, class(models{k}));
                    testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d), ...
                        class(models{k}));
                end
            end
        end

        function tSquaredContributionsSumToTheTableT2(testCase)
            % Review cls-2: the squared T² amplitudes sum to the T² of the
            % table (N-1 score variances), as the axis label says.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            for row = [3 testRow(d, 2)]
                app.selectSample(row);
                app.showDrill("t2contrib");
                main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
                testCase.verifyEqual(sum(main.YData .^ 2), app.Table.T2(row), RelTol=1e-10);
            end
        end

        function aMatrixWithNumericClassLabelsOpens(testCase)
            % Review cls-3: numeric X with numeric class labels Y.
            d = irisWithTest();
            X = d.X;
            y = double(categorical(string(d.classLabels())));
            knn = fit(patworks.classification.KNN(NumNeighbors=5), X, y);
            app = testCase.launch(knn, X, y);
            testCase.verifyEqual(app.Task, "classification");
            app.setExplain("Intervals", 2);
            app.setExplain("Repeats", 1);
            app.computeImportance();
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=knn, X=X, y=y));
        end

        function reopensAsItWasWithoutComputingAgain(testCase)
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.setExplain("Intervals", 4);
            app.setExplain("Repeats", 2);
            app.computeImportance();
            app.flag(7, "noisy");
            app.showMap("cooks");
            app.showDrill("spectrum");
            app.selectSample(7);
            r = app.result();
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "restore.mat");
            restore = r.Restore;
            save(file, "restore");
            loaded = load(file, "restore");
            again = testCase.launch(fitted, d, Restore=loaded.restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.MapKind, "cooks");
            testCase.verifyEqual(again.DrillKind, "spectrum");
            testCase.verifyEqual(again.Selected, 7);
            testCase.verifyTrue(isequaln(decisions(again.result()), decisions(r)));
            % Other inputs: the decisions, never a computation on opening.
            cal = d.role("calibration");
            other = fit(patworks.regression.PLS(NumComponents=2), cal, cal.Y(:, 1));
            changed = testCase.launch(other, d, Restore=loaded.restore);
            testCase.verifyEqual(changed.Restored, "state");
            testCase.verifyEqual(changed.Flags.Row, 7);
            testCase.verifyEmpty(changed.result().Importance);
        end

        function keysAndClicksSelectAndFlag(testCase)
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            key(app, 'downarrow');
            first = app.Selected;
            testCase.verifyEqual(first, app.Order(1), 'The most atypical sample first.');
            key(app, 'downarrow');
            testCase.verifyEqual(app.Selected, app.Order(2));
            key(app, 'f');
            testCase.verifyEqual(app.Flags.Row, app.Order(2));
            key(app, 'u');
            testCase.verifyEqual(height(app.Flags), 0);
            key(app, 'escape');
            testCase.verifyEqual(app.Selected, 0);
            % A click (press and release without moving) on a point of the map.
            view = app.Views.Map;
            view.simulateGesture("normal", [view.X(12), view.Y(12)]);
            testCase.verifyEqual(app.Selected, 12);
            testCase.verifyEqual(view.Highlighted, 12);
            testCase.verifyEqual(app.Views.Predictions.Highlighted, 12);
            % The lower plot shows the contributions of the selected sample.
            app.showDrill("qcontrib");
            C = patworks.diagnostics.modelContributions(fitted, d.X, Metadata=struct('XAxis', d.Axis));
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData, C.QAmplitude(12, :), AbsTol=1e-12);
            key(app, 'rightarrow');
            testCase.verifyEqual(app.DrillKind, "t2contrib");
            close(app);
            testCase.verifyError(@() app.flag(1), 'patworks:app:Closed');
            testCase.verifyError(@() app.selectSample(1), 'patworks:app:Closed');
        end

        function explainedVarianceIsThatOfAnIndependentFit(testCase)
            % Percent of the calibration X and Y sum of squares per LV:
            % PLS against an independent NIPALS PLS1 with deflation
            % (||t||²·||p||² and ||t||²·q² over the centred sums of
            % squares), PCR against the SVD of the centred calibration X.
            [d, fitted] = beerPLS();
            cal = d.role("calibration");
            X0 = cal.X - mean(cal.X, 1);
            y0 = cal.Y(:, 1) - mean(cal.Y(:, 1));
            [xShare, yShare] = nipalsShares(X0, y0, 4);
            app = testCase.launch(fitted, d);
            testCase.verifyEqual(app.Available.variance, "");
            V = app.Variance;
            testCase.verifyEqual(V.Component, (1:4).');
            testCase.verifyEqual(V.X, 100 * xShare, RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(V.Y, 100 * yShare, RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(V.XCumulative, cumsum(100 * xShare), RelTol=1e-8);
            testCase.verifyEqual(V.YCumulative, cumsum(100 * yShare), RelTol=1e-8);
            % Nothing is computed on opening; the lower plot shows it on request.
            app.showDrill("variance");
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            second = findall(app.Axes.Drill, 'Tag', 'DrillSecond');
            cumX = findall(app.Axes.Drill, 'Tag', 'DrillCumX');
            cumY = findall(app.Axes.Drill, 'Tag', 'DrillCumY');
            testCase.verifyEqual(main.XData, 1:4);
            testCase.verifyEqual(main.YData, V.X.', AbsTol=1e-12);
            testCase.verifyEqual(second.YData, V.Y.', AbsTol=1e-12);
            testCase.verifyEqual(cumX.YData, V.XCumulative.', AbsTol=1e-12);
            testCase.verifyEqual(cumY.YData, V.YCumulative.', AbsTol=1e-12);
            testCase.verifySubstring(string(app.Graphics.Header.Info), "calibration rows");
            testCase.verifyEqual(string(app.Graphics.Legend.String), ...
                ["X per LV", "Y per LV", "X cumulative", "Y cumulative"]);
            % Room above 100 % for the legend, back after a zoom, and
            % automatic limits again for the next plot.
            testCase.verifyEqual(app.Axes.Drill.YLim, [-5 155]);
            testCase.verifyEqual(app.Axes.Drill.YTick, 0:25:100);
            app.Axes.Drill.YLim = [50 100];
            app.resetView();
            testCase.verifyEqual(app.Axes.Drill.YLim, [-5 155]);
            app.showDrill("loadings");
            loading = findall(app.Axes.Drill, 'Tag', 'DrillMain').YData;
            testCase.verifyEqual(app.Axes.Drill.YLim, ...
                patworks.app.internal.openLimits(min([loading, 0]), max([loading, 0])), RelTol=1e-12);
            testCase.verifyEqual(string(app.Axes.Drill.YTickMode), "auto");
            app.showDrill("variance");
            % The result is unchanged: the variance is a view.
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=fitted, data=d));

            % PCR: X from its PCA, Y from the regression on its orthogonal scores.
            pcr = fit(patworks.regression.PCR(NumComponents=3), cal, cal.Y(:, 1));
            [U, S, ~] = svd(X0, 'econ');
            singular = diag(S);
            expectedX = 100 * singular(1:3) .^ 2 / sum(singular .^ 2);
            expectedY = 100 * (U(:, 1:3).' * y0) .^ 2 / sum(y0 .^ 2);
            other = testCase.launch(pcr, d);
            testCase.verifyEqual(other.Variance.X, expectedX, RelTol=1e-8);
            testCase.verifyEqual(other.Variance.Y, expectedY, RelTol=1e-8, AbsTol=1e-10);

            % A model without latent variables says why, and shows nothing.
            lssvm = fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1));
            none = testCase.launch(lssvm, d);
            testCase.verifySubstring(none.Available.variance, "no latent variables");
            testCase.verifyEmpty(none.Variance);
            none.showDrill("variance");
            testCase.verifySubstring(string(control(none, 'DrillPrompt').String), "no latent variables");
            % RobustPLS has latent variables but no such ratio.
            robust = fit(patworks.regression.RobustPLS(NumComponents=2), cal, cal.Y(:, 1));
            robustApp = testCase.launch(robust, d);
            testCase.verifySubstring(robustApp.Available.variance, "RobustPLS");
        end

        function anyScorePairWithItsTwoT2Ellipses(testCase)
            % Scores of components I and J with the 2-component Hotelling
            % ellipses around the calibration scores of the pair: the
            % calibration limit (Beta form) and the prediction limit (F
            % form), checked against their closed forms for two components.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.showComponents([1 3]);
            testCase.verifyEqual(app.MapKind, "scores");
            testCase.verifyEqual(app.ScoreComponents, [1 3]);
            scores = transform(fitted, d.X);
            testCase.verifyEqual(app.Views.Map.X, scores(:, 1), AbsTol=1e-10);
            testCase.verifyEqual(app.Views.Map.Y, scores(:, 3), AbsTol=1e-10);
            isCal = lower(string(d.Samples.Role)) == "calibration";
            pair = scores(isCal, [1 3]);
            n = size(pair, 1);
            C = 0.95;
            calLimit = (n - 1)^2 / n * (1 - (1 - C)^(2 / (n - 3)));               % Beta^-1(C; 1, (n-3)/2)
            newLimit = 2 * (n^2 - 1) / (n * (n - 2)) * ((n - 2) / 2) * ((1 - C)^(-2 / (n - 2)) - 1);   % F^-1(C; 2, n-2)
            center = mean(pair, 1);
            covariance = cov(pair);
            radius = @(curve) sum(((curve - center) / covariance) .* (curve - center), 2);
            first = findall(app.Axes.Map, 'Tag', 'PATworksLimitCurve');
            second = findall(app.Axes.Map, 'Tag', 'PATworksSecondCurve');
            testCase.verifyEqual(radius([first.XData(:), first.YData(:)]), repmat(calLimit, numel(first.XData), 1), ...
                RelTol=1e-8);
            testCase.verifyEqual(radius([second.XData(:), second.YData(:)]), repmat(newLimit, numel(second.XData), 1), ...
                RelTol=1e-8);
            testCase.verifyLessThan(calLimit, newLimit);
            limitKey = findall(app.Axes.Map, 'Tag', 'PATworksLimitKey');
            testCase.verifySubstring(string(limitKey.DisplayName), "(calibration rows)");
            testCase.verifySubstring(string(second.DisplayName), "(new rows)");
            info = string(app.Views.Map.InfoString);
            testCase.verifySubstring(info, "Scores 1 vs 3");
            testCase.verifySubstring(info, sprintf('T² %.3g calibration, %.3g new rows', calLimit, newLimit));
            tip = string(control(app, 'MapKind').Tooltip);
            testCase.verifySubstring(tip, "calibration limit");
            testCase.verifySubstring(tip, "prediction limit");
            testCase.verifySubstring(string(app.Axes.Map.XLabel.String), "scores 1 (X ");
            % Keys step the pair (X, Y; Shift goes back), skipping the other axis.
            key(app, 'x');
            testCase.verifyEqual(app.ScoreComponents, [2 3]);
            key(app, 'x');
            testCase.verifyEqual(app.ScoreComponents, [4 3]);
            key(app, 'x', {'shift'});
            testCase.verifyEqual(app.ScoreComponents, [2 3]);
            key(app, 'y');
            testCase.verifyEqual(app.ScoreComponents, [2 4]);
            % The y spinner set to the x component swaps the two.
            spinner = control(app, 'ScoreY');
            spinner.Value = 2;
            spinner.ValueChangedFcn(spinner, []);
            testCase.verifyEqual(app.ScoreComponents, [4 2]);
            testCase.verifyEqual(control(app, 'ScoreX').Value, 4);
            testCase.verifyError(@() app.showComponents([2 2]), 'patworks:app:Components');
            testCase.verifyError(@() app.showComponents([1 5]), 'patworks:app:Components');
            % Only calibration rows: one ellipse, the calibration limit.
            only = testCase.launch(fitted, d.role("calibration"));
            only.showComponents([1 2]);
            second = findall(only.Axes.Map, 'Tag', 'PATworksSecondCurve');
            testCase.verifyTrue(all(isnan(second.XData)));
            % The pair is a view: the result is unchanged, Restore keeps it.
            r = app.result();
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
            again = testCase.launch(fitted, d, Restore=r.Restore);
            testCase.verifyEqual(again.ScoreComponents, [4 2]);
            testCase.verifyEqual(again.MapKind, "scores");
            % A model without scores says why.
            cal = d.role("calibration");
            lssvm = fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1));
            none = testCase.launch(lssvm, d);
            testCase.verifyError(@() none.showComponents([1 2]), 'patworks:app:NotAvailable');
        end

        function severalSamplesAreSelectedAndFlaggedAtOnce(testCase)
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.selectSamples([3 7 12]);
            testCase.verifyEqual(app.Selection, [3; 7; 12]);
            testCase.verifyEqual(app.Selected, 12);
            testCase.verifyEqual(sort(app.Views.Map.Highlighted), [3 7 12]);
            testCase.verifyEqual(app.Views.Map.Highlighted(1), 12, 'The current row first (it is named).');
            testCase.verifyEqual(sort(app.Views.Predictions.Highlighted), [3 7 12]);
            [~, at] = ismember([3; 7; 12], app.Order);
            testCase.verifyEqual(sort(reshape(control(app, 'SampleTable').Selection, [], 1)), sort(at));
            testCase.verifySubstring(string(control(app, 'SampleText').Text), "3 selected");
            % F flags every selected sample, each with its own statistics.
            key(app, 'f');
            r = app.result();
            testCase.verifyEqual(r.Flags.Row, [3; 7; 12]);
            for k = 1:3
                testCase.verifySubstring(r.Flags.Reason(k), "Q/Qlim");
            end
            testCase.verifyNotEqual(r.Flags.Reason(1), r.Flags.Reason(2));
            % A proposal only: nothing is excluded here.
            testCase.verifyEqual(height(r.Table), d.NumSamples);
            testCase.verifyEqual(r.Curation, patworks.Curation().excludeRows(d, [3; 7; 12], Reason=r.Flags.Reason));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
            key(app, 'u');
            testCase.verifyEqual(height(app.Flags), 0);
            % Shift+click adds a sample, or takes a selected one out.
            view = app.Views.Map;
            view.simulateGesture("extend", [view.X(20), view.Y(20)]);
            testCase.verifyEqual(app.Selection, [3; 7; 12; 20]);
            testCase.verifyEqual(app.Selected, 20);
            view.simulateGesture("extend", [view.X(7), view.Y(7)]);
            testCase.verifyEqual(app.Selection, [3; 12; 20]);
            % Shift+drag adds the samples in the box.
            xs = sort(view.X);
            ys = sort(view.Y);
            from = [xs(1) - 1, ys(1) - 1];
            to = [median(view.X), median(view.Y)];
            inside = find(view.X >= from(1) & view.X <= to(1) & view.Y >= from(2) & view.Y <= to(2));
            view.simulateGesture("extend", from, to);
            testCase.verifyEqual(app.Selection, unique([3; 12; 20; inside]));
            % A click selects one again; A adds the next of the table, Shift+A the previous.
            view.simulateGesture("normal", [view.X(12), view.Y(12)]);
            testCase.verifyEqual(app.Selection, 12);
            at = find(app.Order == 12);
            key(app, 'a');
            testCase.verifyEqual(app.Selection, unique(app.Order([at; min(at + 1, end)])));
            testCase.verifyEqual(app.Selected, app.Order(min(at + 1, end)));
            key(app, 'escape');
            testCase.verifyEmpty(app.Selection);
            testCase.verifyEqual(app.Selected, 0);
            % Restore keeps the selection: by row on the same inputs, by
            % SampleID and scan on others.
            app.selectSamples([4 9]);
            restore = app.result().Restore;
            again = testCase.launch(fitted, d, Restore=restore);
            testCase.verifyEqual(again.Selection, [4; 9]);
            testCase.verifyEqual(again.Selected, 9);
            cal = d.role("calibration");
            other = fit(patworks.regression.PLS(NumComponents=2), cal, cal.Y(:, 1));
            changed = testCase.launch(other, d, Restore=restore);
            testCase.verifyEqual(changed.Restored, "state");
            testCase.verifyEqual(changed.Selection, [4; 9]);
            testCase.verifyError(@() app.selectSamples([1 999]), 'patworks:app:SampleIndex');
        end

        function residualQQPlotOfTheCalibrationRows(testCase)
            % The studentized residuals e/(s·sqrt(1-h)) of the calibration
            % rows (computed here from the scores, s² = SSE/(n-A-1), h =
            % 1/n + t·inv(T'T)·t'), sorted against the normal quantiles of
            % the Blom positions, the line through the quartiles; the
            % selected calibration rows ringed.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            T = app.Table;
            calRows = find(T.Training);
            cal = d.role("calibration");
            scores = fitted.XScores;
            n = size(scores, 1);
            A = size(scores, 2);
            e = cal.Y(:, 1) - predict(fitted, cal.X);
            h = 1 / n + sum((scores / (scores.' * scores)) .* scores, 2);
            s = sqrt(sum(e .^ 2) / (n - A - 1));
            studentized = e ./ (s * sqrt(1 - h));
            testCase.verifyEqual(T.StudentizedResidual(calRows), studentized, RelTol=1e-8, AbsTol=1e-10);
            selected = [calRows(5); testRow(d, 2)];
            app.selectSamples(selected);
            app.showDrill("qq");
            testCase.verifyEqual(app.Available.qq, "");
            points = findall(app.Axes.Drill, 'Tag', 'DrillPoints');
            [ordered, order] = sort(studentized);
            testCase.verifyEqual(points.YData(:), ordered, RelTol=1e-8, AbsTol=1e-10);
            positions = ((1:n).' - 3/8) / (n + 1/4);
            % The quantiles: the normal CDF of each x is its Blom position.
            testCase.verifyEqual(0.5 * erfc(-points.XData(:) / sqrt(2)), positions, AbsTol=1e-12);
            % The reference line through (z(0.25), Q1) and (z(0.75), Q3).
            q = zeros(2, 1);
            p = [0.25; 0.75];
            for k = 1:2
                hi = find(positions >= p(k), 1);
                w = (p(k) - positions(hi - 1)) / (positions(hi) - positions(hi - 1));
                q(k) = ordered(hi - 1) + w * (ordered(hi) - ordered(hi - 1));
            end
            z = [-0.674489750196082; 0.674489750196082];
            reference = findall(app.Axes.Drill, 'Tag', 'DrillMean');
            slope = diff(q) / diff(z);
            testCase.verifyEqual(reference.YData(:), q(1) + slope * (reference.XData(:) - z(1)), AbsTol=1e-10);
            % Only the calibration row of the selection is ringed (the test row is not on it).
            ring = findall(app.Axes.Drill, 'Tag', 'DrillRing');
            testCase.verifyEqual(ring.YData(:), studentized(5), AbsTol=1e-10);
            testCase.verifyEqual(ring.XData(:), points.XData(find(order == 5)), AbsTol=1e-12); %#ok<FNDSB>
            testCase.verifySubstring(string(app.Graphics.Header.Info), "(i−3/8)/(n+1/4)");
            % No point on the frame; a line plot after it fills the width.
            testCase.verifyLessThan(app.Axes.Drill.XLim(1), min(points.XData));
            testCase.verifyGreaterThan(app.Axes.Drill.XLim(2), max(points.XData));
            app.showDrill("spectrum");
            testCase.verifyEqual(string(app.Axes.Drill.XLimitMethod), "tight");
            app.showDrill("qq");
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=fitted, data=d));
            % Regression models with a studentized residual only.
            iris = irisWithTest();
            irisCal = iris.role("calibration");
            plsda = fit(patworks.classification.PLSDA(NumComponents=2), irisCal, string(irisCal.classLabels()));
            classifier = testCase.launch(plsda, iris);
            testCase.verifySubstring(classifier.Available.qq, "classifier");
            classifier.showDrill("qq");
            testCase.verifySubstring(string(control(classifier, 'DrillPrompt').String), "classifier");
            lssvm = fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1));
            testCase.verifySubstring(testCase.launch(lssvm, d).Available.qq, "leverage");
        end

        function robustAndKernelScorePairsUseTheirOwnT2(testCase)
            % Review num-1: RobustPLS defines T² robustly, so its scores map
            % draws one robust ellipse (ScoreCenter, ScoreCovariance of the
            % pair, cutoff chi2(C; 2) = -2 log(1 - C) for two degrees of
            % freedom), never the classical Hotelling ones; KernelPLS has no
            % T², so no ellipse.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            robust = fit(patworks.regression.RobustPLS(NumComponents=2), cal, cal.Y(:, 1));
            app = testCase.launch(robust, d);
            app.showComponents([2 1]);
            center = reshape(robust.ScoreCenter([2 1]), 1, 2);
            covariance = robust.ScoreCovariance([2 1], [2 1]);
            first = findall(app.Axes.Map, 'Tag', 'PATworksLimitCurve');
            curve = [first.XData(:), first.YData(:)] - center;
            testCase.verifyEqual(sum((curve / covariance) .* curve, 2), ...
                repmat(-2 * log(1 - 0.95), size(curve, 1), 1), RelTol=1e-8);
            second = findall(app.Axes.Map, 'Tag', 'PATworksSecondCurve');
            testCase.verifyTrue(all(isnan(second.XData)), 'One robust ellipse for every row.');
            limitKey = findall(app.Axes.Map, 'Tag', 'PATworksLimitKey');
            testCase.verifySubstring(string(limitKey.DisplayName), "Robust");
            testCase.verifySubstring(string(app.Views.Map.InfoString), "Hubert & Vanden Branden");
            kernel = fit(patworks.regression.KernelPLS(NumComponents=2, Kernel="rbf"), cal, cal.Y(:, 1));
            other = testCase.launch(kernel, d);
            other.showComponents([1 2]);
            first = findall(other.Axes.Map, 'Tag', 'PATworksLimitCurve');
            testCase.verifyTrue(all(isnan(first.XData)), 'KernelPLS has no T² ellipse.');
            testCase.verifySubstring(string(other.Views.Map.InfoString), "no T² ellipse");
        end

        function lengthScalesHaveReadableTicks(testCase)
            % The log axis of the ARD length scales has at least two
            % labelled ticks; the next plot has MATLAB's again.
            d = patworks.datasets.load("beer");
            columns = 100:200:700;
            d = patworks.SpectralData(d.X(:, columns), Axis=d.Axis(columns), Y=d.Y, Samples=d.Samples);
            cal = d.role("calibration");
            fitted = fit(patworks.regression.GaussianProcess(ARD=true, Optimize=false, ...
                LengthScale=[2 3 4 6]), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d);
            app.showDrill("lengthscales");
            ax = app.Axes.Drill;
            testCase.verifyEqual(string(ax.YScale), "log");
            testCase.verifyEqual(ax.YTick, patworks.app.internal.logTicks(ax.YLim), RelTol=1e-12);
            testCase.verifyGreaterThanOrEqual(numel(ax.YTick), 2);
            ax.YLim = [3 9];
            drawnow;
            testCase.verifyEqual(ax.YTick, [4 6 8], RelTol=1e-12);
            app.showDrill("spectra");
            testCase.verifyEqual(string({ax.YScale, ax.YTickMode, ax.YTickLabelMode}), ["linear" "auto" "auto"]);
        end

        function rotatedModelsHaveNoVariancePerComponent(testCase)
            % Review num-2: a RotatedPredictor's ratios are R²-weighted
            % unrotated ratios, not the share a rotated component removes.
            [d, fitted] = beerPLS();
            rotated = patworks.decomposition.orthomax(fitted);
            app = testCase.launch(rotated, d);
            testCase.verifySubstring(app.Available.variance, "rotated");
            testCase.verifyEmpty(app.Variance);
            app.showComponents([1 2]);
            testCase.verifyEqual(string(app.Axes.Map.XLabel.String), app.ModelLabel + " scores 1");
        end

        function theSampleTableIsInsideTheWindow(testCase)
            % The plot area is as high as the window at the usual sizes:
            % the hidden help overlay sat in a 'fit' row the plots
            % spanned, so its wrapped text made them taller than the
            % window and the sample table fell below its edge. Its own
            % least height (640 px) leaves unscrolled the default window
            % on a 768 px screen (windowPosition: 1280x698, a 1366x768
            % laptop), 1024x768 and 1280x800.
            [d, fitted] = beerPLS();
            T = patworks.app.internal.AppTheme;
            laptop = T.windowPosition(T.WindowSize, Online=false, Screen=[1 1 1366 768]);
            testCase.verifyEqual(laptop(4), 698);
            for windowSize = [laptop(3:4); 1024 768; 1280 800].'
                app = testCase.launch(fitted, d, Position=[40 40 windowSize.']);
                sampleTable = control(app, 'SampleTable');
                box = settledBox(sampleTable);
                height = app.Figure.Position(4);
                label = sprintf('%dx%d (figure height %d): table at %s', windowSize(1), windowSize(2), ...
                    round(height), mat2str(round(box)));
                testCase.verifyGreaterThan(box(4), 100, label);
                testCase.verifyGreaterThanOrEqual(box(2), patworks.app.internal.AppTheme.StatusHeight - 1, label);
                testCase.verifyLessThanOrEqual(box(2) + box(4), height + 1, label);
                % Showing the help changes no row: the table stays put.
                app.showHelp(true);
                testCase.verifyEqual(settledBox(sampleTable), box, label, AbsTol=1);
                closeApp(app);
            end
        end

        function legendsTakeTheirCornerInMatlab(testCase)
            % The lower plot's legend is made once and gets its entries
            % and its corner from MATLAB on every draw (a legend() call
            % each draw rebuilt it with default sizes); no legend of the
            % window is placed by the browser ("best").
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.selectSample(12);
            first = app.Graphics.Legend;
            corners = ["northeast", "northwest", "southeast", "southwest"];
            for kind = ["variance", "coefficients", "qcontrib", "lvpath"]
                app.showDrill(kind);
                legendHandle = app.Axes.Drill.Legend;
                testCase.verifySameHandle(legendHandle, first, kind);
                testCase.verifyEqual(string(legendHandle.Visible), "on", kind);
                testCase.verifyTrue(ismember(string(legendHandle.Location), corners), kind);
                testCase.verifyEqual(string(legendHandle.Location), ...
                    drillCorner(app.Axes.Drill), kind);
            end
            % A zoom (new limits, as scrolling or the toolbar sets them)
            % moves the lower legend to the corner the view leaves clearest.
            drill = app.Axes.Drill;
            limits = drill.XLim;
            drill.XLim = limits(1) + [0.6 1] * diff(limits);
            drawnow;
            testCase.verifyEqual(string(drill.Legend.Location), drillCorner(drill), "zoomed");
            for ax = reshape(findall(app.Figure, 'Type', 'axes'), 1, [])
                if ~isempty(ax.Legend)
                    testCase.verifyNotEqual(string(ax.Legend.Location), "best", ax.Tag);
                end
            end
        end

        function theModelTextWrapsInARowOfFixedHeight(testCase)
            % A wrapping label in a 'fit' row is sized by the browser's
            % measurement, which a hidden window can take before it has
            % its size and keep until a resize (the Windows flake of
            % AppLayoutStabilityTest): the model text gets a pixel height
            % for every line it wraps to.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            label = control(app, 'ModelText');
            testCase.verifyEqual(string(label.WordWrap), "on");
            height = label.Parent.RowHeight{label.Layout.Row};
            testCase.verifyClass(height, 'double', 'A pixel height, not ''fit''.');
            % "PLS · 4 LV" and the parameters: two lines of 12 pt text.
            testCase.verifyGreaterThanOrEqual(height, 2 * 16);
            % A classifier with more parameters wraps to more lines.
            iris = irisWithTest();
            cal = iris.role("calibration");
            simca = fit(patworks.classification.SIMCA(NumComponents=2), cal, string(cal.classLabels()));
            classifier = testCase.launch(simca, iris);
            label = control(classifier, 'ModelText');
            text = string(label.Text);
            testCase.verifySubstring(text, "Confidence");
            testCase.verifyGreaterThan(label.Parent.RowHeight{label.Layout.Row}, height, ...
                "The row grows with the text: " + text);
        end

        function theSidebarShowsTheSettingsOfWhatIsShown(testCase)
            % Progressive disclosure: the settings of a view are in the
            % sidebar only while that view is shown, and the settings of
            % the explanations are built when first shown. A hidden row
            % has height 0 and sits after every shown row.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            shown = @(tag) string(sideRow(control(app, tag)).Visible) == "on";
            testCase.verifyFalse(shown('ScoreX'));
            testCase.verifyFalse(shown('FreeX'));
            testCase.verifyFalse(shown('YScoreMode'));
            testCase.verifyFalse(shown('ResidualAxis'));
            testCase.verifyFalse(app.ExplainSettings);
            testCase.verifyEmpty(findall(app.Figure, 'Tag', 'Settings:explain'), ...
                'The explain settings are not built before they are shown.');
            side = sideRow(control(app, 'MapKind')).Parent;
            hidden = sideRow(control(app, 'ScoreX'));
            testCase.verifyEqual(side.RowHeight{hidden.Layout.Row}, 0);
            testCase.verifyGreaterThan(hidden.Layout.Row, sideRow(control(app, 'FlagList')).Layout.Row);

            showMap(app, "scores");
            testCase.verifyTrue(shown('ScoreX'));
            testCase.verifyFalse(shown('FreeX'));
            showDiagnostic(app, "Leverage", "Q");
            testCase.verifyTrue(shown('FreeX'));
            testCase.verifyFalse(shown('ScoreX'));
            testCase.verifyEqual(string(control(app, 'FreeX').Items{1}), string(app.DiagnosticColumns(1)), ...
                'Free scatter items are the column names, without a prefix.');
            showPredictions(app, "residuals");
            testCase.verifyTrue(shown('ResidualAxis'));
            showDrill(app, "inner");
            testCase.verifyTrue(shown('YScoreMode'));
            testCase.verifyEqual(string(control(app, 'Component').Visible), "on");
            showDrill(app, "qq");
            testCase.verifyEqual(string(control(app, 'Component').Visible), "off");
            testCase.verifyEqual(string(control(app, 'DrillKind').Items{5}), "Residual Q-Q plot");
            testCase.verifySubstring(string(control(app, 'MapKind').Tooltip), "Free diagnostic scatter");

            % A setting changed from code while hidden is shown when revealed.
            setExplain(app, "Repeats", 7);
            testCase.verifyEmpty(findall(app.Figure, 'Tag', 'Settings:explain'));
            showExplainSettings(app);
            testCase.verifyTrue(app.ExplainSettings);
            form = findall(app.Figure, 'Tag', 'Settings:explain');
            testCase.verifyEqual(string(form.Visible), "on");
            testCase.verifyTrue(shown('Settings:explain'));
            repeats = findall(form, 'Type', 'uispinner', 'Value', 7);
            testCase.verifyNumElements(repeats, 1);
            showExplainSettings(app, false);
            testCase.verifyFalse(shown('Settings:explain'));
            testCase.verifyEqual(app.Explain.Repeats, 7);
            % An explanation in the lower plot shows its settings.
            showDrill(app, "importance");
            testCase.verifyTrue(app.ExplainSettings);
            testCase.verifyTrue(shown('Settings:explain'));
        end

        function restoreKeepsTheExplainSettingsAsLeft(testCase)
            % Whether the settings of the explanations are shown is a view
            % setting: Restore reopens them shown or hidden as left, also
            % with an explanation in the lower plot (which shows them by
            % itself only when the plot turns to one).
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            showExplainSettings(app, true);
            again = testCase.launch(fitted, d, Restore=app.result().Restore);
            testCase.verifyTrue(again.ExplainSettings);
            testCase.verifyEqual(string(findall(again.Figure, 'Tag', 'Settings:explain').Visible), "on");
            showDrill(again, "importance");
            showExplainSettings(again, false);
            third = testCase.launch(fitted, d, Restore=again.result().Restore);
            testCase.verifyEqual(third.DrillKind, "importance");
            testCase.verifyFalse(third.ExplainSettings, 'Hidden as left.');
            testCase.verifyEmpty(findall(third.Figure, 'Tag', 'Settings:explain'), ...
                'Hidden settings are still built only when first shown.');
        end

        function anExplanationShowsOnlyTheSettingsItUses(testCase)
            % With an explanation in the lower plot the sidebar shows only
            % its settings, two per row, so it does not scroll at 1024 x 768.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            options = @(form) sort(erase(string(get(findall(form, '-regexp', 'Tag', '^option:'), 'Tag')), ...
                "option:")).';
            showDrill(app, "shapley");
            form = findall(app.Figure, 'Tag', 'Settings:explain-shapley');
            testCase.assertNumElements(form, 1);
            testCase.verifyEqual(options(form), ...
                sort(["GroupBy" "Intervals" "Background" "Permutations" "Seed" "MaxEvaluations"]));
            testCase.verifyNumElements(form.RowHeight, 3, 'Two per row.');
            % Each row sizes its own labels: Seed beside MaxEvaluations.
            maxEvaluations = findall(form, 'Tag', 'option:MaxEvaluations');
            testCase.verifySameHandle(maxEvaluations.Parent, findall(form, 'Tag', 'option:Seed').Parent);
            testCase.verifyEqual(maxEvaluations.Value, app.Explain.MaxEvaluations);
            showDrill(app, "ale");
            setExplain(app, "Bins", 12);
            form = findall(app.Figure, 'Tag', 'Settings:explain-effects');
            testCase.assertNumElements(form, 1);
            testCase.verifyEqual(options(form), ...
                sort(["GroupBy" "Intervals" "Interval" "GridPoints" "Bins" "MaxEvaluations"]));
            testCase.verifyEqual(findall(form, 'Tag', 'option:Bins').Value, 12);
            testCase.verifyEqual(string(findall(app.Figure, 'Tag', 'Settings:explain-shapley').Visible), "off");
        end

        function severalFlagsKeepReasonsAndTypedText(testCase)
            % Review ui-1: flagging several with an empty reason never
            % replaces a reason given before. ui-2: a reason typed before
            % the selection grew is kept and given to every sample.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.flag(3, "bubble in cuvette");
            app.selectSamples([3 5 7]);
            testCase.verifyEqual(string(control(app, 'Reason').Value), "");
            key(app, 'f');
            r = app.result();
            testCase.verifyEqual(r.Flags.Row, [3; 5; 7]);
            testCase.verifyEqual(r.Flags.Reason(1), "bubble in cuvette");
            testCase.verifySubstring(r.Flags.Reason(2), "Q/Qlim");
            % A typed reason survives adding a sample to the selection.
            app.selectSample(10);
            box = control(app, 'Reason');
            box.Value = 'condensation on window';
            app.selectSamples(12, true);
            testCase.verifyEqual(string(control(app, 'Reason').Value), "condensation on window");
            key(app, 'f');
            flags = app.Flags;
            for row = [10 12]
                testCase.verifyTrue(startsWith(flags.Reason(flags.Row == row), "condensation on window"));
            end
            % Another selection (not a growth) fills the box anew.
            app.selectSample(20);
            testCase.verifyNotEqual(string(control(app, 'Reason').Value), "condensation on window");
        end

        function theReasonBoxFollowsTheStatisticsShown(testCase)
            % The box holds the statistics of the table shown, so a flag
            % set with it never quotes the other Cook's distance.
            [d, fitted] = beerPLS();
            fixed = patworks.diagnostics.sampleDiagnostics(fitted, d, NJobs=1);
            refit = patworks.diagnostics.sampleDiagnostics(fitted, d, Method="refit", NJobs=1);
            [~, row] = max(abs(log(fixed.CooksDistance ./ refit.CooksDistance)));   % NaN for the test rows
            fixedText = string(sprintf('Cook''s %.3g (', fixed.CooksDistance(row)));
            refitText = string(sprintf('Cook''s %.3g (', refit.CooksDistance(row)));
            testCase.assertNotEqual(fixedText, refitText);
            app = testCase.launch(fitted, d);
            box = control(app, 'Reason');
            app.selectSample(row);
            testCase.verifySubstring(string(box.Value), fixedText);
            app.setMethod("refit");
            testCase.verifySubstring(string(box.Value), refitText);
            app.setMethod("conditional");
            testCase.verifySubstring(string(box.Value), fixedText);
            app.setMethod("refit");
            button = control(app, 'Flag');
            button.ButtonPushedFcn(button, []);
            testCase.verifyEqual(app.result().Flags.Row, row);
            testCase.verifySubstring(app.result().Flags.Reason, refitText);
            % The reason of a flag is what it was flagged with.
            app.setMethod("conditional");
            testCase.verifySubstring(string(box.Value), refitText);

            % Typed text is kept when only the statistics change.
            calRows = setdiff(find(fixed.Training), row);
            app.selectSample(calRows(1));
            box.Value = 'condensation on window';
            app.setMethod("refit");
            testCase.verifyEqual(string(box.Value), "condensation on window");
            % A flag set or taken back from code shows in the box.
            app.selectSample(calRows(2));
            statistics = string(box.Value);
            testCase.verifySubstring(statistics, "Q/Qlim");
            app.flag(calRows(2), "bubble");
            testCase.verifyEqual(string(box.Value), "bubble");
            app.unflag(calRows(2));
            testCase.verifyEqual(string(box.Value), statistics);
        end

        function shapleyExplainsTheSelectionUpToItsCap(testCase)
            % Review ui-3: S explains every selected sample (current first),
            % at most 32 rows, and says how many were left out.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.setExplain("Intervals", 2);
            app.setExplain("Permutations", 1);
            app.setExplain("Background", 2);
            app.selectSamples([4 9 15]);
            app.computeShapley();
            testCase.verifyEqual(sort(app.result().ShapleyRows), [4; 9; 15]);
            app.selectSamples(1:40);
            app.computeShapley();
            testCase.verifyNumElements(app.result().ShapleyRows, 32);
            testCase.verifySubstring(app.Status, "left out");
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=fitted, data=d));
        end

        function shapleyFollowsASettingAlreadyComputed(testCase)
            % Back to a Background computed before: its Shapley values come
            % back without a run, in the result and in the lower plot.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.setExplain("Intervals", 4);
            app.setExplain("Permutations", 2);
            app.selectSample(5);
            app.setExplain("Background", 8);
            app.computeShapley();
            first = app.result().Shapley{1};
            drawn = drawnLines(app);
            info = app.Graphics.Header.Info;
            app.setExplain("Background", 16);
            testCase.verifySubstring(string(control(app, 'DrillPrompt').String), "Press Shapley");
            app.computeShapley();
            testCase.assertFalse(isequaln(drawnLines(app), drawn), 'Another background gives other values.');
            app.setExplain("Background", 8);
            testCase.verifyTrue(isequaln(app.result().Shapley{1}, first));
            testCase.verifyEqual(drawnLines(app), drawn);
            testCase.verifyEqual(app.Graphics.Header.Info, info);
        end

        function anOldRestoreReopensTheScorePairItShowed(testCase)
            % Review ui-4: a Restore from before the score pair showed
            % Component against the next one (the previous at the last).
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.showMap("scores");
            app.setComponent(3);
            restore = app.result().Restore;
            restore.Fields = rmfield(restore.Fields, 'ScoreComponents');
            again = testCase.launch(fitted, d, Restore=restore);
            testCase.verifyEqual(again.MapKind, "scores");
            testCase.verifyEqual(again.ScoreComponents, [3 4]);
            restore.Fields.Component = 4;
            last = testCase.launch(fitted, d, Restore=restore);
            testCase.verifyEqual(last.ScoreComponents, [4 3]);
        end

        function invalidRequestsHaveIdentifiers(testCase)
            [d, fitted] = beerPLS();
            testCase.verifyError(@() patworks.app.Diagnostics([], d, Visible="off"), 'patworks:app:NoModel');
            unfitted = patworks.regression.PLS(NumComponents=2);
            testCase.verifyError(@() patworks.app.Diagnostics(unfitted, d, Visible="off"), 'patworks:app:NotFitted');
            testCase.verifyError(@() patworks.app.Diagnostics(fitted, d, Estimator="PCR", Visible="off"), ...
                'patworks:app:EstimatorMismatch');
            app = testCase.launch(fitted, d);
            testCase.verifyError(@() app.showMap("nope"), 'patworks:app:UnknownView');
            testCase.verifyError(@() app.selectSample(999), 'patworks:app:SampleIndex');
            testCase.verifyError(@() app.setExplain("Intervals", 99), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setClass("a"), 'patworks:app:NotClassifier');
            % A bare PLS has no preprocessing, so it cross-validates without Recipe=.
            app.runCrossValidation();
            testCase.verifyNotEmpty(app.result().CV);
            % A Pipeline with steps needs its recipe.
            cal = d.role("calibration");
            piped = fit(patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=2)}), ...
                cal, cal.Y(:, 1));
            noRecipe = testCase.launch(piped, d);
            testCase.verifyError(@() noRecipe.runCrossValidation(), 'patworks:app:NoCV');
        end

        function opensDenseDataWithinItsBudget(testCase)
            % 500 x 2000 with a hidden window: the open time of the PLS
            % triage, printed for the CI log (the gallery records the
            % visible one). Nothing is explained on opening.
            d = denseSpectra(500, 2000);
            cal = d.role("calibration");
            fitted = fit(patworks.regression.PLS(NumComponents=6), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d);
            parts = app.OpenSeconds;
            phases = app.Phases;
            opened = phases(phases.Action == "opened", :);
            fprintf(['Diagnostics opened 500 x 2000 (PLS, 6 LV) in %.2f s: inputs %.2f s, table %.2f s, ' ...
                'controls %.2f s, first draw %.2f s (%s)\n'], app.StartupSeconds, parts.Inputs, parts.Table, ...
                parts.Controls, app.Timings.TotalMs(1) / 1000, ...
                strjoin(opened.Phase + " " + round(opened.Ms) + " ms", ", "));
            testCase.log(1, sprintf('Diagnostics 500 x 2000 open: %.2f s', app.StartupSeconds));
            % The budget (GUI_SPEC section 5, 3 s) is set on the owner's
            % MATLAB Online. The hosted Windows runner is about twice as
            % slow as the Ubuntu one for the same window, so there it is
            % held to the worst case (WorstFactor x budget), as the status
            % bar colours it; everywhere else to the budget itself.
            budget = app.OpenBudgetMs / 1000;
            if ispc
                budget = budget * app.WorstFactor;
            end
            testCase.verifyLessThan(app.StartupSeconds, budget, ...
                sprintf('Opened in %.2f s: over %.1f s (GUI_SPEC section 5).', app.StartupSeconds, budget));
            r = app.result();
            testCase.verifyEmpty(r.Importance);
            testCase.verifyEmpty(r.Shapley);
            % Selecting: the first selection computes the contributions of
            % every row once; the next ones only index them.
            for row = [450 12 300]
                app.selectSample(row);
                phases = app.Phases;
                last = phases(phases.Action == app.Timings.Action(end), :);
                fprintf('Diagnostics select row %d (500 x 2000): %.0f ms (%s)\n', row, ...
                    app.Timings.TotalMs(end), strjoin(last.Phase + " " + round(last.Ms) + " ms", ", "));
            end
        end

        function xWeightsAndRotationsOfTheFittedPLS(testCase)
            % PLSInspector's loadings_weights and loadings_rotations: the
            % first X weight of a PLS1 is X0'y/||X0'y|| (any PLS algorithm),
            % and the rotations give the calibration scores, t = X0·r.
            [d, fitted] = beerPLS();
            cal = d.role("calibration");
            X0 = cal.X - mean(cal.X, 1);
            y0 = cal.Y(:, 1) - mean(cal.Y(:, 1));
            app = testCase.launch(fitted, d);
            testCase.verifyEqual(app.Available.xweights, "");
            testCase.verifyEqual(app.Available.rotations, "");
            app.setComponent(1);
            app.showDrill("xweights");
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            w = X0.' * y0;
            shown = main.YData(:);
            testCase.verifyEqual(abs(shown.' * w) / (norm(shown) * norm(w)), 1, AbsTol=1e-10);
            testCase.verifyEqual(main.XData(:), d.Axis(:), AbsTol=1e-12);
            app.showDrill("rotations");
            for a = 1:4
                app.setComponent(a);
                main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
                testCase.verifyEqual(X0 * main.YData(:), fitted.XScores(:, a), RelTol=1e-8, AbsTol=1e-10);
            end
            testCase.verifySubstring(string(app.Graphics.Header.Info), "XRotations");
            testCase.verifySubstring(string(app.Graphics.Header.Info), "centred model input times r");
            % Scale=true: the scores are the centred and scaled input,
            % (x - mean)./std (N-1), times r; the header says so.
            scaled = fit(patworks.regression.PLS(NumComponents=3, Scale=true), cal, cal.Y(:, 1));
            other = testCase.launch(scaled, d);
            other.showDrill("rotations");
            Z = X0 ./ std(cal.X, 0, 1);
            for a = 1:3
                other.setComponent(a);
                main = findall(other.Axes.Drill, 'Tag', 'DrillMain');
                testCase.verifyEqual(Z * main.YData(:), scaled.XScores(:, a), RelTol=1e-8, AbsTol=1e-10);
            end
            testCase.verifySubstring(string(other.Graphics.Header.Info), "scaled");
            % A model without them says why.
            lssvm = fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1));
            none = testCase.launch(lssvm, d);
            testCase.verifySubstring(none.Available.xweights, "no X weights");
            testCase.verifySubstring(none.Available.rotations, "no X rotations");
            % KernelPLS: its rotations are over the kernel rows, refused
            % even with as many calibration rows as variables (40 x 40).
            count = cal.NumSamples;
            square = patworks.SpectralData(d.X(:, 1:count), Axis=d.Axis(1:count), Y=d.Y, Samples=d.Samples);
            squareCal = square.role("calibration");
            kernel = fit(patworks.regression.KernelPLS(NumComponents=2, Kernel="rbf"), squareCal, squareCal.Y(:, 1));
            testCase.verifyEqual(size(kernel.XRotations, 1), square.NumVariables);
            kernelApp = testCase.launch(kernel, square);
            testCase.verifySubstring(kernelApp.Available.rotations, "kernel rows");
            testCase.verifySubstring(kernelApp.Available.xweights, "kernel rows");
            kernelApp.showDrill("rotations");
            testCase.verifySubstring(string(control(kernelApp, 'DrillPrompt').String), "kernel rows");
        end

        function innerRelationOfEveryCohortAndItsYScores(testCase)
            % PLSInspector's createInnerRelationsPlot: the test rows are
            % projected into the fitted model and overlaid; u computed here
            % from the fitted Y loadings with sequential deflation of the
            % scaled responses ("deflated") and from the Y rotations
            % ("projection", getYScores); the line is the least-squares
            % fit of the calibration rows only.
            [d, fitted] = beerPLS();
            cal = d.role("calibration");
            test = d.role("test");
            app = testCase.launch(fitted, d);
            app.showDrill("inner");
            app.setComponent(2);
            testScores = transform(fitted, test.X);
            calScores = fitted.XScores;
            deflated = @(y, scores) innerU(fitted, y, scores, 2);
            points = findall(app.Axes.Drill, 'Tag', 'DrillPoints');
            newPoints = findall(app.Axes.Drill, 'Tag', 'DrillTestPoints');
            testCase.verifyEqual(points.XData(:), calScores(:, 2), RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(points.YData(:), deflated(cal.Y(:, 1), calScores), RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(newPoints.XData(:), testScores(:, 2), RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(newPoints.YData(:), deflated(test.Y(:, 1), testScores), RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(string(newPoints.DisplayName), "Test · " + test.NumSamples);
            % The line: least squares of u on t over the calibration rows.
            fitLine = findall(app.Axes.Drill, 'Tag', 'DrillMean');
            c = polyfit(points.XData(:), points.YData(:), 1);
            testCase.verifyEqual(fitLine.YData(:), polyval(c, fitLine.XData(:)), RelTol=1e-8, AbsTol=1e-10);
            % A test row selected is ringed where it is drawn.
            row = testRow(d, 3);
            app.selectSample(row);
            ring = findall(app.Axes.Drill, 'Tag', 'DrillRing');
            testCase.verifyEqual(ring.XData, testScores(3, 2), RelTol=1e-8);
            % "projection": u = ((y - YMean)./YStd)·YRotations, PLSInspector's getYScores.
            app.setYScoreMode("projection");
            testCase.verifyEqual(app.YScoreMode, "projection");
            newPoints = findall(app.Axes.Drill, 'Tag', 'DrillTestPoints');
            expected = ((test.Y(:, 1) - fitted.YMean) ./ fitted.YStd) * fitted.YRotations(:, 2);
            testCase.verifyEqual(newPoints.YData(:), expected, RelTol=1e-8, AbsTol=1e-10);
            testCase.verifySubstring(string(app.Graphics.Header.Info), "projection");
            testCase.verifyError(@() app.setYScoreMode("nope"), 'patworks:app:UnknownView');
            % A view: the result and its code are unchanged, and a Restore keeps the mode.
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=fitted, data=d));
            again = testCase.launch(fitted, d, Restore=app.result().Restore);
            testCase.verifyEqual(again.YScoreMode, "projection");
        end

        function qAgainstTheYResidualAndItsLimit(testCase)
            % PLSInspector's distances_q_y_residuals: Q = ||x0 - t·P'||²
            % (computed here) against the y residual, with the Q limit.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.showMap("qresidual");
            T = app.Table;
            L = app.Limits;
            X0 = d.X - fitted.XMean;
            scores = transform(fitted, d.X);
            q = sum((X0 - scores * fitted.XLoadings.') .^ 2, 2);
            testCase.verifyEqual(T.Q, q, RelTol=1e-8, AbsTol=1e-12);
            view = app.Views.Map;
            residual = d.Y(:, 1) - predict(fitted, d.X);
            testCase.verifyEqual(view.X(:), residual, RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(view.Y(:), q, RelTol=1e-8, AbsTol=1e-12);
            limit = findall(app.Axes.Map, 'Tag', 'PATworksLimitY');
            testCase.verifyEqual(limit.Value, L.QCritical);
            testCase.verifyEqual(string(limit.Visible), "on");
            testCase.verifyEqual(string(app.Axes.Map.XLabel.String), "y residual (reference − predicted)");
            % Clicking a point selects its row.
            view.simulateGesture("normal", [view.X(7), view.Y(7)]);
            testCase.verifyEqual(app.Selected, 7);
            % A classifier says why not.
            iris = irisWithTest();
            irisCal = iris.role("calibration");
            plsda = fit(patworks.classification.PLSDA(NumComponents=2), irisCal, string(irisCal.classLabels()));
            testCase.verifySubstring(testCase.launch(plsda, iris).Available.qresidual, "classifier");
        end

        function cooksDistanceOfARowForEveryComponentCount(testCase)
            % PLSInspector's Cook's LV slider: Cook's distance of one
            % calibration row with 1 to A components, computed here from the
            % fitted scores (design [1 T(:,1:a)], h its hat values, s² =
            % SSE/(N-a-1), D = e²/((a+1)s²)·h/(1-h)²); with A it is the
            % table's conditional Cook's distance.
            [d, fitted] = beerPLS();
            cal = d.role("calibration");
            app = testCase.launch(fitted, d);
            calRows = find(app.Table.Training);
            row = calRows(6);
            app.selectSample(row);
            app.showDrill("cookspath");
            testCase.verifyEqual(app.Available.cookspath, "");
            n = cal.NumSamples;
            y = cal.Y(:, 1);
            expected = zeros(1, 4);
            for a = 1:4
                design = [ones(n, 1), fitted.XScores(:, 1:a)];
                hat = design / (design.' * design) * design.';
                e = y - hat * y;
                s2 = sum(e .^ 2) / (n - a - 1);
                h = diag(hat);
                cooks = e .^ 2 ./ ((a + 1) * s2) .* h ./ (1 - h) .^ 2;
                expected(a) = cooks(6);
            end
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.XData, 1:4);
            testCase.verifyEqual(main.YData, expected, RelTol=1e-8);
            testCase.verifyEqual(main.YData(end), app.Table.CooksDistance(row), RelTol=1e-8);
            limit = findall(app.Axes.Drill, 'Tag', 'DrillLimit');
            testCase.verifyEqual(limit.YData, [4 4] / n, RelTol=1e-12);
            testCase.verifySubstring(string(app.Graphics.Header.Info), "conditional");
            % A test row has none: the plot says so.
            app.selectSample(testRow(d, 1));
            testCase.verifySubstring(string(control(app, 'DrillPrompt').String), "calibration rows");
            % Models without Cook's distance say why.
            kernel = fit(patworks.regression.KernelPLS(NumComponents=2, Kernel="rbf"), cal, y);
            testCase.verifyNotEqual(testCase.launch(kernel, d).Available.cookspath, "");
        end

        function residualDistributionOfEveryCohort(testCase)
            % PLSInspector's residual distribution: density histograms of
            % the residuals (computed here) on one set of bins that holds
            % every residual, and the normal curve of the calibration
            % mean and SD (N-1).
            [d, fitted] = beerPLS();
            cal = d.role("calibration");
            test = d.role("test");
            app = testCase.launch(fitted, d);
            app.showDrill("residualdist");
            testCase.verifyEqual(app.Available.residualdist, "");
            calResidual = cal.Y(:, 1) - predict(fitted, cal.X);
            testResidual = test.Y(:, 1) - predict(fitted, test.X);
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            second = findall(app.Axes.Drill, 'Tag', 'DrillSecond');
            edges = unique(main.XData);
            testCase.verifyLessThanOrEqual(edges(1), min([calResidual; testResidual]));
            testCase.verifyGreaterThanOrEqual(edges(end), max([calResidual; testResidual]));
            testCase.verifyEqual(diff(edges), repmat(edges(2) - edges(1), 1, numel(edges) - 1), RelTol=1e-9);
            % The outline [0 h1 h1 h2 h2 ... hm hm 0]: every second value is a bar.
            heights = main.YData(2:2:end - 1);
            testCase.verifyEqual(heights, histcounts(calResidual, edges, 'Normalization', 'pdf'), ...
                RelTol=1e-10, AbsTol=1e-12);
            testCase.verifyEqual(sum(heights .* diff(edges)), 1, AbsTol=1e-10);
            heights = second.YData(2:2:end - 1);
            testCase.verifyEqual(heights, histcounts(testResidual, edges, 'Normalization', 'pdf'), ...
                RelTol=1e-10, AbsTol=1e-12);
            curve = findall(app.Axes.Drill, 'Tag', 'DrillMean');
            m = sum(calResidual) / numel(calResidual);
            s = sqrt(sum((calResidual - m) .^ 2) / (numel(calResidual) - 1));
            testCase.verifyEqual(curve.YData, exp(-(curve.XData - m) .^ 2 / (2 * s ^ 2)) / (s * sqrt(2 * pi)), ...
                RelTol=1e-10);
            testCase.verifyEqual(string(app.Graphics.Legend.String), ...
                ["Normal (calibration mean, SD)", "Calibration · " + cal.NumSamples, "Test · " + test.NumSamples]);
            testCase.verifyEqual(max(curve.YData), 1 / (s * sqrt(2 * pi)), RelTol=1e-12);
            % The mean of a least-squares fit is 0, not the 1e-16 of rounding.
            testCase.verifySubstring(string(app.Graphics.Header.Info), "mean 0, SD");
            % One test reference 1000 units off (a wrong unit, a -999
            % sentinel): the bins stay within 3 calibration ranges, the
            % row is counted in the end bin and named, and the curve still
            % peaks at 1/(s·sqrt(2π)).
            Y = d.Y;
            row = testRow(d, 1);
            Y(row, 1) = Y(row, 1) - 1000;
            outlier = patworks.SpectralData(d.X, Axis=d.Axis, Y=Y, Samples=d.Samples);
            bad = testCase.launch(fitted, outlier);
            bad.showDrill("residualdist");
            main = findall(bad.Axes.Drill, 'Tag', 'DrillMain');
            second = findall(bad.Axes.Drill, 'Tag', 'DrillSecond');
            edges = unique(main.XData);
            span = max(calResidual) - min(calResidual);
            testCase.verifyGreaterThanOrEqual(edges(1), min(calResidual) - 3 * span - (edges(2) - edges(1)));
            testCase.verifyLessThanOrEqual(edges(end), max(calResidual) + 3 * span + (edges(2) - edges(1)));
            testCase.verifyLessThan(numel(edges) - 1, 200);
            heights = main.YData(2:2:end - 1);
            testCase.verifyEqual(heights, histcounts(calResidual, edges, 'Normalization', 'pdf'), ...
                RelTol=1e-10, AbsTol=1e-12);
            heights = second.YData(2:2:end - 1);
            testCase.verifyEqual(sum(heights .* diff(edges)), 1, AbsTol=1e-10);
            testCase.verifyGreaterThan(heights(1), 0, 'The far row is counted in the first bin.');
            curve = findall(bad.Axes.Drill, 'Tag', 'DrillMean');
            testCase.verifyEqual(max(curve.YData), 1 / (s * sqrt(2 * pi)), RelTol=0.01);
            testCase.verifySubstring(string(bad.Graphics.Header.Info), "1 other row(s) beyond 3 calibration ranges");
            testCase.verifySubstring(string(second.DisplayName), "1 in the end bins");
            % A classifier has no residuals.
            iris = irisWithTest();
            irisCal = iris.role("calibration");
            plsda = fit(patworks.classification.PLSDA(NumComponents=2), irisCal, string(irisCal.classLabels()));
            testCase.verifySubstring(testCase.launch(plsda, iris).Available.residualdist, "classifier");
        end

        function everyModelInputSpectrumByCohort(testCase)
            % PLSInspector's inspectSpectra beside the diagnostics: one
            % stack per cohort, every row in it, the selection highlighted.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            calRows = find(app.Table.Training);
            testRows = find(~app.Table.Training);
            app.selectSamples([calRows(2); testRows(1)]);
            app.showDrill("spectra");
            p = d.NumVariables;
            unstack = @(h) reshape(h.YData, p + 1, []).';
            calBand = unstack(findall(app.Axes.Drill, 'Tag', 'DrillCalBand'));
            testBand = unstack(findall(app.Axes.Drill, 'Tag', 'DrillTestBand'));
            highlight = unstack(findall(app.Axes.Drill, 'Tag', 'DrillHighlight'));
            testCase.verifyEqual(calBand(:, 1:p), d.X(calRows, :));
            testCase.verifyEqual(testBand(:, 1:p), d.X(testRows, :));
            testCase.verifyEqual(highlight(:, 1:p), d.X(sort([calRows(2); testRows(1)]), :));
            testCase.verifyEqual(string(app.Graphics.Legend.String), ...
                ["Calibration · " + numel(calRows), "Test · " + numel(testRows), "Selected · 2"]);
            testCase.verifyNotEqual(string(app.Graphics.Legend.Location), "best");
        end

        function modelInputViewsRedrawTheSelectionOnly(testCase)
            % The model-input views draw every spectrum once; selecting then
            % changes the selected spectra only (BandDraws), and the picture
            % is the one a window draws anew in the same state.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            fitted = fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d);
            other = testCase.launch(fitted, d);
            app.showDrill("spectrum");
            app.selectSample(5);
            count = app.BandDraws;
            testCase.assertGreaterThan(count, 0);
            app.selectSample(6);
            app.selectSample(7);
            testCase.verifyEqual(app.BandDraws, count);
            main = control(app, 'DrillMain');
            testCase.verifyEqual(main.YData, d.X(7, :));
            testCase.verifySameAsDrawnAnew(app, other, "spectrum", 7);
            app.selectSample(0);
            testCase.verifyEqual(app.BandDraws, count);
            testCase.verifyTrue(all(isnan(main.YData)));
            testCase.verifySameAsDrawnAnew(app, other, "spectrum", zeros(0, 1));

            app.showDrill("spectra");
            testCase.verifyEqual(app.BandDraws, count + 1);
            app.selectSamples([3 9]);
            testCase.verifyEqual(app.BandDraws, count + 1);
            highlight = control(app, 'DrillHighlight');
            spectra = reshape(highlight.YData, d.NumVariables + 1, []).';
            testCase.verifyEqual(spectra(:, 1:end - 1), d.X([3 9], :));
            testCase.verifySameAsDrawnAnew(app, other, "spectra", [3; 9]);
            app.selectSample(0);
            testCase.verifyEqual(app.BandDraws, count + 1);
            testCase.verifyTrue(all(isnan(highlight.YData)));
            testCase.verifySameAsDrawnAnew(app, other, "spectra", zeros(0, 1));
            % Another view and back is a full draw.
            app.showDrill("spectrum");
            testCase.verifyEqual(app.BandDraws, count + 2);
        end

        function freeDiagnosticScatterOfAnyColumns(testCase)
            % PLSInspector's showDiagnostic: any two numeric columns of the
            % table (or of the samples), coloured by a third (viridis, low
            % to high); rows without a value are left out.
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            columns = app.DiagnosticColumns;
            testCase.verifyTrue(all(ismember(["Leverage", "Q", "T2", "Residual", "CooksDistance"], columns)));
            app.showDiagnostic("Leverage", "Q", "Residual");
            testCase.verifyEqual(app.MapKind, "free");
            testCase.verifyEqual(app.DiagnosticAxes, ["Leverage", "Q", "Residual"]);
            T = app.Table;
            view = app.Views.Map;
            testCase.verifyEqual(view.X(:), T.Leverage);
            testCase.verifyEqual(view.Y(:), T.Q);
            map = patworks.plotting.internal.colorMap("viridis");
            r = T.Residual;
            testCase.verifyEqual(view.Colors(r == min(r), :), map(1, :));
            testCase.verifyEqual(view.Colors(r == max(r), :), map(end, :));
            % Cook's distance is NaN for test rows: they are left out.
            app.showDiagnostic("Row", "CooksDistance");
            testCase.verifyEqual(view.X(:), find(T.Training));
            testCase.verifyEqual(view.Y(:), T.CooksDistance(T.Training));
            testCase.verifySubstring(string(view.InfoString), "left out");
            % The point clicked selects its row of the data.
            rows = find(T.Training);
            view.simulateGesture("normal", [view.X(4), view.Y(4)]);
            testCase.verifyEqual(app.Selected, rows(4));
            testCase.verifyError(@() app.showDiagnostic("Nope", "Q"), 'patworks:app:UnknownView');
            % A view: a Restore reopens it.
            again = testCase.launch(fitted, d, Restore=app.result().Restore);
            testCase.verifyEqual(again.DiagnosticAxes, ["Row", "CooksDistance", "cohort"]);
            testCase.verifyEqual(again.MapKind, "free");
        end

        function summaryNamesTheStepsAndHoldsTheVariance(testCase)
            % PLSInspector's summary: the variance per LV and its totals,
            % the steps (StepNames=), and summarizeWorkflow called here
            % with the calibration rows and the test rows.
            [d, fitted] = beerPLS();
            cal = d.role("calibration");
            test = d.role("test");
            app = testCase.launch(fitted, d, StepNames="Beer PLS");
            S = app.summary();
            testCase.verifyEqual(S.Model, app.ModelLabel);
            testCase.verifyEqual(S.Steps.Name, "Beer PLS");
            testCase.verifyEqual(S.Steps.Class, "patworks.regression.PLS");
            testCase.verifyEqual(S.Variance, app.Variance);
            testCase.verifyEqual(S.TotalXVariance, 100 * sum(fitted.ExplainedXVarianceRatio), RelTol=1e-10);
            testCase.verifyEqual(S.TotalYVariance, 100 * sum(fitted.ExplainedYVarianceRatio), RelTol=1e-10);
            expected = patworks.diagnostics.summarizeWorkflow(fitted, cal.X, cal.Y(:, 1), ...
                SampleIDs=string(cal.SampleID), Axis=d.Axis, AxisUnits=string(d.AxisUnits), Confidence=0.95, ...
                XTest=test.X, YTest=test.Y(:, 1), TestSampleIDs=string(test.SampleID));
            testCase.verifyTrue(isequaln(S.Workflow, expected));
            testCase.verifyError(@() patworks.app.Diagnostics(fitted, d, StepNames=["a" "b"], Visible="off"), ...
                'patworks:app:StepNames');
        end
    end

    methods (Test)
        function simcaClassContributionsAreThoseOfItsPCA(testCase)
            % modelContributions(SIMCA, X, Class=c) against a direct PCA of
            % the class's calibration rows (centred, autoscaled when Scale).
            d = patworks.datasets.load("iris");
            y = string(d.classLabels());
            for scale = [false true]
                simca = fit(patworks.classification.SIMCA(NumComponents=2, Scale=scale), d.X, y);
                info = simca.diagnostics(d.X);
                for c = 1:numel(simca.Classes)
                    label = string(simca.Classes(c));
                    members = d.X(y == label, :);
                    centre = mean(members, 1);
                    spread = ones(1, size(members, 2));
                    if scale
                        spread = std(members, 0, 1);
                    end
                    Z = (members - centre) ./ spread;
                    [~, S, V] = svd(Z, 'econ');
                    P = V(:, 1:2);
                    variances = diag(S(1:2, 1:2)).'.^2 / (size(Z, 1) - 1);
                    Znew = (d.X - centre) ./ spread;
                    scores = Znew * P;
                    C = patworks.diagnostics.modelContributions(simca, d.X, Class=label);
                    testCase.verifyEqual(C.QAmplitude, Znew - scores * P.', AbsTol=1e-10);
                    testCase.verifyEqual(C.T2Amplitude, (scores ./ sqrt(variances)) * P.', AbsTol=1e-10);
                    testCase.verifyEqual(C.QResiduals, info.QResiduals(:, c), RelTol=1e-10, AbsTol=1e-12);
                    testCase.verifyEqual(C.HotellingT2, info.HotellingT2(:, c), RelTol=1e-10, AbsTol=1e-12);
                    testCase.verifyEqual(C.Class, simca.Classes(c));
                end
            end
            % In a Pipeline, the prefix is applied first.
            piped = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.classification.SIMCA(NumComponents=2)}), d.X, y);
            C = patworks.diagnostics.modelContributions(piped, d.X, Class="setosa");
            direct = patworks.diagnostics.modelContributions(piped.Steps{2}, ...
                transform(piped.Steps{1}, d.X), Class="setosa");
            testCase.verifyEqual(C.QAmplitude, direct.QAmplitude, AbsTol=1e-12);
            simca = fit(patworks.classification.SIMCA(NumComponents=2), d.X, y);
            testCase.verifyError(@() patworks.diagnostics.modelContributions(simca, d.X), ...
                'patworks:diagnostics:ClassRequired');
            testCase.verifyError(@() patworks.diagnostics.modelContributions(simca, d.X, Class="rose"), ...
                'patworks:diagnostics:UnknownClass');
            pls = fit(patworks.regression.PLS(NumComponents=2), d.X, double(y == "setosa"));
            testCase.verifyError(@() patworks.diagnostics.modelContributions(pls, d.X, Class="setosa"), ...
                'patworks:diagnostics:ClassOption');
        end

        function gatewayScoresSimcaAndKnnClasses(testCase)
            % SIMCA: the negative reduced distance; k-NN: the vote share.
            % Other classifiers are as before.
            d = patworks.datasets.load("iris");
            y = string(d.classLabels());
            simca = fit(patworks.classification.SIMCA(NumComponents=2), d.X, y);
            gateway = patworks.explain.PredictionGateway(simca, ClassLabel="versicolor");
            info = simca.diagnostics(d.X);
            testCase.verifyEqual(gateway.predict(d.X), -hypot(info.ReducedQ(:, 2), info.ReducedT2(:, 2)), ...
                AbsTol=1e-12);
            testCase.verifySubstring(gateway.ScoreDefinition, "negative reduced distance");
            testCase.verifyEqual(gateway.Provenance.OutputKind, "class-score");
            knn = fit(patworks.classification.KNN(NumNeighbors=7, DistanceWeight="inverse"), d.X, y);
            gateway = patworks.explain.PredictionGateway(knn, ClassLabel="virginica");
            shares = predictProba(knn, d.X);
            testCase.verifyEqual(gateway.predict(d.X), shares(:, 3), AbsTol=1e-12);
            testCase.verifySubstring(gateway.ScoreDefinition, "vote share");
            % A Pipeline prefix is applied, and Shapley values add up to the score.
            piped = fit(patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.classification.KNN(NumNeighbors=5)}), d.X, y);
            values = patworks.explain.permutationShapley(piped, d.X(60, :), d.X(1:10:end, :), ...
                ClassLabel="versicolor", NumPermutations=4);
            shares = predictProba(piped.Steps{2}, transform(piped.Steps{1}, d.X(60, :)));
            testCase.verifyEqual(values.BaseValue + sum(values.Values), shares(2), AbsTol=1e-10);
            % Label mode and the class-required rule are unchanged.
            testCase.verifyError(@() patworks.explain.PredictionGateway(knn), 'patworks:explain:ClassRequired');
            labels = patworks.explain.PredictionGateway(simca, PredictionType="labels");
            testCase.verifyEqual(labels.predict(d.X), predict(simca, d.X));
        end

        function refitRowsEqualTheRefitOfEveryRow(testCase)
            % regressionInfluence(RefitRows=): each row's deleted refit is the
            % one of the full run; the others are NaN and "not-requested".
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            for model = {fit(patworks.regression.PLS(NumComponents=3), cal, cal.Y(:, 1)), ...
                    fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                    patworks.regression.PCR(NumComponents=3)}), cal, cal.Y(:, 1))}
                full = patworks.diagnostics.regressionInfluence(model{1}, cal.X, cal.Y(:, 1), ...
                    Method="refit", NJobs=1);
                some = patworks.diagnostics.regressionInfluence(model{1}, cal.X, cal.Y(:, 1), ...
                    Method="refit", NJobs=1, RefitRows=[7 2]);
                testCase.verifyEqual(some.CooksDistance([2 7], :, :), full.CooksDistance([2 7], :, :));
                others = setdiff(1:cal.NumSamples, [2 7]);
                testCase.verifyTrue(all(isnan(some.CooksDistance(others, :, :)), 'all'));
                testCase.verifyTrue(all(some.RefitStatus(others, :) == "not-requested", 'all'));
                testCase.verifyEqual(some.PlannedDeletedFits, 2);
            end
            testCase.verifyError(@() patworks.diagnostics.regressionInfluence(model{1}, cal.X, ...
                cal.Y(:, 1), RefitRows=2), 'patworks:diagnostics:InfluenceRows');
            testCase.verifyError(@() patworks.diagnostics.regressionInfluence(model{1}, cal.X, ...
                cal.Y(:, 1), Method="refit", RefitRows=999), 'patworks:diagnostics:InfluenceRows');
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Diagnostics(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end

        function cv = verifyDefaultCV(testCase, given, cal, y, data, splits, settings)
            % The window opened on the fitted GIVEN, without Model=, cross-
            % validates GIVEN itself, and its code writes SETTINGS.
            scoring = "rmse";
            if isstring(y)
                scoring = "accuracy";
            end
            cv = patworks.modelSelection.crossValidate(given, cal, y, Splits=splits, Scoring=scoring, NJobs=1);
            fitted = fit(given, cal, y);
            app = testCase.launch(fitted, data, Splits=splits);
            app.runCrossValidation();
            r = app.result();
            testCase.verifyTrue(isequaln(r.CV, cv), class(given));
            code = string(app.generateCode());
            for k = 1:numel(settings)
                testCase.verifySubstring(code, settings(k));
            end
            testCase.verifyTrue(isequaln(decisions(r), runScript(code, fitted=fitted, data=data, splits=splits)), ...
                class(given));
            again = testCase.launch(fitted, data, Splits=splits, Restore=r.Restore);
            testCase.verifyTrue(isequaln(again.result().CV, cv), class(given));
        end

        function verifySameAsDrawnAnew(testCase, app, other, kind, rows)
            % OTHER selects ROWS with another lower plot shown, then draws
            % KIND in full: the same lines, legend and limits as in APP.
            other.showDrill("residualdist");
            if isempty(rows)
                other.selectSample(0);
            else
                other.selectSamples(rows);
            end
            before = other.BandDraws;
            other.showDrill(kind);
            testCase.assertEqual(other.BandDraws, before + 1);
            testCase.verifyEqual(drawnLines(app), drawnLines(other), kind);
            testCase.verifyEqual(string(app.Graphics.Legend.String), string(other.Graphics.Legend.String), kind);
            testCase.verifyEqual(app.Axes.Drill.XLim, other.Axes.Drill.XLim, kind);
            testCase.verifyEqual(app.Axes.Drill.YLim, other.Axes.Drill.YLim, kind);
            testCase.verifyEqual(app.Graphics.Header.Info, other.Graphics.Header.Info, kind);
        end
    end
end

function verifyLegendIsClear(testCase, view, note)
    % No sample inside the box of the legend of a ScatterView with linear axes.
    ax = view.Axes;
    box = view.LegendBox;
    where = string(ax.Legend.Location);
    u = (view.X - ax.XLim(1)) / diff(ax.XLim);
    v = (view.Y - ax.YLim(1)) / diff(ax.YLim);
    beside = u <= 0.02 + box(1);
    if endsWith(where, "east")
        beside = u >= 0.98 - box(1);
    end
    level = v <= 0.02 + box(2);
    if startsWith(where, "north")
        level = v >= 0.98 - box(2);
    end
    inView = u >= 0 & u <= 1 & v >= 0 & v <= 1;
    testCase.verifyFalse(any(beside & level & inView), note + ": " + where);
end

function corner = drillCorner(ax)
    % The corner the lower plot's legend takes: a box of a row per entry.
    height = min(0.45, 0.07 + 0.06 * numel(ax.Legend.PlotChildren));
    corner = patworks.plotting.internal.chooseCorner(ax, BoxSize=[0.32 height], PointCost=0.25);
end

function meta = axisOf(d)
    % The metadata the window passes with the raw spectra: the axis and its units.
    meta = rmfield(d.metadata(), 'SampleIDs');
end

function tf = infoFits(view)
    % The whole info line is drawn, in lines that end inside half a window.
    info = findall(view.Axes, 'Tag', view.Axes.Tag + "Info");
    tf = isscalar(info) && ~view.Header.Shortened && ...
        max(strlength(string(info.String))) <= patworks.app.internal.TileHeader.HalfWidth;
end

function [d, fitted] = beerPLS()
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=4), cal, cal.Y(:, 1));
end

function names = constructorOptions(className)
    % The name-value options of the constructor of CLASSNAME, from the
    % arguments block in its source.
    source = fileread(which(char(className)));
    parts = split(className, ".");
    pattern = char("function obj = " + parts(end) + "\(options\)\s+arguments(.*?)\n\s+end");
    block = regexp(source, pattern, 'tokens', 'once');
    tokens = regexp(block{1}, '(?m)^\s*options\.(\w+)', 'tokens');
    names = string(cellfun(@(t) t{1}, tokens, 'UniformOutput', false));
end

function fitted = plsOn(d, curation)
    % PLS with 4 LV on the calibration rows the curation keeps.
    cal = apply(curation, d).role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=4), cal, cal.Y(:, 1));
end

function d = twoScansEach(d)
    % The same spectra named S1, S1, S2, S2, ...: two scans per SampleID.
    samples = d.Samples;
    samples.SampleID = "S" + ceil((1:d.NumSamples).' / 2);
    d = patworks.SpectralData(d.X, Axis=d.Axis, AxisUnits=d.AxisUnits, Y=d.Y, Samples=samples);
end

function restore = withoutFlagKeys(restore)
    % The Restore as 1.2.0 wrote it: flags by row number only.
    restore.Fields = rmfield(restore.Fields, {'FlagIDs', 'FlagScans', 'OriginalRows'});
end

function row = sideRow(component)
    % The row of the sidebar that holds COMPONENT (the sidebar holds the
    % data summary).
    row = component;
    while ~isempty(row.Parent) && isempty(findall(row.Parent, '-depth', 1, 'Tag', 'Summary'))
        row = row.Parent;
    end
end

function [xShare, yShare] = nipalsShares(X, y, count)
    % Shares of the sums of squares of centred X and y removed by each
    % component of a NIPALS PLS1 with deflation (an independent fit).
    xTotal = sum(X .^ 2, 'all');
    yTotal = sum(y .^ 2);
    xShare = zeros(count, 1);
    yShare = zeros(count, 1);
    for a = 1:count
        w = X.' * y;
        w = w / norm(w);
        t = X * w;
        tt = t.' * t;
        p = X.' * t / tt;
        q = y.' * t / tt;
        xShare(a) = tt * (p.' * p) / xTotal;
        yShare(a) = tt * q ^ 2 / yTotal;
        X = X - t * p.';
        y = y - t * q;
    end
end

function u = innerU(fitted, y, scores, component)
    % Deflated y scores of one component (PLS1): the scaled responses,
    % deflated by every earlier component, over the Y loading.
    residual = (y - fitted.YMean) ./ fitted.YStd;
    q = fitted.YLoadings;
    for a = 1:component - 1
        residual = residual - scores(:, a) * q(:, a).';
    end
    u = residual * q(:, component) / (q(:, component).' * q(:, component));
end

function row = testRow(d, k)
    % Row of the data of the K-th test row.
    rows = find(lower(string(d.Samples.Role)) == "test");
    row = rows(k);
end

function d = irisWithTest()
    % All of iris, every fifth row a test row.
    d = patworks.datasets.load("iris");
    samples = d.Samples;
    samples.Role = repmat("calibration", d.NumSamples, 1);
    samples.Role(5:5:end) = "test";
    d = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples, Name="iris");
end

function [groups, names] = intervals(d, count)
    edges = round(linspace(1, d.NumVariables + 1, count + 1));
    groups = arrayfun(@(k) edges(k):edges(k + 1) - 1, 1:count, UniformOutput=false);
    names = strings(1, count);
    for k = 1:count
        names(k) = string(sprintf('%.5g–%.5g', d.Axis(edges(k)), d.Axis(edges(k + 1) - 1)));
        if strlength(d.AxisUnits) > 0
            names(k) = names(k) + " " + d.AxisUnits;
        end
    end
end

function d = denseSpectra(count, width)
    % Overlapping bands with scatter, offset, slope and noise (seeded); 80 % calibration.
    stream = RandStream('mt19937ar', 'Seed', 2718);
    axisValues = linspace(1000, 2500, width);
    centres = [1150; 1210; 1450; 1690; 1730; 1940; 2100; 2310];
    widths = [30; 45; 60; 25; 35; 50; 70; 40];
    pure = exp(-((axisValues - centres) ./ widths) .^ 2);
    amounts = 0.2 + rand(stream, count, numel(centres));
    scatter = 1 + 0.15 * randn(stream, count, 1);
    X = scatter .* (amounts * pure) + 0.1 * randn(stream, count, 1) + 0.002 * randn(stream, count, width);
    roles = repmat("calibration", count, 1);
    roles(5:5:end) = "test";
    d = patworks.SpectralData(X, Axis=axisValues, AxisUnits="nm", Y=amounts(:, 3), ...
        Samples=table(roles, 'VariableNames', {'Role'}));
end

function out = runScript(code, inputs)
    % Run generated code on the named inputs; return what it makes in the shape of result().
    %   The window was opened through launch (varargin), so the code names
    %   the model fitted and the data data.
    arguments
        code
        inputs.fitted = []
        inputs.data = []
        inputs.curation = []
        inputs.recipe = []
        inputs.splits = []
        inputs.X = []
        inputs.y = []
    end
    X = inputs.X; %#ok<NASGU>
    y = inputs.y; %#ok<NASGU>
    fitted = inputs.fitted; %#ok<NASGU>
    data = inputs.data; %#ok<NASGU>
    curation = inputs.curation; %#ok<NASGU>
    recipe = inputs.recipe; %#ok<NASGU>
    splits = inputs.splits; %#ok<NASGU>
    diagnostics = [];
    limits = [];
    cv = [];
    importance = [];
    importanceOn = [];
    shapley = [];
    shapleyRows = [];
    pdp = [];
    ale = [];
    flags = [];
    proposal = [];
    eval(code);
    out = struct('Table', diagnostics, 'Limits', limits, 'CV', cv, 'Importance', importance, ...
        'ImportanceOn', importanceOn, ...
        'Shapley', {shapley}, 'ShapleyRows', shapleyRows, 'PartialDependence', pdp, 'ALE', ale, ...
        'Flags', flags, 'Curation', proposal);
end

function value = decisions(r)
    value = rmfield(r, 'Restore');
end

function escapeAt(app, k, at)
    % Press Esc during a run, after step AT.
    if k == at
        key(app, 'escape');
    end
end

function stopAt(app, k, at, states)
    % Press the Stop button during a run, after step AT; note its Enable.
    if k == at
        stop = findall(app.Figure, 'Tag', 'StopRun');
        states(k) = string(stop.Enable);
        stop.ButtonPushedFcn(stop, []);
    end
end

function commandPeriodAt(app, k, at)
    % Ctrl+. (Esc on a keyboard without one; not Cmd+., which closes the
    % figure in MATLAB Online).
    if k == at
        key(app, 'period', {'control'});
    end
end

function pressAt(app, k, at, name)
    % Press a key during a run, after step AT.
    if k == at
        key(app, name);
    end
end

function remember(map, k)
    map(k) = true;
end

function box = settledBox(component)
    % Pixel position of COMPONENT in its figure once the layout has stopped
    % changing: a hidden window lays out after an exportapp capture, and
    % asynchronously after drawnow returns (as AppPreprocessingTest).
    fig = ancestor(component, 'figure');
    file = [tempname '.png'];
    exportapp(fig, file);
    delete(file);
    previous = NaN(1, 4);
    started = tic;
    while true
        drawnow;
        pause(0.1);
        box = getpixelposition(component, true);
        if all(abs(box - previous) < 0.5) || toc(started) > 3
            return
        end
        previous = box;
    end
end

function lines = drawnLines(app)
    % Every data line of the lower plot with something in it: tag, data and name.
    tags = "Drill" + ["Band" "CalBand" "TestBand" "ValBand" "Mean" "Main" "Second" "CumX" "CumY" ...
        "Points" "TestPoints" "ValPoints" "Highlight" "Ring" "Limit"];
    lines = cell(0, 4);
    for tag = tags
        h = findall(app.Axes.Drill, 'Tag', tag);
        if ~all(isnan(h.YData))
            lines(end+1, :) = {tag, h.XData, h.YData, string(h.DisplayName)}; %#ok<AGROW>
        end
    end
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end

function target = control(app, tag)
    target = findall(app.Figure, 'Tag', tag);
end

function key(app, name, modifiers)
    if nargin < 3
        modifiers = {};
    end
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end
