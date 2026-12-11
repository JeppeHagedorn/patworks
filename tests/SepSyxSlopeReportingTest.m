classdef SepSyxSlopeReportingTest < matlab.unittest.TestCase
    %SepSyxSlopeReportingTest - Verify SEP, Syx, and Slope across metrics, models, plots, and reports

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags={'Unit','Native'})
        function pureOffsetSeparatesBiasFromSEPSyxAndSlope(testCase)
            y = [1; 2; 3; 4; 5];
            p = y + 0.5;
            testCase.verifyEqual(patworks.metrics.rmse(y, p), 0.5, AbsTol=1e-15);
            testCase.verifyEqual(patworks.metrics.sep(y, p), 0, AbsTol=1e-15);
            testCase.verifyEqual(patworks.metrics.syx(y, p), 0, AbsTol=1e-15);
            testCase.verifyEqual(patworks.metrics.slope(y, p), 1, AbsTol=1e-15);

            stats = patworks.metrics.regressionStatistics(y, p);
            testCase.verifyEqual(stats.Summary.Bias, 0.5, AbsTol=1e-15);
            testCase.verifyEqual(stats.Summary.SEP, 0, AbsTol=1e-15);
            testCase.verifyEqual(stats.Summary.Syx, 0, AbsTol=1e-15);
            testCase.verifyEqual(stats.Summary.Slope, 1, AbsTol=1e-15);
            testCase.verifyEqual(stats.Summary.Intercept, 0.5, AbsTol=1e-15);
        end

        function pureMultiplicativeSlopeHasZeroSyxAndNonzeroSEP(testCase)
            y = [1; 2; 3; 4; 5];
            p = 1.2 * y;
            testCase.verifyEqual(patworks.metrics.slope(y, p), 1.2, AbsTol=1e-15);
            testCase.verifyEqual(patworks.metrics.syx(y, p), 0, AbsTol=1e-14);
            testCase.verifyGreaterThan(patworks.metrics.sep(y, p), 0);
            testCase.verifyGreaterThan(patworks.metrics.rmse(y, p), 0);

            stats = patworks.metrics.regressionStatistics(y, p);
            testCase.verifyEqual(patworks.metrics.sep(y, p), stats.Summary.SEP, AbsTol=1e-15);
            testCase.verifyEqual(patworks.metrics.syx(y, p), stats.Summary.Syx, AbsTol=1e-15);
            testCase.verifyEqual(patworks.metrics.slope(y, p), stats.Summary.Slope, AbsTol=1e-15);
        end

        function randomScatterMultiResponseAndEdgeCasesMatchDefinitions(testCase)
            stream = RandStream('mt19937ar', 'Seed', 2026);
            y = [linspace(1, 10, 20).', linspace(-5, 5, 20).'];
            p = [0.95 * y(:,1) + 0.3 + 0.2 * randn(stream, 20, 1), ...
                 1.10 * y(:,2) - 0.4 + 0.3 * randn(stream, 20, 1)];

            [sepVal, sepDet] = patworks.metrics.sep(y, p);
            [syxVal, syxDet] = patworks.metrics.syx(y, p);
            [slopeVal, slopeDet] = patworks.metrics.slope(y, p);
            stats = patworks.metrics.regressionStatistics(y, p);

            testCase.verifyEqual(sepDet.PerOutput(:), stats.Summary.SEP, AbsTol=1e-15);
            testCase.verifyEqual(syxDet.PerOutput(:), stats.Summary.Syx, AbsTol=1e-15);
            testCase.verifyEqual(slopeDet.PerOutput(:), stats.Summary.Slope, AbsTol=1e-15);
            testCase.verifyEqual(sepVal, mean(stats.Summary.SEP), AbsTol=1e-15);
            testCase.verifyEqual(syxVal, mean(stats.Summary.Syx), AbsTol=1e-15);
            testCase.verifyEqual(slopeVal, mean(stats.Summary.Slope), AbsTol=1e-15);

            % Uniform weights match unweighted exactly
            w = 3 * ones(20, 1);
            testCase.verifyEqual(patworks.metrics.sep(y, p, SampleWeights=w), sepVal, AbsTol=1e-14);
            testCase.verifyEqual(patworks.metrics.syx(y, p, SampleWeights=w), syxVal, AbsTol=1e-14);
            testCase.verifyEqual(patworks.metrics.slope(y, p, SampleWeights=w), slopeVal, AbsTol=1e-14);

            % Edge cases: n < 2, n < 3, constant y, VectorAsSamples=false
            testCase.verifyTrue(isnan(patworks.metrics.sep(1, 2)));
            testCase.verifyTrue(isnan(patworks.metrics.slope(1, 2)));
            testCase.verifyTrue(isnan(patworks.metrics.syx([1; 2], [1.1; 2.2])));
            testCase.verifyEqual(patworks.metrics.sep([1; 2], [1.1; 2.3]), std([0.1; 0.3], 0), AbsTol=1e-15);
            testCase.verifyTrue(isnan(patworks.metrics.slope([5; 5; 5], [4; 5; 6])));
            testCase.verifyTrue(isnan(patworks.metrics.syx([5; 5; 5], [4; 5; 6])));
            testCase.verifyTrue(isnan(patworks.metrics.sep([1 2], [1 3], VectorAsSamples=false)));

            % Metric definitions & path scoring
            testCase.verifyEqual(patworks.metrics.definition("sep").Direction, "minimize");
            testCase.verifyEqual(patworks.metrics.definition("syx").Direction, "minimize");
            testCase.verifyEqual(patworks.metrics.definition("slope").Task, "regression");

            pathPred = cat(1, reshape(p, 1, 20, 2), reshape(p + 0.5, 1, 20, 2));
            sepPath = patworks.metrics.internal.scoreRegressionPath("sep", y, pathPred, [1 2], []);
            syxPath = patworks.metrics.internal.scoreRegressionPath("syx", y, pathPred, [1 2], []);
            slopePath = patworks.metrics.internal.scoreRegressionPath("slope", y, pathPred, [1 2], []);
            testCase.verifyEqual(sepPath, [sepVal; sepVal], AbsTol=1e-14);
            testCase.verifyEqual(syxPath, [syxVal; syxVal], AbsTol=1e-14);
            testCase.verifyEqual(slopePath, [slopeVal; slopeVal], AbsTol=1e-14);
        end

        function searchesRejectScoringWithoutADirection(testCase)
            % Slope has a target (1), not a better direction. Up to 0.20
            % gridSearch kept its first candidate and plsPathSearch chose
            % the largest slope, without an error.
            stream = RandStream('mt19937ar', 'Seed', 31);
            X = randn(stream, 30, 6);
            y = X(:, 1) + 0.1*randn(stream, 30, 1);
            splits = patworks.modelSelection.makeSplits(30, NumFolds=3, Seed=1);
            id = 'patworks:modelSelection:MissingDirection';
            candidates = struct('a', {1, 2, 3});
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                @(c) patworks.regression.PLS(NumComponents=c.a), candidates, X, y, ...
                Splits=splits, Scoring="slope", NJobs=1), id);
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) [], struct(), 1:3, X, y, Splits=splits, Scoring="slope", NJobs=1), id);
            % A callback with an explicit direction ranks by closeness to 1.
            result = patworks.modelSelection.gridSearch( ...
                @(c) patworks.regression.PLS(NumComponents=c.a), candidates, X, y, Splits=splits, ...
                Scoring=@(t, p) abs(1 - patworks.metrics.slope(t, p)), ...
                Direction="minimize", NJobs=1);
            testCase.verifyEqual(result.Direction, "minimize");
        end

        function intervalSearchAndPermutationImportanceRejectSlope(testCase)
            stream = RandStream('mt19937ar', 'Seed', 32);
            X = randn(stream, 30, 12);
            y = X(:, 1) + 0.1*randn(stream, 30, 1);
            splits = patworks.modelSelection.makeSplits(30, NumFolds=3, Seed=1);
            testCase.verifyError(@() patworks.modelSelection.multiIntervalPLSSearch( ...
                X, y, Width=4, Components=1:2, Strategy="forward", MaxIntervals=2, ...
                Splits=splits, Scoring="slope", NJobs=1), ...
                'patworks:modelSelection:MissingDirection');
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                model, X, y, Scoring="slope", NumRepeats=2), 'patworks:explain:Direction');
        end

        function regressorsAndPipelineExposeMetricsInDiagnostics(testCase)
            stream = RandStream('mt19937ar', 'Seed', 2027);
            n = 24;
            p = 6;
            X = randn(stream, n, p);
            y = 2 * X(:,1) - 1.5 * X(:,2) + 0.1 * randn(stream, n, 1);

            % PLS & Pipeline
            plsModel = patworks.regression.PLS(NumComponents=2).fit(X, y);
            dPLS = plsModel.diagnostics(X, y);
            verifyMetricsStruct(testCase, dPLS.Metrics, y, dPLS.Predictions);

            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2)}).fit(X, y);
            dPipe = pipe.diagnostics(X, y);
            verifyMetricsStruct(testCase, dPipe.Metrics, y, dPipe.Predictions);

            % MLR & PCR (LinearRegressor)
            mlr = patworks.regression.MLR().fit(X, y);
            dMLR = mlr.diagnostics(X, y);
            verifyMetricsStruct(testCase, dMLR.Metrics, y, dMLR.Predictions);

            pcr = patworks.regression.PCR(NumComponents=3).fit(X, y);
            dPCR = pcr.diagnostics(X, y);
            verifyMetricsStruct(testCase, dPCR.Metrics, y, dPCR.Predictions);

            % HuberPLS & RobustPLS
            hpls = patworks.regression.HuberPLS(NumComponents=2).fit(X, y);
            dHuber = hpls.diagnostics(X, y);
            verifyMetricsStruct(testCase, dHuber.Metrics, y, dHuber.Predictions);

            rpls = patworks.regression.RobustPLS(NumComponents=2).fit(X, y);
            dRobust = rpls.diagnostics(X, y);
            verifyMetricsStruct(testCase, dRobust.Metrics, y, dRobust.Predictions);

            % SPORT
            sport = patworks.regression.SPORT({[]}, NumComponents=2).fit(X, y);
            dSport = sport.diagnostics(X, y);
            verifyMetricsStruct(testCase, dSport.Metrics, y, dSport.Predictions);

            % BiasCorrectedRegressor
            bcr = patworks.regression.BiasCorrectedRegressor(plsModel).fit(X, y);
            dBCR = bcr.diagnostics(X, y);
            verifyMetricsStruct(testCase, dBCR.Metrics, y, dBCR.Predictions);
            % A row of references is one response, as in the other regressors.
            bcrRow = fit(patworks.regression.BiasCorrectedRegressor(plsModel), X, y.');
            testCase.verifyEqual(predict(bcrRow, X), predict(bcr, X), AbsTol=1e-12);

            % SBC
            Xnoise = 0.05 * randn(stream, 12, p);
            g = [1 0 0 0 0 0];
            sbc = patworks.regression.SBC(AnalyteSpectrum=g).fit(Xnoise);
            dSBC = sbc.diagnostics(X, y);
            verifyMetricsStruct(testCase, dSBC.Metrics, y, dSBC.Prediction);

            % DomainInvariantPLS
            dipals = patworks.regression.DomainInvariantPLS(NumComponents=2).fit(X, y, X + 0.1);
            dDI = dipals.diagnostics(X, y, Domain="source");
            verifyMetricsStruct(testCase, dDI.Metrics, y, dDI.Predictions);

            % CLS
            C = [linspace(0.2, 0.8, 12).', linspace(0.8, 0.2, 12).'];
            S = [1 2 3 2 1 0.5; 0.5 1 1.5 3 2 1];
            Xmix = C * S + 0.01 * randn(stream, 12, 6);
            cls = patworks.regression.CLS(Algorithm="ls").fit(Xmix, C);
            dCLS = cls.diagnostics(Xmix, C);
            verifyMetricsStruct(testCase, dCLS.Metrics, C, dCLS.Concentrations);

            % MultiBlockRegressor
            ids = "S" + string((1:n)');
            blocks = struct( ...
                'A', struct('Data', X(:, 1:3), 'SampleIDs', ids), ...
                'B', struct('Data', X(:, 4:6), 'SampleIDs', ids));
            mbr = patworks.regression.MultiBlockRegressor( ...
                Estimator=patworks.regression.PLS(NumComponents=2)).fit(blocks, y, SampleIDs=ids);
            dMBR = mbr.diagnostics(blocks, y, SampleIDs=ids);
            verifyMetricsStruct(testCase, dMBR.Metrics, y, dMBR.Predictions);

            % NPLS (default SampleMode=3: [mode1 x mode2 x samples])
            Xtensor = reshape(randn(stream, 4, 3, n), 4, 3, n);
            npls = patworks.multiway.NPLS(NumComponents=2,SampleMode=3).fit(Xtensor, y);
            dNPLS = npls.diagnostics(Xtensor, y);
            verifyMetricsStruct(testCase, dNPLS.Metrics, y, dNPLS.Predictions);
        end

        function inspectorPlotWorkflowAndReportsSurfaceSEPSyxSlope(testCase)
            stream = RandStream('mt19937ar', 'Seed', 2028);
            X = randn(stream, 30, 6);
            y = 1.8 * X(:,1) - 0.9 * X(:,2) + 0.15 * randn(stream, 30, 1);
            Xtr = X(1:18, :); ytr = y(1:18);
            Xte = X(19:24, :); yte = y(19:24);
            Xva = X(25:30, :); yva = y(25:30);

            model = patworks.regression.PLS(NumComponents=2).fit(Xtr, ytr);
            insp = patworks.inspector.PLSInspector(model, Xtr, ytr, ...
                XTest=Xte, YTest=yte, XValidation=Xva, YValidation=yva);

            % Dependent properties and methods
            testCase.verifyEqual(insp.SEPTrain, insp.regressionSEP('train'), AbsTol=1e-15);
            testCase.verifyEqual(insp.SEPTest, insp.regressionSEP('test'), AbsTol=1e-15);
            testCase.verifyEqual(insp.SEPVal, insp.regressionSEP('val'), AbsTol=1e-15);
            testCase.verifyEqual(insp.SyxTrain, insp.regressionSyx('train'), AbsTol=1e-15);
            testCase.verifyEqual(insp.SyxTest, insp.regressionSyx('test'), AbsTol=1e-15);
            testCase.verifyEqual(insp.SyxVal, insp.regressionSyx('val'), AbsTol=1e-15);
            testCase.verifyEqual(insp.SlopeTrain, insp.regressionSlope('train'), AbsTol=1e-15);
            testCase.verifyEqual(insp.SlopeTest, insp.regressionSlope('test'), AbsTol=1e-15);
            testCase.verifyEqual(insp.SlopeVal, insp.regressionSlope('val'), AbsTol=1e-15);

            regSum = insp.regressionSummary();
            testCase.verifyEqual(regSum.Train.SEP, insp.SEPTrain, AbsTol=1e-15);
            testCase.verifyEqual(regSum.Train.Syx, insp.SyxTrain, AbsTol=1e-15);
            testCase.verifyEqual(regSum.Train.Slope, insp.SlopeTrain, AbsTol=1e-15);
            testCase.verifyTrue(isfinite(regSum.Train.Intercept));
            testCase.verifyEqual(regSum.Metrics.SEP.test, insp.SEPTest, AbsTol=1e-15);
            testCase.verifyEqual(regSum.Metrics.Syx.val, insp.SyxVal, AbsTol=1e-15);
            testCase.verifyEqual(regSum.Metrics.Slope.train, insp.SlopeTrain, AbsTol=1e-15);

            fullSum = insp.summary();
            testCase.verifyEqual(fullSum.Test.Syx, insp.SyxTest, AbsTol=1e-15);

            regStats = insp.getRegressionStats('test');
            testCase.verifyEqual(regStats.SEP, insp.SEPTest, AbsTol=1e-15);
            testCase.verifyEqual(regStats.Syx, insp.SyxTest, AbsTol=1e-15);
            testCase.verifyEqual(regStats.Slope, insp.SlopeTest, AbsTol=1e-15);
            testCase.verifyTrue(isfinite(regStats.Intercept));

            % PredictedVsActualPlot
            yPredTe = model.predict(Xte);
            pva = patworks.plotting.PredictedVsActualPlot(yte, yPredTe, Label="Test");
            pvaData = pva.getData();
            testCase.verifyEqual(pvaData.SEP, insp.SEPTest, AbsTol=1e-15);
            testCase.verifyEqual(pvaData.Syx, insp.SyxTest, AbsTol=1e-15);
            testCase.verifyEqual(pvaData.Slope, insp.SlopeTest, AbsTol=1e-15);
            testCase.verifyTrue(isfinite(pvaData.Intercept));
            [fig, ax] = pva.show(Visible="off");
            testCase.addTeardown(@() close(fig));
            boxObj = findobj(ax, 'Tag', 'PATworksMetricsBox');
            boxText = join(string(boxObj.String), " ");
            testCase.verifyTrue(contains(boxText, "SEP ="));
            testCase.verifyTrue(contains(boxText, "Syx ="));
            testCase.verifyTrue(contains(boxText, "Slope ="));

            % summarizeWorkflow
            wf = patworks.inspector.summarizeWorkflow(model, Xtr, ytr, XTest=Xte, YTest=yte);
            testCase.verifyEqual(wf.Performance.Calibration.SEP, insp.SEPTrain, AbsTol=1e-15);
            testCase.verifyEqual(wf.Performance.Calibration.Syx, insp.SyxTrain, AbsTol=1e-15);
            testCase.verifyEqual(wf.Performance.Calibration.Slope, insp.SlopeTrain, AbsTol=1e-15);
            testCase.verifyTrue(isfinite(wf.Performance.Calibration.Intercept));
            testCase.verifyEqual(wf.Performance.ExternalTest.SEP, insp.SEPTest, AbsTol=1e-15);
            testCase.verifyEqual(wf.Performance.ExternalTest.Syx, insp.SyxTest, AbsTol=1e-15);
            testCase.verifyEqual(wf.Performance.ExternalTest.Slope, insp.SlopeTest, AbsTol=1e-15);

            % writeModelReport
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            outDir = fullfile(folder, 'model_report');
            rep = patworks.validation.writeModelReport(model, Xtr, ytr, ...
                XTest=Xte, YTest=yte, OutputFolder=outDir);
            repJson = jsondecode(fileread(rep.SummaryFile));
            testCase.verifyEqual(repJson.Splits.test.SEP, insp.SEPTest, AbsTol=1e-12);
            testCase.verifyEqual(repJson.Splits.test.Syx, insp.SyxTest, AbsTol=1e-12);
            testCase.verifyEqual(repJson.Splits.test.Slope, insp.SlopeTest, AbsTol=1e-12);
            testCase.verifyTrue(isfinite(repJson.Splits.test.Intercept));
            repHtml = fileread(rep.HTMLFile);
            testCase.verifySubstring(repHtml, '<th>SEP</th>');
            testCase.verifySubstring(repHtml, '<th>Syx</th>');
            testCase.verifySubstring(repHtml, '<th>Slope</th>');
            testCase.verifySubstring(repHtml, '<th>Intercept</th>');
        end
    end
end

function verifyMetricsStruct(testCase, m, yTrue, yPred)
    testCase.verifyTrue(isstruct(m));
    expectedFields = {'RMSE','MAE','Bias','SEP','Syx','R2','Slope','Intercept','NumSamples'};
    for k = 1:numel(expectedFields)
        testCase.verifyTrue(isfield(m, expectedFields{k}), ...
            sprintf('Missing field %s in diagnostics.Metrics.', expectedFields{k}));
    end
    [~, sepDet] = patworks.metrics.sep(yTrue, yPred, VectorAsSamples=false);
    [~, syxDet] = patworks.metrics.syx(yTrue, yPred, VectorAsSamples=false);
    [~, slopeDet] = patworks.metrics.slope(yTrue, yPred, VectorAsSamples=false);
    testCase.verifyEqual(m.SEP, sepDet.PerOutput, AbsTol=1e-13);
    testCase.verifyEqual(m.Syx, syxDet.PerOutput, AbsTol=1e-13);
    testCase.verifyEqual(m.Slope, slopeDet.PerOutput, AbsTol=1e-13);
end
