classdef NestedPipelineTest < matlab.unittest.TestCase
    %NestedPipelineTest - A model whose last pipeline step is itself a pipeline
    %   Pipeline({SNV, Pipeline({SavGol, PLS})}) is the model
    %   Pipeline({SNV, SavGol, PLS}): the diagnostics, plots, inspectors and
    %   reports of the two must hold the same numbers and texts. The windows
    %   are compared in AppDiagnosticsTest, AppExploreTest, AppValidationTest
    %   and AppWorkbenchTest.

    properties
        Data
        Calibration
        Flat
        Nested
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.Data = spectra(50, 80);
            testCase.Calibration = testCase.Data.role("calibration");
            [testCase.Flat, testCase.Nested] = fittedPair(testCase.Calibration, ...
                patworks.regression.PLS(NumComponents=3));
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        function lastPipelineIsReplacedByItsSteps(testCase)
            [model, estimator, prefix] = patworks.internal.unnestModel(testCase.Nested);
            testCase.verifyEqual(stepClasses(model), stepClasses(testCase.Flat));
            testCase.verifyTrue(model.IsFitted);
            testCase.verifyClass(estimator, 'patworks.regression.PLS');
            testCase.verifyNumElements(prefix, 2);
            testCase.verifyEqual(predict(model, testCase.Data), predict(testCase.Nested, testCase.Data), AbsTol=1e-12);
            testCase.verifyEqual(predict(model, testCase.Data), predict(testCase.Flat, testCase.Data), AbsTol=1e-12);

            % Two levels, not fitted.
            deep = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.Pipeline({savGol(), ...
                patworks.Pipeline({patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=2)})})});
            [model, ~, prefix] = patworks.internal.unnestModel(deep);
            testCase.verifyNumElements(model.Steps, 4);
            testCase.verifyNumElements(prefix, 3);
            testCase.verifyFalse(model.IsFitted);

            % A flat model stays as it is, and a recipe before the model stays one step.
            model = patworks.internal.unnestModel(testCase.Flat);
            testCase.verifyTrue(isequaln(model, testCase.Flat));
            recipe = patworks.Pipeline({patworks.preprocessing.SNV(), savGol()});
            [model, ~, prefix] = patworks.internal.unnestModel(patworks.Pipeline({recipe, ...
                patworks.regression.PLS(NumComponents=2)}));
            testCase.verifyNumElements(model.Steps, 2);
            testCase.verifyClass(prefix{1}, 'patworks.Pipeline');

            % A model that is not a Pipeline.
            pls = patworks.regression.PLS(NumComponents=2);
            [model, estimator, prefix] = patworks.internal.unnestModel(pls);
            testCase.verifyTrue(isequaln(model, pls));
            testCase.verifyTrue(isequaln(estimator, pls));
            testCase.verifyEmpty(prefix);
        end

        function diagnosticsHoldTheSameNumbers(testCase)
            d = testCase.Data;
            meta = struct('XAxis', d.Axis);
            [flatTable, flatLimits] = patworks.diagnostics.sampleDiagnostics(testCase.Flat, d, NJobs=1);
            [nestedTable, nestedLimits] = patworks.diagnostics.sampleDiagnostics(testCase.Nested, d, NJobs=1);
            testCase.verifyTrue(isequaln(nestedTable, flatTable));
            testCase.verifyTrue(isequaln(nestedLimits, flatLimits));

            for detector = {@patworks.outliers.HotellingT2, @patworks.outliers.QResiduals}
                make = detector{1};
                flat = fit(make(testCase.Flat), testCase.Calibration.X, Metadata=meta);
                nested = fit(make(testCase.Nested), testCase.Calibration.X, Metadata=meta);
                testCase.verifyEqual(nested.Limit, flat.Limit, 'AbsTol', 1e-12, func2str(make));
                testCase.verifyEqual(predictResiduals(nested, d.X, Metadata=meta), ...
                    predictResiduals(flat, d.X, Metadata=meta), 'AbsTol', 1e-12, func2str(make));
            end

            flat = patworks.diagnostics.modelContributions(testCase.Flat, d.X, Metadata=meta);
            nested = patworks.diagnostics.modelContributions(testCase.Nested, d.X, Metadata=meta);
            testCase.verifyEqual(nested.QAmplitude, flat.QAmplitude, AbsTol=1e-12);
            testCase.verifyEqual(nested.T2Amplitude, flat.T2Amplitude, AbsTol=1e-12);

            flat = patworks.diagnostics.plsInnerRelations(testCase.Flat, d.X, d.Y, Metadata=meta);
            nested = patworks.diagnostics.plsInnerRelations(testCase.Nested, d.X, d.Y, Metadata=meta);
            testCase.verifyEqual(nested.XScores, flat.XScores, AbsTol=1e-12);
            testCase.verifyEqual(nested.YScores, flat.YScores, AbsTol=1e-12);
        end

        function selectorsKeepTheSameVariables(testCase)
            % VIP and selectivity ratio read the final PLS, which saw 80 channels.
            [~, ~, steps] = patworks.internal.unnestModel(testCase.Flat);
            X = testCase.Calibration.X;
            for k = 1:numel(steps)
                X = transform(steps{k}, X);
            end
            [~, other] = fittedPair(testCase.Calibration, patworks.decomposition.PCA(NumComponents=2));
            unfitted = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.Pipeline({savGol(), patworks.regression.PLS(NumComponents=2)})});
            for selector = {@patworks.featureSelection.VIPSelector, @patworks.featureSelection.SRSelector}
                make = selector{1};
                name = func2str(make);
                flat = fit(make(testCase.Flat), X);
                nested = fit(make(testCase.Nested), X);
                testCase.verifyClass(nested.Estimator, 'patworks.regression.PLS');
                testCase.verifyEqual(nested.FeatureScores, flat.FeatureScores, name, 'RelTol', 1e-9);
                testCase.verifyEqual(nested.SupportMask, flat.SupportMask, name);
                testCase.verifyError(@() make(other), 'patworks:featureSelection:InvalidModel', name);
                testCase.verifyError(@() make(unfitted), 'patworks:estimator:NotFitted', name);
            end
        end

        function storedResponsesAreReadForTheFinalModel(testCase)
            % A SpectralData with more responses than the model has: they are
            % left out by diagnostics, and score asks for responses.
            d = testCase.Data;
            two = patworks.SpectralData(d.X, Axis=d.Axis, AxisName=d.AxisName, AxisUnits=d.AxisUnits, ...
                Y=[d.Y, 2 * d.Y + 1]);
            flat = diagnostics(testCase.Flat, two);
            nested = diagnostics(testCase.Nested, two);
            testCase.verifyEmpty(nested.Residuals);
            testCase.verifyEmpty(nested.Metrics);
            testCase.verifyEqual(nested.Scores, flat.Scores, AbsTol=1e-12);
            testCase.verifyEqual(nested.QResiduals, flat.QResiduals, AbsTol=1e-12);
            for model = {testCase.Flat, testCase.Nested}
                testCase.verifyError(@() score(model{1}, two), 'patworks:estimator:MissingResponses');
            end

            % Responses that match the model are used.
            flat = diagnostics(testCase.Flat, d);
            nested = diagnostics(testCase.Nested, d);
            testCase.verifyNotEmpty(nested.Residuals);
            testCase.verifyEqual(nested.Residuals, flat.Residuals, AbsTol=1e-12);
            testCase.verifyEqual(score(testCase.Nested, d), score(testCase.Flat, d), AbsTol=1e-12);
        end

        function plotsShowTheSameModel(testCase)
            d = testCase.Data;
            cal = testCase.Calibration;
            draw = {@(m) patworks.plot.scores(m, d, Visible="off"), ...
                @(m) patworks.plot.loadings(m, d, Visible="off"), ...
                @(m) patworks.plot.loadingsHeatmap(m, d, Visible="off"), ...
                @(m) patworks.plot.coefficients(m, d, Visible="off"), ...
                @(m) patworks.plot.importance(m, cal, Visible="off"), ...
                @(m) patworks.plot.importance(m, cal, Method="sr", Visible="off"), ...
                @(m) patworks.plot.biplot(m, d, Visible="off"), ...
                @(m) patworks.plot.correlationLoadings(m, cal, Visible="off"), ...
                @(m) patworks.plot.scree(m, Visible="off"), ...
                @(m) patworks.plot.outlierMap(m, d, Calibration=cal, Visible="off"), ...
                @(m) patworks.plot.distances(m, d, Statistic="q", Calibration=cal, Visible="off"), ...
                @(m) patworks.plot.contributions(m, d, Row=7, Calibration=cal, Visible="off"), ...
                @(m) patworks.plot.innerRelation(m, cal, Visible="off")};
            for k = 1:numel(draw)
                testCase.verifySamePlot(draw{k}(testCase.Nested), draw{k}(testCase.Flat), func2str(draw{k}));
            end
        end

        function preprocessingPlotShowsEveryStage(testCase)
            draw = @(m) patworks.plot.preprocessing(m, testCase.Calibration, Visible="off");
            flat = draw(testCase.Flat);
            nested = draw(testCase.Nested);
            testCase.assertNumElements(flat, 3);
            testCase.assertNumElements(nested, 3);
            for k = 1:3
                testCase.verifySamePlot(nested(k), flat(k), "stage " + (k - 1));
                % One line per spectrum: the plot's Data table does not hold the spectra.
                testCase.assertNumElements(nested(k).Graphics.Lines, testCase.Calibration.NumSamples);
                testCase.verifyEqual(vertcat(nested(k).Graphics.Lines.YData), ...
                    vertcat(flat(k).Graphics.Lines.YData), AbsTol=1e-12);
            end
            % A recipe that ends in a recipe has no model: every stage is drawn.
            recipe = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.Pipeline({savGol(), patworks.preprocessing.MeanCenter()})}), testCase.Calibration);
            stages = draw(recipe);
            testCase.assertNumElements(stages, 4);
            prepared = transform(recipe, testCase.Calibration.X, Metadata=struct('XAxis', testCase.Data.Axis));
            testCase.verifyEqual(stages(4).Graphics.Lines(1).YData, prepared(1, :), AbsTol=1e-12);
        end

        function embeddingRegionsAndErrorCurveShowTheSameModel(testCase)
            cal = testCase.Calibration;
            [flat, nested] = fittedPair(cal, patworks.decomposition.UMAP(NumNeighbors=5, ...
                MaxIterations=20, Seed=3, NJobs=1));
            draw = @(m) patworks.plot.embedding(m, cal, Visible="off");
            h = draw(nested);
            testCase.verifyTrue(h.Info.IsTraining);
            testCase.verifySamePlot(h, draw(flat), "embedding");

            % The kept range is in the nested part.
            range = patworks.preprocessing.RangeSelector(Start=1200, End=1800);
            pls = patworks.regression.PLS(NumComponents=2);
            snv = patworks.preprocessing.SNV();
            flat = fit(patworks.Pipeline({snv, range, pls}), cal);
            nested = fit(patworks.Pipeline({snv, patworks.Pipeline({range, pls})}), cal);
            draw = @(m) patworks.plot.regions(m, cal, Visible="off");
            h = draw(nested);
            testCase.verifyEqual(h.Info.NumSelected, nnz(cal.Axis >= 1200 & cal.Axis <= 1800));
            testCase.verifySamePlot(h, draw(flat), "regions");

            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            search = patworks.modelSelection.plsPathSearch(@(~) patworks.preprocessing.SNV(), ...
                struct('ID', 1), 1:3, cal.X, cal.Y, Splits=splits, NJobs=1);
            draw = @(s) patworks.plot.cvCurve(s, cal, Visible="off");
            flat = draw(search);
            testCase.verifyFalse(any(isnan(flat.Info.RMSEC)));
            search.BestEstimator = patworks.Pipeline.fromFittedSteps({search.BestEstimator});
            testCase.verifySamePlot(draw(search), flat, "cvCurve");
        end

        function inspectorsShowTheSameModel(testCase)
            cal = testCase.Calibration;
            test = testCase.Data.role("test");
            make = @(m) patworks.inspector.PLSInspector(m, cal.X, cal.Y, XTest=test.X, YTest=test.Y, Axis=cal.Axis);
            flat = make(testCase.Flat);
            nested = make(testCase.Nested);
            testCase.verifyTrue(isequaln(summary(nested), summary(flat)));
            testCase.verifyEqual(getXScores(nested, "test"), getXScores(flat, "test"), AbsTol=1e-12);

            make = @(m) patworks.inspector.PreprocessingInspector(m, cal.X, cal.Y, Axis=cal.Axis);
            flat = make(testCase.Flat);
            nested = testCase.verifyWarningFree(@() make(testCase.Nested), 'No step is opaque.');
            testCase.verifyTrue(isequaln(nested.getStepData(), flat.getStepData()));
            testCase.verifyTrue(isequaln(summary(nested), summary(flat)));
        end

        function reportHoldsTheSameSettingsAndStages(testCase)
            settings = @(m) patworks.report.internal.modelSettings(m);
            testCase.verifyTrue(isequaln(settings(testCase.Nested), settings(testCase.Flat)));

            make = @(m) patworks.report.calibration(m, testCase.Calibration, [], ...
                Sections="preprocessing", Resolution=50);
            flat = figureData(make(testCase.Flat));
            nested = figureData(make(testCase.Nested));
            testCase.verifyNumElements(flat, 3);
            testCase.verifyTrue(isequaln(nested, flat));
        end
    end

    methods
        function verifySamePlot(testCase, actual, expected, name)
            % The same evidence table and the same texts on every axes.
            testCase.verifyTrue(isequaln(actual.Data, expected.Data), name);
            testCase.verifyEqual(plotTexts(actual), plotTexts(expected), name);
        end
    end
