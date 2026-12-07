classdef PipelineScreeningTest < matlab.unittest.TestCase
    %PipelineScreeningTest - Verify combinatorial pipeline screening, ratio plot, and inspector

    properties (Access = private)
        WorktreeRoot
    end

    methods (TestClassSetup)
        function setupPath(testCase)
            testCase.WorktreeRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.WorktreeRoot));
        end
    end

    methods (TestMethodSetup)
        function hideFigures(testCase)
            oldVis = get(groot, 'DefaultFigureVisible');
            oldFigs = findall(groot, 'Type', 'figure');
            oldStream = RandStream.getGlobalStream();
            oldState = oldStream.State;
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() restoreGraphicsAndRng(oldVis, oldFigs, oldStream, oldState));
        end
    end

    methods (Test)
        function stepGridPrunesInvalidSavGolCombosAndSupportsFilter(testCase)
            steps = patworks.modelSelection.stepGrid( ...
                @patworks.preprocessing.SavGol, ...
                Window=1:2:9, PolyOrder=1:3, Derivative=0:3);

            testCase.verifyClass(steps, 'cell');
            % Valid odd windows in 1:2:9 are [3, 5, 7, 9]:
            % W=3: P in {1,2} -> P=1: D in {0,1} (2); P=2: D in {0,1,2} (3) => 5,
            %      minus (P=2,D=1), identical to (P=1,D=1) => 4
            % W=5,7,9: P in {1,2,3} -> D<=P gives (2 + 3 + 4) = 9 each, minus
            %      (2,1) = (1,1), (3,0) = (2,0) and (3,2) = (2,2) => 3*6 = 18
            % Total distinct non-degenerate SavGol transformers = 22
            testCase.verifyEqual(numel(steps), 22);
            for k = 1:numel(steps)
                s = steps{k};
                testCase.verifyClass(s, 'patworks.preprocessing.SavGol');
                testCase.verifyGreaterThanOrEqual(s.Window, 3);
                testCase.verifyLessThan(s.PolyOrder, s.Window);
                testCase.verifyLessThanOrEqual(s.Derivative, s.PolyOrder);
            end

            filtered = patworks.modelSelection.stepGrid( ...
                @patworks.preprocessing.SavGol, ...
                Window=[5, 7], PolyOrder=[2, 3], Derivative=[1, 2], ...
                Filter=@(p) p.Window > 5);
            testCase.verifyEqual(numel(filtered), 3);   % (P=3,D=2) duplicates (P=2,D=2)
            testCase.verifyTrue(all(cellfun(@(s) s.Window == 7, filtered)));
        end

        function stepGridDropsOnlyIdenticalSavGolFilters(testCase)
            % Degrees P and P+1 give the same filter when P - D is even.
            X = cumsum(randn(RandStream('mt19937ar', 'Seed', 3), 6, 40), 2);
            for d = 0:2
                lowerOrder = max(d, 1) + mod(max(d, 1) - d, 2);   % smallest P >= max(d,1) with P - d even
                pair = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
                    Window=9, PolyOrder=[lowerOrder, lowerOrder + 1], Derivative=d);
                testCase.verifyEqual(numel(pair), 1);
                testCase.verifyEqual(pair{1}.PolyOrder, lowerOrder);
                twin = patworks.preprocessing.SavGol(Window=9, PolyOrder=lowerOrder + 1, Derivative=d);
                testCase.verifyEqual(transform(fit(twin, X), X), transform(fit(pair{1}, X), X), ...
                    AbsTol=1e-10 * max(abs(X), [], 'all'));
            end
            % Odd P - D: different filters, both kept.
            kept = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
                Window=9, PolyOrder=[2, 3], Derivative=1);
            testCase.verifyEqual(numel(kept), 2);
            % The higher degree alone is kept (no twin in the grid).
            alone = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
                Window=9, PolyOrder=3, Derivative=2);
            testCase.verifyEqual(numel(alone), 1);
            % "interp" padding fits the ends separately: both kept.
            interp = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
                Window=9, PolyOrder=[2, 3], Derivative=2, PaddingMode="interp");
            testCase.verifyEqual(numel(interp), 2);
        end

        function intervalStepsProducesValidIndexSelectorsAcrossWidths(testCase)
            axis = linspace(1000, 1190, 20);
            steps = patworks.modelSelection.intervalSteps(20, ...
                Width=[5, 10], Step=[5, 10], Metadata=struct('XAxis', axis));
            testCase.verifyEqual(numel(steps), 6); % 4 windows of width 5 + 2 windows of width 10
            testCase.verifyTrue(all(cellfun(@(s) isa(s, 'patworks.preprocessing.IndexSelector'), steps)));
        end

        function screenPLSMatchesExactPipelineFitAndCrossValidate(testCase)
            [X, y, splits, axis] = syntheticSpectra(48, 40, 101);
            stages = { ...
                {[], patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1)}, ...
                {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()}, ...
                {[], patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()}, ...
                {[], ...
                 patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=0.9, ...
                     ModelFactory=@() patworks.regression.PLS(NumComponents=3)), ...
                 patworks.featureSelection.FoldPLSSelector(Method="sr", TopK=18, ...
                     ModelFactory=@() patworks.regression.PLS(NumComponents=3))} ...
            };
            components = 2:4;

            res = patworks.modelSelection.screenPLS(stages, components, X, y, ...
                Splits=splits, Metadata=struct('XAxis', axis), NJobs=1);

            % 2 * 3 * 3 * 3 = 54 pipelines * 3 LV counts = 162 models
            testCase.verifyEqual(height(res.Models), 162);
            testCase.verifyEqual(res.NumPipelines, 54);

            % Spot-check 6 diverse models (including [], SNV, MSC, StandardScaler, VIP, SR)
            % against independent patworks.Pipeline + crossValidate!
            checkIDs = [1, 17, 42, 88, 125, 162];
            for id = checkIDs
                row = res.Models(res.Models.ModelID == id, :);
                pipe = patworks.modelSelection.reconstructScreenedPipeline(res, id);
                testCase.verifyFalse(pipe.IsFitted);

                fittedCal = pipe.fit(X, y, Metadata=struct('XAxis', axis));
                predCal = fittedCal.predict(X, Metadata=struct('XAxis', axis));
                expectedRMSEC = patworks.metrics.rmse(y, predCal);

                cv = patworks.modelSelection.crossValidate(pipe, X, y, ...
                    Splits=splits, Scoring="rmse", Aggregation="pooled", ...
                    Metadata=struct('XAxis', axis), NJobs=1);
                expectedRMSECV = cv.PooledScore;
                expectedRatio = expectedRMSECV / expectedRMSEC;

                testCase.verifyEqual(row.RMSEC, expectedRMSEC, RelTol=1e-12, AbsTol=1e-12);
                testCase.verifyEqual(row.RMSECV, expectedRMSECV, RelTol=1e-12, AbsTol=1e-12);
                testCase.verifyEqual(row.Ratio, expectedRatio, RelTol=1e-12, AbsTol=1e-12);
                testCase.verifyEqual(row.SEPCV, patworks.metrics.sep(y, cv.OutOfFoldPredictions), RelTol=1e-12, AbsTol=1e-12);
                testCase.verifyEqual(row.SyxCV, patworks.metrics.syx(y, cv.OutOfFoldPredictions), RelTol=1e-12, AbsTol=1e-12);
                testCase.verifyEqual(row.SlopeCV, patworks.metrics.slope(y, cv.OutOfFoldPredictions), RelTol=1e-12, AbsTol=1e-12);
            end
        end

        function acceptsArbitraryPATworksTransformersInAnyOrder(testCase)
            [X, y, splits] = syntheticSpectra(36, 30, 202);
            % Arbitrary non-standard combination: WhittakerFilter / AsLS + PQN / VSN +
            % EPO / OSC + ParetoScaler + SPASelector / Interval IndexSelector
            clutter = randn(RandStream('mt19937ar', 'Seed', 9), 6, 30);
            stages = { ...
                {patworks.preprocessing.WhittakerFilter(Lambda=1e2), ...
                 patworks.preprocessing.AsLS(Lambda=1e3, MaxIterations=10, NJobs=1)}, ...
                {[], patworks.preprocessing.PQN(), ...
                 patworks.preprocessing.VSN(NumIterations=10, Seed=5, NJobs=1)}, ...
                {[], patworks.preprocessing.EPO(NumComponents=1), ...
                 patworks.preprocessing.OSC(NumComponents=1)}, ...
                {patworks.preprocessing.ParetoScaler()}, ...
                [{[]}, patworks.modelSelection.intervalSteps(30, Width=15, Step=15), ...
                 {patworks.featureSelection.SPASelector(NumVariables=10)}] ...
            };

            meta = struct('XExternal', clutter);
            res = patworks.modelSelection.screenPLS(stages, [2, 3], X, y, ...
                Splits=splits, Metadata=meta, NJobs=1);

            % 2 * 3 * 3 * 1 * 4 = 72 pipelines * 2 LVs = 144 models
            testCase.verifyEqual(height(res.Models), 144);
            testCase.verifyTrue(all(res.Models.Status == "passed"));
            testCase.verifyTrue(any(res.Models.IsPareto));

            bestPipe = patworks.modelSelection.reconstructScreenedPipeline(res, res.BestModelID);
            fitted = bestPipe.fit(X, y, Metadata=meta);
            preds = fitted.predict(X, Metadata=meta);
            testCase.verifySize(preds, [36, 1]);
        end

        function enforcesGroupSplitIntegrityAndRandomModeDeterminism(testCase)
            [X, y] = syntheticSpectra(40, 25, 303);
            groups = repelem((1:10).', 4, 1);
            leakySplits = patworks.modelSelection.makeSplits(40, Method="venetian", NumFolds=4);
            stages = {{[], patworks.preprocessing.SNV()}, {patworks.preprocessing.MeanCenter()}};

            testCase.verifyError(@() patworks.modelSelection.screenPLS( ...
                stages, 2:3, X, y, Splits=leakySplits, Groups=groups, NJobs=1), ...
                'patworks:modelSelection:GroupLeakage');

            groupSplits = patworks.modelSelection.makeSplits(40, Method="venetian", NumFolds=5, Groups=groups);
            sg = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
                Window=5:2:13, PolyOrder=2, Derivative=0:2);
            bigStages = {[{[]}, sg], {[], patworks.preprocessing.SNV()}, {patworks.preprocessing.MeanCenter()}};

            caller = RandStream.getGlobalStream();
            beforeState = caller.State;
            r1 = patworks.modelSelection.screenPLS(bigStages, 2:4, X, y, ...
                Splits=groupSplits, Groups=groups, Mode="random", MaxPipelines=8, Seed=77, NJobs=1);
            r2 = patworks.modelSelection.screenPLS(bigStages, 2:4, X, y, ...
                Splits=groupSplits, Groups=groups, Mode="random", MaxPipelines=8, Seed=77, NJobs=1);

            testCase.verifyEqual(caller.State, beforeState);
            testCase.verifyEqual(r1.NumPipelines, 8);
            testCase.verifyEqual(height(r1.Models), 24);
            testCase.verifyEqual(r1.Models.Recipe, r2.Models.Recipe);
            testCase.verifyEqual(r1.Models.RMSECV, r2.Models.RMSECV, AbsTol=0);
        end

        function ratioPlotAndScreeningInspectorFollowR2026bVisualContract(testCase)
            [X, y, splits, axis] = syntheticSpectra(45, 36, 404);
            stages = { ...
                [{[]}, patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
                    Window=[7, 11], PolyOrder=2, Derivative=[1, 2])], ...
                {[], patworks.preprocessing.SNV()}, ...
                {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()}, ...
                [{[]}, patworks.modelSelection.intervalSteps(36, Width=18, Step=18), ...
                 {patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1.0, ...
                     ModelFactory=@() patworks.regression.PLS(NumComponents=3))}] ...
            };
            res = patworks.modelSelection.screenPLS(stages, 2:5, X, y, ...
                Splits=splits, Metadata=struct('XAxis', axis), TopK=10, MaxRatio=1.30, NJobs=1);

            % 1. Continuous Viridis ratio plot
            pCont = patworks.plotting.ScreeningRatioPlot(res, ColorBy="components");
            data = pCont.getData();
            testCase.verifyEqual(numel(data.RMSECV), height(res.Models));
            testCase.verifyTrue(any(data.IsPareto));
            [fig1, ax1] = pCont.show(Visible="off");
            testCase.verifyEqual(string(fig1.Theme.BaseColorStyle), "light");
            testCase.verifyEqual(string(ax1.FontName), "Helvetica");
            testCase.verifyNotEmpty(findall(ax1, 'Tag', 'PATworksMetricsBox'));

            % 2. Categorical tab10 ratio plot
            pCat = patworks.plotting.ScreeningRatioPlot(res, ColorBy="selection");
            [fig2, ~] = pCat.show(Visible="off");
            lgd = findall(fig2, 'Type', 'Legend');
            testCase.verifyNotEmpty(lgd);

            % 3. Interactive multi-panel ScreeningInspector
            inspector = patworks.inspector.ScreeningInspector(res, X, y, Axis=axis);
            cln = onCleanup(@() inspector.closeFigures());
            fig3 = inspector.inspect(Visible="off");
            testCase.verifyEqual(string(fig3.Theme.BaseColorStyle), "light");

            info = inspector.summary();
            testCase.verifyEqual(info.TotalModels, height(res.Models));
            testCase.verifyGreaterThanOrEqual(info.EliteCount, 1);

            % Select another model dynamically and materialize fitted Pipeline + PLSInspector
            altID = res.ElitePool.ModelID(min(2, numel(res.ElitePool.ModelID)));
            inspector.selectModel(altID);
            testCase.verifyEqual(inspector.SelectedModelID, altID);

            fittedPipe = inspector.fitModel(altID);
            testCase.verifyTrue(fittedPipe.IsFitted);
            plsInsp = inspector.createPLSInspector(altID);
            testCase.verifyClass(plsInsp, 'patworks.inspector.PLSInspector');
        end

        function demoPipelineScreeningProvesStandaloneParityAndParsimony(testCase)
            addpath(fullfile(testCase.WorktreeRoot, 'examples'));
            testCase.addTeardown(@() rmpath(fullfile(testCase.WorktreeRoot, 'examples')));

            result = demoPipelineScreening(Visible="off", PauseBetweenSteps=false, NJobs=1);
            testCase.addTeardown(@() result.Inspector.closeFigures());

            testCase.verifyEqual(result.Status, "passed");
            testCase.verifyGreaterThanOrEqual(result.Metrics.SweetSpotCount, 1);
            testCase.verifyLessThanOrEqual(result.Metrics.OverfitRatio, 1.25);
            testCase.verifyLessThanOrEqual(result.Metrics.RMSECParityDelta, 1e-13);
            testCase.verifyLessThanOrEqual(result.Metrics.RMSECVParityDelta, 1e-13);
            testCase.verifyTrue(result.ReconstructedPipeline.IsFitted);
            testCase.verifyTrue(isfinite(result.Metrics.ExternalRMSEP));
        end
    end
