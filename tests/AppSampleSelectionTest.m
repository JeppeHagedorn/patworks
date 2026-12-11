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
