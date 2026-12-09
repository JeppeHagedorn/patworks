classdef SummarizeWorkflowTest < matlab.unittest.TestCase
    %SummarizeWorkflowTest - Verify agent-native workflow summary, guardrails, and new skill recipes

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'skills', 'patworks-matlab', 'scripts')));
        end
    end

    methods (Test)
        function summarizeWorkflowProducesCleanJSONAndDetectsOutlierArchetypes(testCase)
            stream = RandStream('mt19937ar', 'Seed', 5101);
            wn = linspace(1000, 1800, 80);
            peak = exp(-((wn - 1400)/45).^2);
            conc = linspace(2, 4, 60).';
            conc(60) = 6.0;
            X = conc * peak + 0.008 * randn(stream, 60, 80);
            y = 2.0 * conc + 0.015 * randn(stream, 60, 1);
            conc(3) = 3.8;
            X(3,:) = conc(3) * peak;
            y(3) = 2.0 * conc(3) + 1.8;

            Xte = linspace(2.2, 3.8, 12).' * peak + 0.008 * randn(stream, 12, 80);
            yte = 2.0 * linspace(2.2, 3.8, 12).';

            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(WithStd=false), ...
                patworks.regression.PLS(NumComponents=1, Scale=false)}).fit(X, y);

            [summary, jsonText] = patworks.inspector.summarizeWorkflow(pipe, X, y, ...
                XTest=Xte, YTest=yte, Axis=wn, AxisUnits="cm^-1", ResponseUnits="% w/w");

            testCase.verifyEqual(string(summary.ToolboxVersion), patworks.report.internal.toolboxVersion());
            testCase.verifyEqual(summary.Model.NumSteps, 2);
            testCase.verifyEqual(summary.Model.NumComponents, 1);
            testCase.verifyTrue(summary.OutlierTriage.Available);
            testCase.verifyTrue(ismember(3, summary.OutlierTriage.InfluentialAssaySuspects));
            testCase.verifyTrue(ismember(60, summary.OutlierTriage.GoodLeverageAnchors));
            testCase.verifyTrue(any(string({summary.Warnings.Code}) == "patworks:diagnostics:InfluentialAssaySuspects"));

            decoded = jsondecode(char(jsonText));
            testCase.verifyEqual(string(decoded.ToolboxVersion), patworks.report.internal.toolboxVersion());
            testCase.verifyEqual(string(decoded.SchemaVersion), "patworks.workflowSummary.v1");
            testCase.verifyTrue(isfinite(decoded.Performance.ExternalTest.RMSE));
        end

        function summarizeWorkflowFlagsActiveAugmenterAndMissingValidation(testCase)
            stream = RandStream('mt19937ar', 'Seed', 5102);
            X = randn(stream, 24, 30);
            y = X(:, 1) + 0.05 * randn(stream, 24, 1);
            pipe = patworks.Pipeline({ ...
                patworks.augmentation.AddNoise(Scale=0.01, Seed=7), ...
                patworks.regression.PLS(NumComponents=2, Scale=false)}).fit(X, y);

            summary = patworks.inspector.summarizeWorkflow(pipe, X, y);
            codes = string({summary.Warnings.Code});
            testCase.verifyTrue(ismember("patworks:diagnostics:ActiveAugmenterInPipeline", codes));
            testCase.verifyTrue(ismember("patworks:diagnostics:MissingValidationCohort", codes));
        end

        function newMonteCarloAndTriageSkillRecipesExecuteHeadlessly(testCase)
            mc = patworksRecipe("montecarlo");
            testCase.verifyEqual(mc.Status, "passed");
            testCase.verifyTrue(isfield(mc, 'BayesianCLS'));
            testCase.verifyTrue(isfield(mc, 'UncertaintyPropagation'));

            tr = patworksRecipe("triage");
            testCase.verifyEqual(tr.Status, "passed");
            testCase.verifyTrue(isfield(tr, 'WorkflowSummary'));
            testCase.verifyTrue(isfield(tr, 'MCCV'));
        end

        function summaryTriageEqualsTheTriagePlot(testCase)
            % summarizeWorkflow uses the triage kernel without the plot
            % class; the kernel and OutlierTriagePlot must agree exactly.
            [model, X, y, Xtest, ytest] = triageData();
            triageView = patworks.plotting.OutlierTriagePlot(model, X, y, XTest=Xtest, YTest=ytest);
            triage = patworks.diagnostics.internal.outlierTriage(model, X, y, XTest=Xtest, YTest=ytest);
            testCase.verifyTrue(isequaln(triageView.TriageTable, triage.TriageTable));
            testCase.verifyTrue(isequaln(triageView.Limits, triage.Limits));
            testCase.verifyTrue(isequaln(triageView.getSampleMap(), triage.SampleMap));
            summary = patworks.diagnostics.summarizeWorkflow(model, X, y, XTest=Xtest, YTest=ytest);
            calibration = triage.TriageTable(triage.TriageTable.Cohort == "calibration", :);
            testCase.verifyEqual(summary.OutlierTriage.SpectralResidualAnomalies, ...
                calibration.OriginalRow(calibration.Archetype == "spectral-residual").');
        end
    end
end

function [model, X, y, Xtest, ytest] = triageData()
    t = linspace(-1, 1, 30).';
    X = [t t.^2 sin(2*t) cos(3*t) exp(.4*t) t.^3];
    X(7, 3) = X(7, 3) + 0.4;
    y = 2*t - .1*t.^2 + .6*sin(2*t) + 0.01*cos(17*t);
    s = linspace(-.9, .9, 8).';
    Xtest = [s s.^2 sin(2*s) cos(3*s) exp(.4*s) s.^3];
    ytest = 2*s - .1*s.^2 + .6*sin(2*s) + 0.02;
    model = fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
        patworks.regression.PLS(NumComponents=3)}), X, y);
end