end

function step = savGol()
    step = patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1);
end

function [flat, nested] = fittedPair(cal, model)
    % The same steps as one pipeline and with the last two in a pipeline of their own.
    snv = patworks.preprocessing.SNV();
    flat = fit(patworks.Pipeline({snv, savGol(), model}), cal);
    nested = fit(patworks.Pipeline({snv, patworks.Pipeline({savGol(), model})}), cal);
end

function classes = stepClasses(model)
    classes = string(cellfun(@class, model.Steps, 'UniformOutput', false));
end

function texts = plotTexts(h)
    % Title, subtitle and axis labels of every axes of a plot.
    texts = strings(0, 1);
    for k = 1:numel(h.Axes)
        ax = h.Axes(k);
        for part = {ax.Title, ax.Subtitle, ax.XLabel, ax.YLabel}
            texts = [texts; reshape(string(part{1}.String), [], 1)]; %#ok<AGROW>
        end
    end
end

function tables = figureData(report)
    % The evidence table of every figure of a report, in order.
    tables = {};
    for s = 1:numel(report.Sections)
        for b = 1:numel(report.Sections(s).Blocks)
            block = report.Sections(s).Blocks{b};
            if block.Kind == "figure"
                tables{end+1} = block.Data; %#ok<AGROW>
            end
        end
    end
end

function d = spectra(count, width)
    % Overlapping bands with scatter, offset and noise (seeded); every fifth row a test row.
    stream = RandStream('mt19937ar', 'Seed', 31);
    axisValues = linspace(1000, 2500, width);
    centres = [1150; 1450; 1700; 1940; 2200];
    pure = exp(-((axisValues - centres) / 60) .^ 2);
    amounts = 0.2 + rand(stream, count, numel(centres));
    X = (1 + 0.15 * randn(stream, count, 1)) .* (amounts * pure) + ...
        0.1 * randn(stream, count, 1) + 0.002 * randn(stream, count, width);
    roles = repmat("calibration", count, 1);
    roles(5:5:end) = "test";
    d = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
        Y=amounts(:, 2), ResponseNames="API", Samples=table(roles, 'VariableNames', {'Role'}), Name="nested");
end