end

function [X, y, splits, axis] = syntheticSpectra(nSamples, nFeatures, seed)
    stream = RandStream('mt19937ar', 'Seed', seed);
    axis = linspace(1100, 1900, nFeatures);
    p1 = exp(-((axis - 1320) / 45).^2);
    p2 = exp(-((axis - 1580) / 55).^2);
    p3 = exp(-((axis - 1740) / 40).^2);
    c1 = linspace(0.5, 3.0, nSamples).' + 0.1 * randn(stream, nSamples, 1);
    c2 = 1.5 + 0.6 * sin((1:nSamples).' / 4);
    c3 = 0.8 + 0.4 * cos((1:nSamples).' / 5);
    gain = 0.85 + 0.30 * rand(stream, nSamples, 1);
    drift = 0.12 * rand(stream, nSamples, 1) .* ((axis - 1100) / 800).^2;
    X = abs(gain .* (c1 * p1 + c2 * p2 + c3 * p3) + drift + 0.005 * randn(stream, nSamples, nFeatures)) + 0.05;
    y = 2.5 * c1 - 0.8 * c2 + 0.03 * randn(stream, nSamples, 1);
    splits = patworks.modelSelection.makeSplits(nSamples, Method="venetian", NumFolds=4);
end

function restoreGraphicsAndRng(oldVis, oldFigs, oldStream, oldState)
    created = setdiff(findall(groot, 'Type', 'figure'), oldFigs);
    if ~isempty(created)
        delete(created);
    end
    set(groot, 'DefaultFigureVisible', oldVis);
    oldStream.State = oldState;
    RandStream.setGlobalStream(oldStream);
end
