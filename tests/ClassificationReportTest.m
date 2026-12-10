classdef ClassificationReportTest < matlab.unittest.TestCase
    %ClassificationReportTest - Per-class figures of merit of discriminant and SIMCA models
    %   Counts are checked by hand on small label sets, the overall numbers
    %   against patworks.metrics.accuracy and balancedAccuracy, and the
    %   membership form against a SIMCA model's diagnostics.

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function labelsGiveSensitivitySpecificityPrecisionAndF1(testCase)
            truth     = ["A" "A" "A" "A" "B" "B" "C" "C"];
            predicted = ["A" "A" "A" "B" "B" "B" "C" "A"];
            r = patworks.metrics.classificationReport(truth, predicted);
            t = r.PerClass;
            testCase.verifyEqual(r.Mode, "labels");
            testCase.verifyEqual(t.Class, ["A"; "B"; "C"]);
            testCase.verifyEqual(t.Support, [4; 2; 2]);
            testCase.verifyEqual(t.Assigned, [4; 3; 1]);
            testCase.verifyEqual([t.TP t.FN t.FP t.TN], [3 1 1 3; 2 0 1 5; 1 1 0 6]);
            testCase.verifyEqual(t.Sensitivity, [3/4; 1; 1/2], AbsTol=1e-15);
            testCase.verifyEqual(t.Specificity, [3/4; 5/6; 1], AbsTol=1e-15);
            testCase.verifyEqual(t.Precision, [3/4; 2/3; 1], AbsTol=1e-15);
            f1 = 2 * t.Precision .* t.Sensitivity ./ (t.Precision + t.Sensitivity);
            testCase.verifyEqual(t.F1, f1, AbsTol=1e-15);
            testCase.verifyEqual(r.MacroF1, mean(f1), AbsTol=1e-15);
            testCase.verifyEqual(r.Accuracy, patworks.metrics.accuracy(truth, predicted), AbsTol=1e-15);
            testCase.verifyEqual(r.BalancedAccuracy, patworks.metrics.balancedAccuracy(truth, predicted), ...
                AbsTol=1e-15);
            testCase.verifyEqual(r.Counts, [3 1 0 0; 0 2 0 0; 1 0 1 0]);
            testCase.verifyEqual(r.ColumnClasses, ["A"; "B"; "C"; "Not assigned"]);
            testCase.verifyEqual(r.RowClasses, ["A"; "B"; "C"]);
            testCase.verifyEqual([r.NumSamples r.NumNotAssigned r.NumMultiple r.NumOutside], [8 0 0 0]);
            testCase.verifyEqual(r.Counts(:, 1:3), patworks.metrics.confusionMatrix(truth, predicted));
        end

        function unassignedSamplesCountAgainstTheirClass(testCase)
            % A strict SIMCA label "" (no class or several) is no class at all.
            truth = categorical(["A"; "A"; "B"; "B"; "B"]);
            predicted = ["A"; ""; "B"; missing; "A"];
            r = patworks.metrics.classificationReport(truth, predicted);
            t = r.PerClass;
            testCase.verifyEqual(t.NotAssigned, [1; 1]);
            testCase.verifyEqual(t.Sensitivity, [1/2; 1/3], AbsTol=1e-15);
            testCase.verifyEqual(t.Specificity, [2/3; 1], AbsTol=1e-15);
            testCase.verifyEqual(r.NumNotAssigned, 2);
            testCase.verifyEqual(r.Accuracy, 2/5, AbsTol=1e-15);
            testCase.verifyEqual(r.Counts(:, end), [1; 1]);
            testCase.verifyEqual(r.Accuracy, patworks.metrics.accuracy(string(truth), ...
                fillmissing(predicted, 'constant', "")), AbsTol=1e-15);
        end

        function numericLabelsAndClassOrder(testCase)
            truth = [2; 2; 10; 10];
            predicted = [2; 10; 10; NaN];
            r = patworks.metrics.classificationReport(truth, predicted);
            testCase.verifyEqual(r.Classes, ["2"; "10"], 'Numbers sort as numbers.');
            testCase.verifyEqual(r.NumNotAssigned, 1);
            ordered = patworks.metrics.classificationReport(truth, predicted, Classes=[10 2 5]);
            testCase.verifyEqual(ordered.PerClass.Class, ["10"; "2"; "5"]);
            testCase.verifyTrue(isnan(ordered.PerClass.Sensitivity(3)), 'No members: NaN sensitivity.');
            testCase.verifyTrue(isnan(ordered.PerClass.Precision(3)), 'Never assigned: NaN precision.');
            testCase.verifyEqual(ordered.BalancedAccuracy, mean([1/2 1/2]), AbsTol=1e-15);
            % Numeric truth against the text labels of a strict SIMCA model.
            text = patworks.metrics.classificationReport(truth, ["2"; ""; "10"; "10"]);
            testCase.verifyEqual(text.PerClass.Class, ["10"; "2"], 'Text labels sort as text.');
            testCase.verifyEqual(text.PerClass.TP, [2; 1]);
            % Never right: F1 is 0, not NaN.
            wrong = patworks.metrics.classificationReport(["A"; "B"], ["B"; "A"]);
            testCase.verifyEqual(wrong.PerClass.F1, [0; 0]);
        end

        function neverAssignedClassHasZeroF1(testCase)
            % F1 = 2TP/(2TP+FP+FN): a class with members that is never
            % predicted has F1 0, so the macro F1 stays finite.
            truth     = ["A"; "A"; "B"; "B"; "C"; "C"];
            predicted = ["A"; "A"; "A"; "C"; "C"; "C"];
            r = patworks.metrics.classificationReport(truth, predicted);
            t = r.PerClass;
            testCase.verifyTrue(isnan(t.Precision(2)), 'Never assigned: NaN precision.');
            testCase.verifyEqual(t.F1, [2*2/(2*2+1+0); 0; 2*2/(2*2+1+0)], AbsTol=1e-15);
            testCase.verifyEqual(r.MacroF1, mean([0.8 0 0.8]), AbsTol=1e-15);
            % No members and never assigned: 0/0 stays NaN and is left out.
            extra = patworks.metrics.classificationReport(truth, predicted, Classes=["A" "B" "C" "D"]);
            testCase.verifyTrue(isnan(extra.PerClass.F1(4)));
            testCase.verifyEqual(extra.MacroF1, r.MacroF1, AbsTol=1e-15);
        end

        function logicalLabelsWithAClassOrder(testCase)
            truth = [true; true; false; false];
            predicted = [true; false; false; false];
            r = patworks.metrics.classificationReport(truth, predicted, Classes=[false true]);
            testCase.verifyEqual(r.Mode, "labels");
            testCase.verifyEqual(r.Classes, ["false"; "true"]);
            testCase.verifyEqual(r.PerClass.TP, [2; 1]);
            testCase.verifyEqual(r.Accuracy, 3/4, AbsTol=1e-15);
            % A one-column acceptance matrix for one class model is still membership.
            one = patworks.metrics.classificationReport(["A"; "A"; "B"; "B"], ...
                [true; false; false; true], Classes="A");
            testCase.verifyEqual(one.Mode, "membership");
        end

        function membershipJudgesEveryClassModelOnItsOwn(testCase)
            truth = ["A"; "A"; "A"; "B"; "B"; "X"];
            accepted = logical([1 0; 1 1; 0 0; 0 1; 1 1; 0 0]);
            r = patworks.metrics.classificationReport(truth, accepted, Classes=["A" "B"]);
            t = r.PerClass;
            testCase.verifyEqual(r.Mode, "membership");
            testCase.verifyEqual(t.Support, [3; 2]);
            testCase.verifyEqual(t.Assigned, [3; 3]);
            testCase.verifyEqual(t.Sensitivity, [2/3; 1], AbsTol=1e-15);
            testCase.verifyEqual(t.Specificity, [2/3; 3/4], 'Specificity counts the unknown class X among the non-members.', AbsTol=1e-15);
            testCase.verifyEqual(t.Precision, [2/3; 2/3], AbsTol=1e-15);
            testCase.verifyEqual(t.NotAssigned, [1; 0]);
            testCase.verifyEqual(t.Multiple, [1; 1]);
            testCase.verifyEqual([r.NumNotAssigned r.NumMultiple r.NumOutside], [2 2 1]);
            testCase.verifyEqual(r.Accuracy, 2/6, 'Own class only: rows 1 and 4.', AbsTol=1e-15);
            testCase.verifyEqual(r.BalancedAccuracy, mean([2/3 1]), AbsTol=1e-15);
            testCase.verifyEqual(r.RowClasses, ["A"; "B"; "X"]);
            testCase.verifyEqual(r.Counts, [2 1 1; 1 2 0; 0 0 1]);
        end

        function simcaMembershipThroughAPipelineOnSpectralData(testCase)
            d = patworks.datasets.load("iris");
            d = d.rows(1:3:150);
            labels = string(d.classLabels());
            model = fit(patworks.Pipeline({patworks.classification.SIMCA(NumComponents=2, NJobs=1)}), d, labels);
            details = diagnostics(model, d);   % SIMCA takes the Pipeline's Metadata now
            simca = model.Steps{end};
            r = patworks.metrics.classificationReport(labels, details.Membership, Classes=simca.Classes);
            testCase.verifyEqual(r.Classes, ["setosa"; "versicolor"; "virginica"]);
            testCase.verifyEqual(r.PerClass.Support, [17; 17; 16]);
            strict = patworks.metrics.classificationReport(labels, predict(model, d));
            testCase.verifyEqual(strict.Accuracy, r.Accuracy, 'Own class only is the strict SIMCA label.', AbsTol=1e-15);
            testCase.verifyEqual(r.PerClass.Sensitivity, ...
                sum(details.Membership & labels == simca.Classes.', 1).' ./ r.PerClass.Support, AbsTol=1e-15);
        end

        function invalidInputsHaveIdentifiers(testCase)
            f = @patworks.metrics.classificationReport;
            testCase.verifyError(@() f(["A"; ""], ["A"; "A"]), 'patworks:metrics:InvalidLabels');
            testCase.verifyError(@() f(["A"; "B"], "A"), 'patworks:metrics:InvalidLabels');
            testCase.verifyError(@() f(["A"; "B"], {1; 2}), 'patworks:metrics:InvalidLabels');
            testCase.verifyError(@() f([1; Inf], [1; 1]), 'patworks:metrics:InvalidLabels');
            testCase.verifyError(@() f(["A"; "B"], true(2, 3), Classes=["A" "B"]), ...
                'patworks:metrics:InvalidLabels');
            testCase.verifyError(@() f(["A"; "B"], ["A"; "C"], Classes=["A" "B"]), ...
                'patworks:metrics:UnknownClass');
            testCase.verifyError(@() f(["A"; "B"], ["A"; "B"], Classes=["A" "B" "A"]), ...
                'patworks:metrics:ClassOrder');
            testCase.verifyError(@() f([], []), 'patworks:metrics:InvalidLabels');
        end
    end
end
