classdef ClassificationMetricsTest < matlab.unittest.TestCase
    %ClassificationMetricsTest - Matthews correlation and McNemar's test of classifiers
    %   MCC is checked against scikit-learn's matthews_corrcoef and against
    %   closed forms computed here from the confusion counts; McNemar's
    %   p-values against scipy.stats (binomtest, binom, chi2). The reference
    %   numbers are in tests/fixtures/classification_metrics_reference.json,
    %   written by tests/fixtures/make_classification_metrics_fixture.py.

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function mccMatchesScikitLearn(testCase)
            ref = ClassificationMetricsTest.reference();
            for k = 1:numel(ref.MCC)
                c = ref.MCC(k);
                weights = c.Weights;
                if isempty(weights)
                    actual = patworks.metrics.matthewsCorrelation(c.Truth, c.Predicted);
                else
                    actual = patworks.metrics.matthewsCorrelation(c.Truth, c.Predicted, ...
                        SampleWeights=weights);
                end
                testCase.verifyEqual(actual, c.MCC, 'AbsTol', 1e-12, sprintf('Case %d', k));
                text = patworks.metrics.evaluate(string(c.Truth), string(c.Predicted), Metric="mcc", ...
                    SampleWeights=weights);
                testCase.verifyEqual(text, c.MCC, 'AbsTol', 1e-12, sprintf('Case %d as text', k));
            end
        end

        function perfectAndInversePredictions(testCase)
            truth = ["a" "a" "b" "b" "b"];
            testCase.verifyEqual(patworks.metrics.matthewsCorrelation(truth, truth), 1, AbsTol=1e-15);
            inverse = ["b" "b" "a" "a" "a"];
            testCase.verifyEqual(patworks.metrics.matthewsCorrelation(truth, inverse), -1, AbsTol=1e-15);
            three = [1 1 2 2 3 3 3];
            testCase.verifyEqual(patworks.metrics.matthewsCorrelation(three, three), 1, AbsTol=1e-15);
            % Three classes, every prediction wrong but spread: above -1.
            rotated = [2 2 3 3 1 1 1];
            value = patworks.metrics.matthewsCorrelation(three, rotated);
            testCase.verifyLessThan(value, 0);
            testCase.verifyGreaterThan(value, -1);
        end

        function binaryFormulaEqualsGorodkin(testCase)
            % TP 5, FN 3, FP 2, TN 7 with positive class "p".
            truth = [repmat("p", 1, 8) repmat("n", 1, 9)];
            predicted = [repmat("p", 1, 5) repmat("n", 1, 3) repmat("p", 1, 2) repmat("n", 1, 7)];
            expected = (5*7 - 2*3) / sqrt((5+2) * (5+3) * (7+2) * (7+3));
            [value, details] = patworks.metrics.matthewsCorrelation(truth, predicted);
            testCase.verifyEqual(value, expected, AbsTol=1e-15);
            % One-vs-rest MCC of either class of a binary problem is the same number.
            testCase.verifyEqual(details.ClassMCC, [expected; expected], AbsTol=1e-15);
            report = patworks.metrics.classificationReport(truth, predicted);
            testCase.verifyEqual(report.MCC, expected, AbsTol=1e-15);
            testCase.verifyEqual(report.PerClass.MCC, [expected; expected], AbsTol=1e-15);
        end

        function multiclassClosedFormAndPerClassRows(testCase)
            truth     = ["A" "A" "A" "A" "B" "B" "C" "C"];
            predicted = ["A" "A" "A" "B" "B" "B" "C" "A"];
            % C = [3 1 0; 0 2 0; 1 0 1]: c = 6, s = 8, p = [4 3 1], t = [4 2 2].
            expected = (6*8 - (4*4 + 3*2 + 1*2)) / sqrt((64 - (16+9+1)) * (64 - (16+4+4)));
            [value, details] = patworks.metrics.matthewsCorrelation(truth, predicted);
            testCase.verifyEqual(value, expected, AbsTol=1e-15);
            perClass = [(3*3 - 1*1) / sqrt(4*4*4*4); (2*5 - 1*0) / sqrt(3*2*6*5); ...
                (1*6 - 0*1) / sqrt(1*2*6*7)];
            testCase.verifyEqual(details.ClassMCC, perClass, AbsTol=1e-15);
            report = patworks.metrics.classificationReport(truth, predicted);
            testCase.verifyEqual(report.MCC, expected, AbsTol=1e-15);
            testCase.verifyEqual(report.PerClass.MCC, perClass, AbsTol=1e-15);
            t = report.PerClass;
            closed = (t.TP .* t.TN - t.FP .* t.FN) ./ sqrt((t.TP + t.FP) .* (t.TP + t.FN) .* ...
                (t.TN + t.FP) .* (t.TN + t.FN));
            testCase.verifyEqual(t.MCC, closed, AbsTol=1e-15);
        end

        function notAssignedIsAClassWithoutMembers(testCase)
            truth     = ["A" "A" "A" "B" "B" "B"];
            predicted = ["A" "A" ""  "B" "B" "A"];
            % Square table over A, B, not assigned: [2 0 1; 1 2 0; 0 0 0].
            p = [3 2 1]; t = [3 3 0]; c = 4; s = 6;
            expected = (c*s - sum(p.*t)) / sqrt((s^2 - sum(p.^2)) * (s^2 - sum(t.^2)));
            report = patworks.metrics.classificationReport(truth, predicted);
            testCase.verifyEqual(report.MCC, expected, AbsTol=1e-15);
        end

        function undefinedMccIsNaN(testCase)
            truth = ["a" "a" "b" "b"];
            allA = ["a" "a" "a" "a"];
            [value, details] = patworks.metrics.matthewsCorrelation(truth, allA);
            testCase.verifyTrue(isnan(value), 'All predictions in one class: NaN, not 0.');
            testCase.verifyTrue(all(isnan(details.ClassMCC)));
            testCase.verifyTrue(isnan(patworks.metrics.evaluate(truth, allA, Metric="mcc")));
            testCase.verifyTrue(isnan(patworks.metrics.matthewsCorrelation(allA, truth)), ...
                'All true labels in one class: NaN.');
            report = patworks.metrics.classificationReport(truth, allA);
            testCase.verifyTrue(isnan(report.MCC));
            testCase.verifyTrue(all(isnan(report.PerClass.MCC)));
            % A class never predicted has no one-vs-rest MCC; the others do.
            [~, d] = patworks.metrics.matthewsCorrelation([1 1 2 2 3 3], [1 1 2 2 2 2]);
            testCase.verifyTrue(isnan(d.ClassMCC(3)));
            testCase.verifyTrue(all(isfinite(d.ClassMCC(1:2))));
        end

        function mccIsAScoringAndTuningMetric(testCase)
            info = patworks.metrics.definition("MCC");
            testCase.verifyEqual([info.Name info.Task info.Direction], ["mcc" "classification" "maximize"]);
            testCase.verifyEqual(patworks.metrics.definition("matthewsCorrelation").Name, "mcc");
            [X, y, folds] = ClassificationMetricsTest.iris();
            cv = patworks.modelSelection.crossValidate(patworks.classification.PLSDA(NumComponents=2), ...
                X, y, FoldIDs=folds, Scoring="mcc", NJobs=1);
            testCase.verifyEqual(cv.Score, ...
                patworks.metrics.matthewsCorrelation(cv.PooledTruth, cv.PooledPredictions), AbsTol=1e-15);
            grid = patworks.modelSelection.parameterGrid(struct('NumComponents', [1 2 3]));
            search = patworks.modelSelection.gridSearch( ...
                @(p) patworks.classification.PLSDA(NumComponents=p.NumComponents), grid, X, y, ...
                FoldIDs=folds, Scoring="mcc", NJobs=1);
            testCase.verifyEqual(string(search.Direction), "maximize");
            testCase.verifyEqual(search.BestScore, max(search.Results.SelectionScore));
        end

        function mcnemarMatchesScipy(testCase)
            ref = ClassificationMetricsTest.reference();
            for k = 1:numel(ref.McNemar)
                c = ref.McNemar(k);
                [a, b] = ClassificationMetricsTest.discordantTables(c.b, c.c, 3, 2);
                r = patworks.metrics.pairedClassifierComparison(a, b);
                s = r.Summary;
                label = sprintf('b=%d c=%d', c.b, c.c);
                testCase.verifyEqual([s.OnlyACorrect s.OnlyBCorrect s.BothCorrect s.BothWrong], ...
                    [c.b c.c 3 2], label);
                testCase.verifyEqual(s.PValueExact, c.PValueExact, 'RelTol', 1e-10, label);
                testCase.verifyEqual(s.PValueMidP, c.PValueMidP, 'RelTol', 1e-10, label);
                if isempty(c.ChiSquareCC)
                    testCase.verifyTrue(isnan(s.ChiSquareCC) && isnan(s.PValueChiSquareCC), label);
                else
                    testCase.verifyEqual(s.ChiSquareCC, c.ChiSquareCC, 'RelTol', 1e-12, 'AbsTol', 1e-15, label);
                    testCase.verifyEqual(s.PValueChiSquareCC, c.PValueChiSquareCC, 'RelTol', 1e-10, label);
                end
                testCase.verifyEqual([r.Test.b r.Test.c], [c.b c.c], label);
                testCase.verifyEqual(s.Unit, "sample");
                n = c.b + c.c + 5;
                testCase.verifyEqual(s.DeltaAccuracy, (c.c - c.b) / n, 'AbsTol', 1e-14, label);
            end
        end

        function crossValidatedClassifiersArePairedBySample(testCase)
            [X, y, folds] = ClassificationMetricsTest.iris();
            a = patworks.modelSelection.crossValidate(patworks.classification.PLSDA(NumComponents=1), ...
                X, y, FoldIDs=folds, NJobs=1);
            b = patworks.modelSelection.crossValidate(patworks.classification.PLSDA(NumComponents=3), ...
                X, y, FoldIDs=folds, NJobs=1);
            r = patworks.metrics.pairedClassifierComparison(a, b, ModelNames=["1 LV" "3 LV"]);
            okA = string(a.OutOfFoldPredictions) == y;
            okB = string(b.OutOfFoldPredictions) == y;
            s = r.Summary;
            testCase.verifyEqual([s.OnlyACorrect s.OnlyBCorrect], [nnz(okA & ~okB) nnz(~okA & okB)]);
            testCase.verifyEqual(s.Units, numel(y));
            testCase.verifyEqual(s.Accuracy_A, patworks.metrics.accuracy(y, string(a.OutOfFoldPredictions)), AbsTol=1e-15);
            testCase.verifyEqual(s.DeltaBalancedAccuracy, ...
                patworks.metrics.balancedAccuracy(y, string(b.OutOfFoldPredictions)) - ...
                patworks.metrics.balancedAccuracy(y, string(a.OutOfFoldPredictions)), AbsTol=1e-14);
            testCase.verifyEqual(s.MCC_B, ...
                patworks.metrics.matthewsCorrelation(y, string(b.OutOfFoldPredictions)), AbsTol=1e-14);
            testCase.verifyEqual(r.ModelNames, ["1 LV"; "3 LV"]);
            testCase.verifyEqual(r.Source, "cross-validation");
        end

        function repeatedAppearancesAndOtherSplitsAreRefused(testCase)
            [X, y, folds] = ClassificationMetricsTest.iris();
            n = numel(y);
            % Rows 1, 5, 9, ... are held out in both splits.
            splits = struct('TrainIndices', {(2:2:n).', (3:4:n).'}, ...
                'TestIndices', {(1:2:n).', sort([1:4:n, 2:2:n]).'});
            model = patworks.classification.PLSDA(NumComponents=2);
            twice = patworks.modelSelection.crossValidate(model, X, y, Splits=splits, NJobs=1);
            testCase.verifyError(@() patworks.metrics.pairedClassifierComparison(twice, twice), ...
                'patworks:metrics:RepeatedAppearances');
            a = patworks.modelSelection.crossValidate(model, X, y, FoldIDs=folds, NJobs=1);
            b = patworks.modelSelection.crossValidate(model, X, y, FoldIDs=mod(folds, 3) + 1, NJobs=1);
            testCase.verifyError(@() patworks.metrics.pairedClassifierComparison(a, b), ...
                'patworks:metrics:PairSplits');
            [ta, tb] = ClassificationMetricsTest.discordantTables(2, 1, 1, 1);
            testCase.verifyError(@() patworks.metrics.pairedClassifierComparison([ta; ta], [tb; tb]), ...
                'patworks:metrics:RepeatedAppearances');
            regression = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=1), ...
                X, double(folds), FoldIDs=folds, NJobs=1);
            testCase.verifyError(@() patworks.metrics.pairedClassifierComparison(regression, regression), ...
                'patworks:metrics:PairEvidence');
        end

        function scoringAliasesSelectTheRightComparison(testCase)
            % The task of a run comes from patworks.metrics.definition, so
            % every alias it accepts is refused by the comparison of the
            % other task (before 0.21 only the literal names were).
            [X, y, folds] = ClassificationMetricsTest.iris();
            [~, ~, codes] = unique(y);   % numeric class codes 1/2/3
            model = patworks.classification.PLSDA(NumComponents=2);
            for scoring = ["matthewsCorrelation" "balanced_accuracy"]
                cv = patworks.modelSelection.crossValidate(model, X, codes, ...
                    FoldIDs=folds, Scoring=scoring, NJobs=1);
                testCase.verifyError(@() patworks.metrics.pairedModelComparison(cv, cv), ...
                    'patworks:metrics:PairEvidence', scoring);
            end
            regression = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=1), ...
                X, double(folds), FoldIDs=folds, NJobs=1);
            regression.Scoring = "r_2";
            testCase.verifyError(@() patworks.metrics.pairedClassifierComparison(regression, regression), ...
                'patworks:metrics:PairEvidence');
        end

        function specimensAreTheIndependentUnit(testCase)
            % Three scans per specimen; the specimen's class is the majority.
            sample = string(1:9).';
            specimen = repelem(["s1"; "s2"; "s3"], 3);
            observed = repelem(["x"; "y"; "x"], 3);
            predA = ["x" "x" "y"  "y" "y" "y"  "y" "y" "x"].';   % s1 right, s2 right, s3 wrong
            predB = ["x" "y" "y"  "y" "x" "" "x" "x" "x"].';    % s1 wrong, s2 tie (no class), s3 right
            a = table(sample, specimen, observed, predA, 'VariableNames', {'SampleID', 'SpecimenID', 'Observed', 'Predicted'});
            b = table(sample, specimen, observed, predB, 'VariableNames', {'SampleID', 'SpecimenID', 'Observed', 'Predicted'});
            r = patworks.metrics.pairedClassifierComparison(a, b(end:-1:1, :));
            testCase.verifyEqual(r.Unit, "specimen");
            testCase.verifyEqual(r.Units.ID, ["s1"; "s2"; "s3"]);
            testCase.verifyEqual(r.Units.Scans, [3; 3; 3]);
            testCase.verifyEqual(r.Units.PredictionA, ["x"; "y"; "y"]);
            testCase.verifyEqual(r.Units.PredictionB, ["y"; ""; "x"]);
            testCase.verifyEqual([r.Summary.OnlyACorrect r.Summary.OnlyBCorrect r.Summary.Units], [2 1 3]);
            testCase.verifyEqual(r.Summary.PValueExact, 1);
            testCase.verifyEqual(r.Summary.Accuracy_A, 2/3, AbsTol=1e-15);
            testCase.verifyEqual(height(r.Appearances), 9);
            bad = a; bad.Observed(2) = "y";
            testCase.verifyError(@() patworks.metrics.pairedClassifierComparison(bad, bad), ...
                'patworks:metrics:PairIdentity');
        end
    end

    methods (Static)
        function ref = reference()
            root = fileparts(mfilename('fullpath'));
            ref = jsondecode(fileread(fullfile(root, 'fixtures', 'classification_metrics_reference.json')));
        end

        function [X, y, folds] = iris()
            d = patworks.datasets.load("iris");
            X = d.X;
            y = string(d.classLabels());
            y = y(:);
            folds = mod((0:numel(y)-1).', 5) + 1;
        end

        function [a, b] = discordantTables(onlyA, onlyB, both, neither)
            % Truth "x" for every sample; a correct prediction is "x".
            n = onlyA + onlyB + both + neither;
            predA = [repmat("x", onlyA, 1); repmat("y", onlyB, 1); repmat("x", both, 1); repmat("y", neither, 1)];
            predB = [repmat("y", onlyA, 1); repmat("x", onlyB, 1); repmat("x", both, 1); repmat("y", neither, 1)];
            id = string(1:n).';
            observed = repmat("x", n, 1);
            a = table(id, observed, predA, 'VariableNames', {'SampleID', 'Observed', 'Predicted'});
            b = table(id, observed, predB, 'VariableNames', {'SampleID', 'Observed', 'Predicted'});
        end
    end
end
