classdef AppDefaultSplitsTest < matlab.unittest.TestCase
    %AppDefaultSplitsTest - The default CV design shared by the app windows
    %   patworks.app.internal.defaultSplits must be makeSplits with public
    %   options only: venetian blinds, 5 splits; Groups=SampleIDs when IDs
    %   repeat; Labels=classes for classification; its Call is that call.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function plainRowsAreVenetianBlinds(testCase)
            design = patworks.app.internal.defaultSplits(23);
            testCase.verifyEqual(design.Splits, ...
                patworks.modelSelection.makeSplits(23, Method="venetian", NumFolds=5));
            testCase.verifyEqual(design.NumFolds, 5);
            testCase.verifyFalse(design.Grouped);
            testCase.verifyFalse(design.Stratified);
            testCase.verifyEqual(design.Call("n", "ids", "y"), ...
                "patworks.modelSelection.makeSplits(n, Method=""venetian"", NumFolds=5)");
            testCase.verifyEqual(design.Label, "venetian blinds, 5 splits");
            % Unique SampleIDs change nothing; fewer rows than 5 fewer splits.
            unique_ = patworks.app.internal.defaultSplits(23, SampleIDs="S" + (1:23));
            testCase.verifyEqual(unique_.Splits, design.Splits);
            testCase.verifyFalse(unique_.Grouped);
            small = patworks.app.internal.defaultSplits(3);
            testCase.verifyEqual(small.NumFolds, 3);
        end

        function replicateScansStayInOneSplit(testCase)
            ids = repelem("S" + (1:12).', 3);   % three scans per specimen
            design = patworks.app.internal.defaultSplits(36, SampleIDs=ids);
            testCase.verifyTrue(design.Grouped);
            expected = patworks.modelSelection.makeSplits(36, Method="venetian", NumFolds=5, Groups=ids);
            testCase.verifyEqual(design.Splits, expected);
            for k = 1:numel(expected)
                testCase.verifyEmpty(intersect(ids(expected(k).TrainIndices), ids(expected(k).TestIndices)), ...
                    "No specimen in training and test of split " + k);
            end
            testCase.verifyEqual(design.Call("cal.NumSamples", "cal.SampleID", ""), ...
                "patworks.modelSelection.makeSplits(cal.NumSamples, Method=""venetian"", NumFolds=5, Groups=cal.SampleID)");
            testCase.verifySubstring(design.Label, "replicates of a SampleID together");
        end

        function classesAreSpreadOverEverySplit(testCase)
            classes = [repmat("a", 12, 1); repmat("b", 8, 1); repmat("c", 4, 1)];
            design = patworks.app.internal.defaultSplits(24, Classes=classes);
            testCase.verifyTrue(design.Stratified);
            testCase.verifyEqual(design.NumFolds, 4, 'The smallest class has 4 samples.');
            testCase.verifyEqual(design.Splits, patworks.modelSelection.makeSplits(24, ...
                Method="venetian", NumFolds=4, Labels=classes));
            testCase.verifyEqual(design.Call("numel(y)", "cal.SampleID", "y"), ...
                "patworks.modelSelection.makeSplits(numel(y), Method=""venetian"", NumFolds=4, Labels=y)");
            % Classes and replicates: whole specimens, spread by class.
            ids = "S" + ceil((1:24).' / 2);
            both = patworks.app.internal.defaultSplits(24, SampleIDs=ids, Classes=classes);
            testCase.verifyTrue(both.Grouped && both.Stratified);
            testCase.verifyEqual(both.NumFolds, 2, 'Class c has two specimens.');
            testCase.verifyEqual(both.Splits, patworks.modelSelection.makeSplits(24, ...
                Method="venetian", NumFolds=2, Groups=ids, Labels=classes));
            testCase.verifySubstring(both.Call("numel(y)", "cal.SampleID", "y"), ...
                "NumFolds=2, Groups=cal.SampleID, Labels=y)");
            % A class of one specimen cannot be cross-validated.
            testCase.verifyError(@() patworks.app.internal.defaultSplits(5, ...
                Classes=["a" "a" "a" "a" "b"]), 'patworks:app:ClassSize');
        end

        function blankRolesFollowOneRule(testCase)
            % Every window reads the calibration rows by calibrationRows:
            % all blank = all calibration, some blank = an error.
            X = repmat(1:5, 6, 1) + (1:6).';
            roles = ["calibration"; "calibration"; "test"; "calibration"; "test"; "calibration"];
            d = withRoles(X, roles);
            [isCal, got] = patworks.app.internal.calibrationRows(d);
            testCase.verifyEqual(isCal, roles == "calibration");
            testCase.verifyEqual(got, roles);
            blank = withRoles(X, strings(6, 1));
            testCase.verifyEqual(patworks.app.internal.calibrationRows(blank), true(6, 1));
            testCase.verifyEqual(patworks.app.internal.calibrationRows(patworks.SpectralData(X)), true(6, 1));
            partly = roles;
            partly(4) = "";
            partly = withRoles(X, partly);
            testCase.verifyError(@() patworks.app.internal.calibrationRows(partly), 'patworks:app:MissingRole');
            none = withRoles(X, repmat("test", 6, 1));
            testCase.verifyError(@() patworks.app.internal.calibrationRows(none), 'patworks:app:NoCalibration');
            testCase.verifyEqual(patworks.app.internal.calibrationRows(none, Required=false), false(6, 1));
            % The windows refuse the partly blank roles alike (before any window opens).
            y = (1:6).';
            withY = patworks.SpectralData(X, Y=y, Samples=partly.Samples);
            testCase.verifyError(@() patworks.app.CVScheme(withY, Visible="off"), 'patworks:app:MissingRole');
            testCase.verifyError(@() patworks.app.VariableSelection(withY, Visible="off"), 'patworks:app:MissingRole');
            testCase.verifyError(@() patworks.app.Model(withY, Visible="off"), 'patworks:app:MissingRole');
            testCase.verifyError(@() patworks.app.Explore(withY, Visible="off"), 'patworks:app:MissingRole');
        end
    end
end

function d = withRoles(X, roles)
    d = patworks.SpectralData(X, Samples=table(roles, 'VariableNames', {'Role'}));
end
