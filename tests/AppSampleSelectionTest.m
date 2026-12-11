classdef AppSampleSelectionTest < matlab.unittest.TestCase
    %AppSampleSelectionTest - Selected rows keyed by Row, SampleID and Occurrence, one sample text

    methods (Test)
        function replicateScansAreNamedByTheirOccurrence(testCase)
            S = patworks.app.internal.SampleSelection(["A"; "B"; "C"; "B"; "B"]);
            testCase.verifyEqual(S.NumRows, 5);
            testCase.verifyEqual(S.Occurrence, [1; 1; 1; 2; 3]);
            testCase.verifyEqual(S.label([1 4]), ["A · row 1"; "B · row 4 · scan 2"]);
            testCase.verifyEqual(S.label(2), "B · row 2 · scan 1");
            % The Occurrence is the one patworks.Curation uses for a scan.
            d = patworks.SpectralData(rand(5, 3), SampleIDs=["A"; "B"; "C"; "B"; "B"]);
            curated = patworks.Curation().excludeSamples("B", Occurrence=2).apply(d);
            testCase.verifyEqual(string(curated.SampleID), ["A"; "B"; "C"; "B"]);
            testCase.verifyEqual(S.rowsOf("B", 2), 4);
            testCase.verifyEqual(S.rowsOf("B", NaN), [2; 4; 5]);
            testCase.verifyEqual(S.rowsOf(["A" "B"], [1 3]), [1; 5]);
        end

        function keptRowsCountScansOverTheOriginalData(testCase)
            % A window on curated rows (Kept) names each scan as the
            % original data and patworks.Curation do.
            ids = ["A"; "B"; "C"; "B"; "B"];
            d = patworks.SpectralData(rand(5, 3), SampleIDs=ids);
            c = patworks.Curation().excludeSamples("B", Occurrence=1);
            kept = find(c.keepRows(d));   % [1 3 4 5]
            S = patworks.app.internal.SampleSelection(ids, Kept=kept);
            testCase.verifyEqual(S.NumRows, 4);
            testCase.verifyEqual(S.OriginalRows, [1; 3; 4; 5]);
            testCase.verifyEqual(S.SampleIDs, ["A"; "C"; "B"; "B"]);
            testCase.verifyEqual(S.Occurrence, [1; 1; 2; 3]);
            testCase.verifyEqual(S.label(3), "B · row 3 · scan 2");
            testCase.verifyEqual(S.rowsOf("B", 2), 3);
            testCase.verifyEmpty(S.rowsOf("B", 1));   % excluded: not a row of the window
            key = S.keys(3);
            again = c.excludeSamples(key.SampleID, Occurrence=key.Occurrence);
            testCase.verifyEqual(find(~again.keepRows(d)), [2; 4]);
            testCase.verifyError(@() patworks.app.internal.SampleSelection(ids, Kept=6), ...
                'patworks:app:SampleIndex');
        end

        function selectAddToggleAndClear(testCase)
            S = patworks.app.internal.SampleSelection("S" + (1:8).', [3 1 3]);
            testCase.verifyEqual(S.Rows, [1; 3]);
            S = S.select(5, true);
            testCase.verifyEqual(S.Rows, [1; 3; 5]);
            S = S.toggle(3);
            testCase.verifyEqual(S.Rows, [1; 5]);
            S = S.toggle(2);
            testCase.verifyEqual(S.Rows, [1; 2; 5]);
            keys = S.keys();
            testCase.verifyEqual(keys.Properties.VariableNames, {'Row', 'SampleID', 'Occurrence'});
            testCase.verifyEqual(keys.SampleID, ["S1"; "S2"; "S5"]);
            testCase.verifyEqual(S.describe(), "3 selected: S1, S2, S5");
            S = S.select(1:7);
            testCase.verifyEqual(S.describe(), "7 selected: S1, S2, S3, S4, S5, …");
            testCase.verifyEqual(S.describe(4), "S4 · row 4");
            S = S.clear();
            testCase.verifyEmpty(S.Rows);
            testCase.verifyEqual(S.describe(Noun="spectrum"), "No spectrum selected");
            testCase.verifyError(@() S.select(9), 'patworks:app:SampleIndex');
            testCase.verifyError(@() S.label(0), 'patworks:app:SampleIndex');
            testCase.verifyError(@() S.toggle(1.5), 'patworks:app:SampleIndex');
            empty = patworks.app.internal.SampleSelection();
            testCase.verifyEqual(empty.NumRows, 0);
            testCase.verifyEqual(height(empty.keys()), 0);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function windowsNameAReplicateScanTheSameWay(testCase)
            % Model names a clicked sample with the shared text, the scan
            % number included when its SampleID repeats.
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            ids = string(cal.SampleID);
            ids(2) = ids(1);
            cal = patworks.SpectralData(cal.X, Axis=cal.Axis, Y=cal.Y, SampleIDs=ids);
            app = patworks.app.Model(cal, Visible="off");
            testCase.addTeardown(@() delete(app));
            app.highlightSample(2);
            testCase.verifyTrue(startsWith(app.Status, ids(1) + " · row 2 · scan 2 · reference"), app.Status);
        end
    end
end
