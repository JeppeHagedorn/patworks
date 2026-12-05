classdef DetectionPerformanceTest < matlab.unittest.TestCase
    %DetectionPerformanceTest - Check model decisions and linked source rows
    methods (TestClassSetup)
        function addProject(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Unit','Native','Detection'})
        function tieGroupsHaveCorrectCurvesAndAreas(t)
            truth = [1;0;1;0];
            result = patworks.metrics.detectionPerformance(truth,[.9;.7;.7;.2]);
            curve = result.Curves;
            t.verifyEqual(curve.Points.Threshold,[Inf;.9;.7;.2]);
            t.verifyEqual(curve.Points.TruePositive,[0;1;2;2]);
            t.verifyEqual(curve.Points.FalsePositive,[0;0;1;2]);
            t.verifyEqual(curve.ROCArea,7/8,AbsTol=1e-14);
            t.verifyEqual(curve.AveragePrecision,5/6,AbsTol=1e-14);
            % The two equal Youden optima have thresholds .9 and .7.
            t.verifyEqual(result.Threshold,.9);
            t.verifyEqual(result.Rows.Outcome,["TP";"TN";"FN";"TN"]);
        end

        function capAndConstantClassifierChooseConservativeBoundary(t)
            r = patworks.metrics.detectionPerformance([1;0;1;0],[.9;.8;.8;.2], ...
                MaxFalsePositiveRate=.5);
            tied = patworks.metrics.detectionPerformance([1;0],[.5;.5]);
            t.verifyEqual(r.Threshold,.8);
            t.verifyEqual(r.SelectionMethod,"max-sensitivity-at-fpr");
            t.verifyEqual(tied.Threshold,Inf);
            t.verifyEqual(tied.Curves.ROCArea,.5);
        end

        function changingHeldOutLabelsLeavesRuleAndCalibrationUnchanged(t)
            scores = [1;2;3;4;2;3];
            groups = ["calibration";"calibration";"calibration";"calibration";"test";"test"];
            a = patworks.metrics.detectionPerformance([0;0;1;1;1;0],scores,Cohort=groups);
            b = patworks.metrics.detectionPerformance([0;0;1;1;0;1],scores,Cohort=groups);
            t.verifyEqual(a.Threshold,3);
            t.verifyEqual(b.Threshold,a.Threshold);
            t.verifyEqual(a.Curves(1),b.Curves(1));
            t.verifyEqual(a.Rows.Outcome(5:6),["FN";"FP"]);
            t.verifyEqual(b.Rows.Outcome(5:6),["TN";"TP"]);
        end

        function fixedRulePreservesNocallDenominators(t)
            truth = [0;0;0;1;1;1]; scores = [.8;.1;NaN;.7;.1;9];
            r = patworks.metrics.detectionPerformance(truth,scores,Threshold=.5, ...
                Cohort="test",NoCall=[0;0;1;0;0;1]);
            s = r.Summary;
            t.verifyEqual([s.TP s.FP s.TN s.FN s.PositiveNoCalls s.NegativeNoCalls],ones(1,6));
            t.verifyEqual([s.Sensitivity s.Specificity s.Precision],[.5 .5 .5]);
            t.verifyEqual([s.Coverage s.DetectedPerPositive s.FalseAlarmsPerBlank],[2/3 1/3 1/3]);
            t.verifyEqual(r.Curves.Points.TruePositive(end),2);
            t.verifyEqual(r.SelectionMethod,"fixed");
        end

        function missingClassesAndEntirelyAbstainedCohortRemainVisible(t)
            group = ["negative";"negative";"positive";"none"];
            r = patworks.metrics.detectionPerformance([0;0;1;1],[0;1;4;NaN], ...
                Cohort=group,Threshold=.5,NoCall=[0;0;0;1]);
            t.verifyTrue(all(isnan(r.Summary.ROCArea)));
            t.verifyTrue(isnan(r.Summary.AveragePrecision(1)));
            t.verifyEqual(r.Summary.AveragePrecision(2),1);
            t.verifyEqual(r.Summary.Coverage(3),0);
            t.verifyEqual(r.Curves(3).Points.Threshold,Inf);
            t.verifyTrue(isnan(r.Summary.Sensitivity(3)));
            t.verifyEqual(r.Summary.DetectedPerPositive(3),0);
        end

        function specimensAggregateMixedTruthAndPartialNoCalls(t)
            truth = [0;1;0;0;1;0];
            r = patworks.metrics.detectionPerformance(truth,[.1;.8;.7;NaN;NaN;.2], ...
                SpecimenIDs=["A";"A";"B";"B";"C";"D"],Threshold=.5,NoCall=[0;0;0;1;1;0]);
            t.verifyEqual(r.Specimens.SpecimenID,["A";"B";"C";"D"]);
            t.verifyEqual(r.Specimens.Outcome,["TP";"FP";"no-call";"TN"]);
            t.verifyEqual(r.Specimens.NoCallRows,[0;1;1;0]);
            t.verifyTrue(isnan(r.Specimens.Score(3)));
            t.verifyEqual(r.Specimens.Truth,logical([1;0;1;0]));
            t.verifyEqual(r.Summary.Total,[6;4]);
            t.verifyEqual(r.Summary.FalseAlarmsPerBlank(2),.5);
        end

        function chooseThresholdAtSpecimenLevel(t)
            truth = [0;1;0;0;1;0];
            scores = [.9;.2;.8;.1;.95;.3];
            ids = ['a';'a';'b';'b';'c';'d'];
            r = patworks.metrics.detectionPerformance(truth,scores, ...
                SpecimenIDs=string(cellstr(ids)),CalibrationUnit="specimen");
            row = patworks.metrics.detectionPerformance(truth,scores);
            t.verifyEqual(r.Threshold,.9);
            t.verifyEqual(row.Threshold,.95);
        end

        function leakingSpecimenAndAmbiguousIdentitiesFail(t)
            t.verifyError(@()patworks.metrics.detectionPerformance([1;0],[2;1], ...
                Cohort=["calibration";"test"],SpecimenIDs=[1;1],Threshold=2), ...
                'patworks:metrics:DetectionLeakage');
            t.verifyError(@()patworks.metrics.detectionPerformance([1;0],[2;1], ...
                OriginalRows=[2;2]),'patworks:metrics:DetectionIdentity');
            t.verifyError(@()patworks.metrics.detectionPerformance([1;0],[2;1], ...
                SpecimenIDs=["a";"b";"c"]),'patworks:metrics:DetectionIdentity');
        end

        function invalidThresholdSelectionAndMissingScoresFail(t)
            t.verifyError(@()patworks.metrics.detectionPerformance([0;0],[2;1]), ...
                'patworks:metrics:DetectionCalibration');
            t.verifyError(@()patworks.metrics.detectionPerformance([1;0],[2;NaN], ...
                Threshold=2),'patworks:metrics:DetectionScores');
            t.verifyError(@()patworks.metrics.detectionPerformance([1;0],[2;1], ...
                MaxFalsePositiveRate=.1,Threshold=.8),'patworks:metrics:DetectionThreshold');
        end

        function selectionLinksAcrossViewsAndClickPicksCorrectSpectrum(t)
            rows = [12;37;12;18];
            c = ["calibration";"calibration";"test";"test"];
            r = patworks.metrics.detectionPerformance([0;1;0;1],[0;3;4;1], ...
                Threshold=2,Cohort=c,OriginalRows=rows);
            X = [9 8 3;1 2 2;4 1 9;3 2 5];
            v = patworks.plotting.DetectionPerformancePlot(r,X,Wavelengths=[1000 1400 2000]);
            w = patworks.plotting.DetectionPerformancePlot(r,X);
            t.addTeardown(@delete,v); t.addTeardown(@delete,w);
            link = patworks.plotting.linkSelections({v,w}); t.addTeardown(@delete,link);
            [~,ax] = v.show(Visible="off");
            cohorts = findobj(ax(3),'Tag','DetectionOutcome');
            testGroup = cohorts(arrayfun(@(h)isequal(h.UserData,[3;4]),cohorts));
            feval(testGroup.ButtonDownFcn,testGroup,struct('DataIndex',1));
            t.verifyEqual(v.exportSelected().Outcome,"FP");
            t.verifyEqual(w.exportSelected().OriginalRow,12);
            t.verifyEqual(w.exportSelected().Cohort,"test");
            spectra = findobj(ax(4),'Type','line');
            t.verifyEqual(spectra.YData,X(3,:));
            t.verifyEqual(spectra.XData,[1000 1400 2000]);
            w.selectSamples("test",18);
            t.verifyEqual(v.exportSelected().Outcome,"FN");
            w.selectSamples([]);
            t.verifyEmpty(v.exportSelected());
        end
    end
end
