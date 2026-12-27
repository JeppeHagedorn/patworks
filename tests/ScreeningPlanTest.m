classdef ScreeningPlanTest < matlab.unittest.TestCase
    %ScreeningPlanTest - Named stages, screening plans, the Choose rule and fold-local interval selection

    methods (TestClassSetup)
        function setupPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (TestMethodSetup)
        function isolate(testCase)
            oldVis = get(groot, 'DefaultFigureVisible');
            oldFigs = findall(groot, 'Type', 'figure');
            oldStream = RandStream.getGlobalStream();
            oldState = oldStream.State;
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() restoreSession(oldVis, oldFigs, oldStream, oldState));
        end
    end

    methods (Test)
        % ------------------------------------------------------------ plans
        function namedStagesExpandToALabelledPlan(testCase)
            stages = struct();
            stages.Smoothing = {[], patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
                Window=[7 11], PolyOrder=2, Derivative=1)};
            stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
            plan = patworks.modelSelection.screeningPlan(stages);

            testCase.verifyEqual(height(plan), 9);
            testCase.verifyEqual(string(plan.Properties.VariableNames), ...
                ["Smoothing", "Scatter", "Recipe", "Steps"]);
            testCase.verifyClass(plan.Scatter, 'categorical');
            testCase.verifyEqual(string(categories(plan.Scatter)).', ["None", "SNV", "MSC"]);
            % Grid order: the first stage varies fastest.
            testCase.verifyEqual(string(plan.Smoothing(1:3)).', ...
                ["None", "SavGol(W=7,P=2,D=1)", "SavGol(W=11,P=2,D=1)"]);
            testCase.verifyEqual(plan.Recipe(1), "Raw");
            testCase.verifyEqual(plan.Recipe(5), "SavGol(W=7,P=2,D=1) -> SNV");
            row = plan.Steps{6};
            testCase.verifyEqual(string(fieldnames(row)).', ["Smoothing", "Scatter"]);
            testCase.verifyClass(row.Smoothing, 'patworks.preprocessing.SavGol');
            testCase.verifyEqual(row.Smoothing.Window, 11);
            testCase.verifyClass(row.Scatter, 'patworks.preprocessing.SNV');

            % A cell row of stages is named Stage1, Stage2, ...
            cellPlan = patworks.modelSelection.screeningPlan({{[], patworks.preprocessing.SNV()}, ...
                {patworks.preprocessing.MeanCenter()}});
            testCase.verifyEqual(string(cellPlan.Properties.VariableNames(1:2)), ["Stage1", "Stage2"]);
            testCase.verifyEqual(height(cellPlan), 2);
        end

        function excludeLabelsAndDuplicatesShapeThePlan(testCase)
            stages = struct();
            stages.Smoothing = {[], patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1), ...
                patworks.preprocessing.SavGol(Window=9, PolyOrder=2, Derivative=2)};
            stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.SNV()};
            stages.Scaling = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};

            full = patworks.modelSelection.screeningPlan(stages);
            % The repeated SNV is listed once: 3 x 2 x 2.
            testCase.verifyEqual(height(full), 12);

            byLabel = patworks.modelSelection.screeningPlan(stages, ...
                Exclude=@(c) c.Scatter == "None" && c.Scaling == "AutoScale");
            testCase.verifyEqual(height(byLabel), 9);
            testCase.verifyFalse(any(byLabel.Scatter == "None" & byLabel.Scaling == "AutoScale"));

            bySetting = patworks.modelSelection.screeningPlan(stages, ...
                Exclude=@(c, s) ~isempty(s.Smoothing) && s.Smoothing.Derivative == 2);
            testCase.verifyEqual(height(bySetting), 8);
            testCase.verifyFalse(any(contains(bySetting.Recipe, "D=2")));

            named = patworks.modelSelection.screeningPlan(stages, ...
                Labels=struct('Smoothing', ["none", "d1", "d2"]));
            testCase.verifyEqual(string(categories(named.Smoothing)).', ["none", "d1", "d2"]);
            testCase.verifyEqual(named.Recipe(named.Smoothing == "d2" & named.Scatter == "SNV" & ...
                named.Scaling == "MeanCenter"), "d2 -> SNV -> MeanCenter");

            % Different steps with one generated name get a suffix.
            vipA = patworks.featureSelection.FoldPLSSelector(Method="vip", ...
                ModelFactory=@() patworks.regression.PLS(NumComponents=2));
            vipB = patworks.featureSelection.FoldPLSSelector(Method="vip", ...
                ModelFactory=@() patworks.regression.PLS(NumComponents=3));
            suffixed = patworks.modelSelection.screeningPlan({{vipA, vipB}});
            testCase.verifyEqual(string(categories(suffixed.Stage1)).', ["VIP(>1)", "VIP(>1) #2"]);

            % Steps with NaN-valued properties (VSN.ToleranceFitted) are still
            % the same step when listed twice, and a plan of them compiles.
            vsn = patworks.preprocessing.VSN(NumIterations=3, Seed=1);
            twice = patworks.modelSelection.screeningPlan({{vsn, vsn}, {[], vsn}});
            testCase.verifyEqual(height(twice), 2);
            compiled = patworks.modelSelection.internal.compileScreeningTree(twice, struct());
            testCase.verifyEqual(numel(compiled.StageCells{1}), 1);
        end

        function planInputsAreChecked(testCase)
            snv = patworks.preprocessing.SNV();
            testCase.verifyError(@() patworks.modelSelection.screeningPlan(struct('Scatter', {[], snv})), ...
                'patworks:modelSelection:InvalidStages');
            testCase.verifyError(@() patworks.modelSelection.screeningPlan(struct('RMSECV', {{[], snv}})), ...
                'patworks:modelSelection:ReservedStageName');
            testCase.verifyError(@() patworks.modelSelection.screeningPlan(struct('Variables', {{[], snv}})), ...
                'patworks:modelSelection:ReservedStageName');
            testCase.verifyError(@() patworks.modelSelection.screeningPlan({{[], snv}}, ...
                Labels={["a", "b", "c"]}), 'patworks:modelSelection:LabelCount');
            testCase.verifyError(@() patworks.modelSelection.screeningPlan( ...
                {{patworks.preprocessing.SNV(), patworks.preprocessing.MSC()}}, Labels={["a", "a"]}), ...
                'patworks:modelSelection:DuplicateLabel');
            testCase.verifyError(@() patworks.modelSelection.screeningPlan({{[], snv}}, ...
                Exclude=@(c) true), 'patworks:modelSelection:EmptyPlan');
            testCase.verifyError(@() patworks.modelSelection.screeningPlan({{[], snv}}, Exclude=1), ...
                'patworks:modelSelection:InvalidExclude');
            sg = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
                Window=5:2:15, PolyOrder=2, Derivative=0:2);
            testCase.verifyError(@() patworks.modelSelection.screeningPlan({sg, sg}, MaxPipelines=10), ...
                'patworks:modelSelection:MaxPipelinesExceeded');
            fitted = patworks.preprocessing.MSC().fit(rand(RandStream('mt19937ar', 'Seed', 1), 4, 6));
            testCase.verifyError(@() patworks.modelSelection.screeningPlan({{[], fitted}}), ...
                'patworks:modelSelection:FittedTemplate');

            % Random draws are seeded and distinct.
            a = patworks.modelSelection.screeningPlan({sg, sg}, Mode="random", NumPipelines=20, Seed=5);
            b = patworks.modelSelection.screeningPlan({sg, sg}, Mode="random", NumPipelines=20, Seed=5);
            testCase.verifyEqual(height(a), 20);
            testCase.verifyEqual(a.Recipe, b.Recipe);
            testCase.verifyEqual(numel(unique(a.Recipe)), 20);
        end

        % ---------------------------------------------------- screening a plan
        function namedScreenAddsStageColumnsAndMatchesCrossValidate(testCase)
            [X, y, splits, axis] = syntheticSpectra(40, 30, 11);
            meta = struct('XAxis', axis);
            stages = struct();
            stages.Smoothing = {[], patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1)};
            stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
            stages.Scaling = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};
            res = patworks.modelSelection.screenPLS(stages, 1:3, X, y, Splits=splits, ...
                Metadata=meta, NJobs=1);

            testCase.verifyEqual(res.NumPipelines, 12);
            testCase.verifyEqual(res.StageNames, ["Smoothing", "Scatter", "Scaling"]);
            vars = string(res.Models.Properties.VariableNames);
            testCase.verifyEqual(vars(1:6), ["ModelID", "PipelineID", "Smoothing", "Scatter", "Scaling", "Recipe"]);
            testCase.verifyClass(res.Models.Scatter, 'categorical');
            testCase.verifyEqual(height(res.Plan), 12);
            testCase.verifyTrue(strlength(res.Summary) > 0);
            testCase.verifyTrue(contains(res.Summary, "nestedValidate"));

            % Per-stage summaries are plain table operations.
            best = groupsummary(res.Models, "Scatter", "min", "RMSECV");
            testCase.verifyEqual(height(best), 3);
            for k = 1:3
                rows = res.Models.Scatter == best.Scatter(k);
                testCase.verifyEqual(best.min_RMSECV(k), min(res.Models.RMSECV(rows)), AbsTol=0);
            end

            % Each row's stage labels describe the pipeline it rebuilds.
            for id = [1, 8, 20, 36]
                row = res.Models(id, :);
                pipe = patworks.modelSelection.reconstructScreenedPipeline(res, id);
                cv = patworks.modelSelection.crossValidate(pipe, X, y, Splits=splits, ...
                    Scoring="rmse", Aggregation="pooled", Metadata=meta, NJobs=1);
                testCase.verifyEqual(row.RMSECV, cv.PooledScore, RelTol=1e-12, AbsTol=1e-12);
                steps = pipe.Steps(1:end - 1);
                classes = string(cellfun(@class, steps, 'UniformOutput', false));
                testCase.verifyEqual(any(classes == "patworks.preprocessing.SNV"), row.Scatter == "SNV");
                testCase.verifyEqual(any(classes == "patworks.preprocessing.MSC"), row.Scatter == "MSC");
            end
            % The default rebuilds BestModelID.
            testCase.verifyEqual(patworks.modelSelection.reconstructScreenedPipeline(res), ...
                patworks.modelSelection.reconstructScreenedPipeline(res, res.BestModelID));

            % Plots name the stages as the table does.
            h = patworks.plot.searchPath(res, Visible="off");
            testCase.verifyEqual(h.Info.StageNames, ["Smoothing", "Scatter", "Scaling", "Latent variables"]);
            testCase.verifyEqual(h.Data.Option(h.Data.Stage == 2).', ["None", "SNV", "MSC"]);
            s = patworks.plot.screening(res, ColorBy="Scatter", Visible="off");
            testCase.verifyEqual(height(s.Data), nnz(res.Models.Status == "passed"));
            % The card (not the subtitle, which must fit the figure) warns about optimism.
            testCase.verifyTrue(contains(strjoin(string(s.Graphics.Metrics.String), " "), "optimistic"));
            testCase.verifyFalse(contains(strjoin(reshape(string(s.Axes.Subtitle.String), 1, []), " "), "optimistic"));
        end

        function unionOfStepOrdersScreensEachOrderExactly(testCase)
            [X, y, splits, axis] = syntheticSpectra(36, 40, 12);
            meta = struct('XAxis', axis);
            stages = struct();
            stages.Scatter = {patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
            stages.Window = patworks.modelSelection.intervalSteps(40, Width=20);
            first = patworks.modelSelection.screeningPlan(stages, Metadata=meta);
            first.Order = repmat("scatter first", height(first), 1);
            second = patworks.modelSelection.screeningPlan(orderfields(stages, [2 1]), Metadata=meta);
            second.Order = repmat("window first", height(second), 1);
            plan = [first; second];
            testCase.verifyEqual(height(plan), 8);

            res = patworks.modelSelection.screenPLS(plan, 1:2, X, y, Splits=splits, ...
                Metadata=meta, NJobs=1);
            testCase.verifyEqual(res.NumPipelines, 8);
            testCase.verifyTrue(ismember("Order", string(res.Models.Properties.VariableNames)));
            testCase.verifyEqual(res.StageOrder(1, :), [1 2]);
            testCase.verifyEqual(res.StageOrder(end, :), [2 1]);
            orders = groupsummary(res.Models, "Order", "min", "RMSECV");
            testCase.verifyEqual(height(orders), 2);

            for id = [1, 4, 9, 16]
                row = res.Models(id, :);
                pipe = patworks.modelSelection.reconstructScreenedPipeline(res, id);
                isSelector = isa(pipe.Steps{1}, 'patworks.preprocessing.IndexSelector');
                testCase.verifyEqual(isSelector, row.Order == "window first");
                cv = patworks.modelSelection.crossValidate(pipe, X, y, Splits=splits, ...
                    Scoring="rmse", Aggregation="pooled", Metadata=meta, NJobs=1);
                testCase.verifyEqual(row.RMSECV, cv.PooledScore, RelTol=1e-12, AbsTol=1e-12);
            end

            % Edited and sampled plans screen exactly their rows.
            edited = plan(plan.Order == "window first", :);
            sub = patworks.modelSelection.screenPLS(edited, 1:2, X, y, Splits=splits, ...
                Metadata=meta, NJobs=1);
            testCase.verifyEqual(sub.NumPipelines, 4);
            testCase.verifyTrue(all(sub.Models.Order == "window first"));
            drawn = patworks.modelSelection.screenPLS(plan, 1:2, X, y, Splits=splits, ...
                Metadata=meta, Mode="random", NumPipelines=3, Seed=4, NJobs=1);
            testCase.verifyEqual(drawn.NumPipelines, 3);

            % One label must mean one step.
            clash = plan;
            clash.Steps{1}.Scatter = patworks.preprocessing.VectorNormalizer();
            testCase.verifyError(@() patworks.modelSelection.screenPLS(clash, 1:2, X, y, ...
                Splits=splits, NJobs=1), 'patworks:modelSelection:AmbiguousPlanLabel');
            testCase.verifyError(@() patworks.modelSelection.screenPLS(plan, 1:2, X, y, ...
                Splits=splits, Exclude=@(c) false, NJobs=1), 'patworks:modelSelection:PlanOptions');
        end

        function pipelineOptionsAndRowWiseStepsAreHoistedExactly(testCase)
            [X, y, splits] = syntheticSpectra(36, 30, 13);
            bundle = patworks.Pipeline({patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1), ...
                patworks.preprocessing.SNV()});
            [label, kind, stateless] = patworks.modelSelection.internal.describeScreeningStep(bundle);
            testCase.verifyEqual(label, "SavGol(W=7,P=2,D=1)+SNV");
            testCase.verifyEqual(kind, "preprocessing");
            testCase.verifyTrue(stateless);
            [~, ~, custom] = patworks.modelSelection.internal.describeScreeningStep(testSupport.RowWiseSquare());
            testCase.verifyTrue(custom);
            [~, ~, mscStateless] = patworks.modelSelection.internal.describeScreeningStep( ...
                patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MSC()}));
            testCase.verifyFalse(mscStateless);
            % Filters across samples (Dimension=1) depend on other rows:
            % never hoisted. The reweighted Whittaker baselines start every
            % spectrum from unit weights (since 1.0) and are row-wise.
            notRowWise = {patworks.preprocessing.SavGol(Window=5, PolyOrder=2, Dimension=1), ...
                patworks.preprocessing.ModifiedSincFilter(Window=9, Dimension=1)};
            for k = 1:numel(notRowWise)
                [~, ~, rowWise] = patworks.modelSelection.internal.describeScreeningStep(notRowWise{k});
                testCase.verifyFalse(rowWise, class(notRowWise{k}));
            end
            [~, ~, alongSpectrum] = patworks.modelSelection.internal.describeScreeningStep( ...
                patworks.preprocessing.ModifiedSincFilter(Window=9));
            testCase.verifyTrue(alongSpectrum);
            rowWise = {patworks.preprocessing.AsLS(), patworks.preprocessing.ArPLS(), ...
                patworks.preprocessing.AirPLS()};
            for k = 1:numel(rowWise)
                [~, ~, hoisted] = patworks.modelSelection.internal.describeScreeningStep(rowWise{k});
                testCase.verifyTrue(hoisted, class(rowWise{k}));
            end

            stages = {{[], bundle, testSupport.RowWiseSquare()}, ...
                {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()}};
            res = patworks.modelSelection.screenPLS(stages, 1:3, X, y, Splits=splits, NJobs=1);
            testCase.verifyEqual(res.NumPipelines, 6);
            testCase.verifyTrue(all(res.Models.Status == "passed"));
            for id = 1:3:height(res.Models)
                pipe = patworks.modelSelection.reconstructScreenedPipeline(res, id);
                cv = patworks.modelSelection.crossValidate(pipe, X, y, Splits=splits, ...
                    Scoring="rmse", Aggregation="pooled", NJobs=1);
                testCase.verifyEqual(res.Models.RMSECV(id), cv.PooledScore, RelTol=1e-12, AbsTol=1e-12);
            end
        end

        % ------------------------------------------------- choosing a model
        function chooseRuleAndOneStandardErrorTolerance(testCase)
            [X, y, splits] = syntheticSpectra(40, 30, 14);
            stages = struct();
            stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
            fewest = patworks.modelSelection.screenPLS(stages, 1:6, X, y, Splits=splits, ...
                RMSECVTolerance=0.5, MaxRatio=10, NJobs=1);
            lowest = patworks.modelSelection.screenPLS(stages, 1:6, X, y, Splits=splits, ...
                RMSECVTolerance=0.5, MaxRatio=10, Choose="lowest-rmsecv", NJobs=1);

            testCase.verifyEqual(fewest.Choose, "fewest-components");
            sweet = fewest.Models(fewest.Models.InSweetSpot, :);
            chosen = fewest.Models(fewest.BestModelID, :);
            testCase.verifyEqual(chosen.NumComponents, min(sweet.NumComponents));
            sameLV = sweet(sweet.NumComponents == chosen.NumComponents, :);
            testCase.verifyEqual(chosen.RMSECV, min(sameLV.RMSECV));
            testCase.verifyEqual(chosen.Rank, 1);
            testCase.verifyEqual(lowest.Models.RMSECV(lowest.BestModelID), min(sweet.RMSECV));
            testCase.verifyEqual(lowest.Models.Rank(lowest.BestModelID), 1);
            testCase.verifyEqual(fewest.Models.InSweetSpot, lowest.Models.InSweetSpot);
            testCase.verifyEqual(fewest.BestEstimator.Steps{end}.NumComponents, chosen.NumComponents);

            se = patworks.modelSelection.screenPLS(stages, 1:6, X, y, Splits=splits, ...
                RMSECVTolerance="1se", NJobs=1);
            minRow = se.Models(se.MinRMSECVModelID, :);
            pipe = patworks.modelSelection.reconstructScreenedPipeline(se, se.MinRMSECVModelID);
            cv = patworks.modelSelection.crossValidate(pipe, X, y, Splits=splits, ...
                Scoring="rmse", NJobs=1);
            expected = std(cv.FoldScores) / sqrt(numel(splits));
            testCase.verifyEqual(se.Thresholds.Rule, "1se");
            testCase.verifyEqual(se.Thresholds.RMSECVStandardError, expected, RelTol=1e-10);
            testCase.verifyEqual(se.Thresholds.RMSECVLimit, minRow.RMSECV + expected, RelTol=1e-12);
            testCase.verifyEqual(se.Thresholds.RMSECVTolerance, expected / minRow.RMSECV, RelTol=1e-12);
            inLimit = se.Models.RMSECV <= se.Thresholds.RMSECVLimit & se.Models.Ratio <= se.Thresholds.MaxRatio;
            if any(inLimit)
                testCase.verifyEqual(se.Models.InSweetSpot, inLimit);
            end
            testCase.verifyError(@() patworks.modelSelection.screenPLS(stages, 1:2, X, y, ...
                Splits=splits, RMSECVTolerance="2se", NJobs=1), ...
                'patworks:modelSelection:InvalidRMSECVTolerance');

            % The inspector takes the tolerance the screen used.
            inspector = patworks.inspector.ScreeningInspector(se, X, y);
            testCase.verifyEqual(inspector.RMSECVTolerance, se.Thresholds.RMSECVTolerance);
        end

        function inspectorAcceptsSpectralData(testCase)
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            res = patworks.modelSelection.screenPLS({{[], patworks.preprocessing.SNV()}}, 1:3, cal, NJobs=1);
            inspector = patworks.inspector.ScreeningInspector(res, cal, XTest=d.role("test"));
            testCase.addTeardown(@() inspector.closeFigures());
            testCase.verifyEqual(inspector.Axis, reshape(double(cal.Axis), 1, []));
            testCase.verifyEqual(inspector.YTrain, double(cal.Y));
            testCase.verifyEqual(inspector.YTest, double(d.role("test").Y));
            fitted = inspector.fitModel();
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyError(@() patworks.inspector.ScreeningInspector(res, cal.X), ...
                'patworks:inspector:MissingResponse');
        end

        function recipeOfReproducesTheScreenedPreprocessing(testCase)
            % recipeOf returns the unfitted preprocessing of a screened
            % model; refitted on the same rows it reproduces the
            % preprocessing output of the screened candidate exactly.
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            sg = patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1);
            stages = {{[], sg}, {[], patworks.preprocessing.MSC(), patworks.preprocessing.SNV()}};
            res = patworks.modelSelection.screenPLS(stages, 1:3, cal, NJobs=1);
            inspector = patworks.inspector.ScreeningInspector(res, cal);
            testCase.addTeardown(@() inspector.closeFigures());
            X = inspector.XTrain;
            Y = inspector.YTrain;
            meta = inspector.Metadata;

            T = res.Models;
            withSteps = 0;
            for id = reshape(T.ModelID(T.Status == "passed"), 1, [])
                recipe = inspector.recipeOf(id);
                fitted = inspector.fitModel(id);
                nPre = numel(fitted.Steps) - 1;
                if nPre == 0
                    testCase.verifyEmpty(recipe, sprintf("Model %d has no preprocessing.", id));
                    continue
                end
                withSteps = withSteps + 1;
                testCase.verifyClass(recipe, 'patworks.Pipeline');
                testCase.verifyFalse(recipe.IsFitted);
                testCase.verifyNumElements(recipe.Steps, nPre);
                for k = 1:nPre
                    testCase.verifyFalse(recipe.Steps{k}.IsFitted);
                    testCase.verifyClass(recipe.Steps{k}, class(fitted.Steps{k}));
                    testCase.verifyFalse(ismethod(recipe.Steps{k}, 'predict'));
                end
                expected = fitted.transformThrough(X, nPre, Metadata=meta);
                refit = recipe.fit(X, Y, Metadata=meta);
                actual = refit.transform(X, Metadata=meta);
                testCase.verifyEqual(actual, expected, sprintf("Model %d preprocessing differs.", id));
            end
            testCase.verifyGreaterThan(withSteps, 0);
            % Default ID is the selected model; out-of-range IDs error.
            testCase.verifyEqual(inspector.recipeOf(), inspector.recipeOf(inspector.SelectedModelID));
            testCase.verifyError(@() inspector.recipeOf(height(T) + 1), ...
                'patworks:modelSelection:InvalidModelID');
        end

        % ------------------------------------------- fold-local interval PLS
        function intervalSelectorRunsIntervalPLSOnTheFittingData(testCase)
            [X, y, ~] = syntheticSpectra(36, 40, 15);
            inner = patworks.modelSelection.makeSplits(36, Method="venetian", NumFolds=4);

            single = patworks.featureSelection.IntervalPLSSelector(Strategy="single", Width=10, ...
                Components=1:3, NumFolds=4).fit(X, y);
            search = patworks.modelSelection.intervalPLSSearch(X, y, Width=10, Components=1:3, ...
                Splits=inner, Refit=false, NJobs=1);
            testCase.verifyEqual(single.getSupport(), search.SupportMask);
            testCase.verifyEqual(single.SelectedIntervals, search.BestIntervalIndex);
            testCase.verifySize(single.transform(X), [36, nnz(search.SupportMask)]);

            forward = patworks.featureSelection.IntervalPLSSelector(Width=10, MaxIntervals=2, ...
                Components=1:3, NumFolds=4).fit(X, y);
            multi = patworks.modelSelection.multiIntervalPLSSearch(X, y, Width=10, Components=1:3, ...
                Splits=inner, Strategy="forward", MaxIntervals=2, Refit=false, NJobs=1);
            testCase.verifyEqual(forward.getSupport(), multi.SupportMask);
            testCase.verifyEqual(forward.BestNumComponents, multi.BestNumComponents);
            % More windows asked for than exist are capped.
            capped = patworks.featureSelection.IntervalPLSSelector(Width=20, MaxIntervals=9, ...
                Components=1:2, NumFolds=4).fit(X, y);
            testCase.verifyLessThanOrEqual(numel(capped.SelectedIntervals), 2);

            testCase.verifyError(@() patworks.featureSelection.IntervalPLSSelector( ...
                MinIntervals=3, MaxIntervals=2), 'patworks:featureSelection:IntervalCount');
            testCase.verifyError(@() single.fit(X), 'patworks:featureSelection:MissingResponse');
            label = patworks.modelSelection.internal.describeScreeningStep(forward);
            testCase.verifyEqual(label, "fwd-iPLS(W=10,max=2)");
        end

        function intervalSelectorInAScreenIsRefittedPerFold(testCase)
            [X, y, splits] = syntheticSpectra(32, 30, 16);
            selector = patworks.featureSelection.IntervalPLSSelector(Strategy="single", Width=10, ...
                Components=1:2, NumFolds=3);
            stages = struct();
            stages.Scatter = {[], patworks.preprocessing.SNV()};
            stages.Wavelengths = {[], selector};
            res = patworks.modelSelection.screenPLS(stages, 1:2, X, y, Splits=splits, ...
                Labels=struct('Wavelengths', ["Full", "iPLS"]), NJobs=1);
            testCase.verifyEqual(string(categories(res.Models.Wavelengths)).', ["Full", "iPLS"]);
            rows = find(res.Models.Wavelengths == "iPLS");
            for id = reshape(rows, 1, [])
                pipe = patworks.modelSelection.reconstructScreenedPipeline(res, id);
                cv = patworks.modelSelection.crossValidate(pipe, X, y, Splits=splits, ...
                    Scoring="rmse", Aggregation="pooled", NJobs=1);
                testCase.verifyEqual(res.Models.RMSECV(id), cv.PooledScore, RelTol=1e-12, AbsTol=1e-12);
            end
        end

        function covSelStepIsLabelledByTopK(testCase)
            % Up to 0.20 the label read a NumVariables property CovSel
            % does not have, so any screen with a CovSel stage errored.
            selector = patworks.featureSelection.CovSelSelector(TopK=5);
            [label, kind] = patworks.modelSelection.internal.describeScreeningStep(selector);
            testCase.verifyEqual(label, "CovSel(5)");
            testCase.verifyEqual(kind, "selection");
            [X, y, splits] = syntheticSpectra(32, 30, 18);
            stages = struct();
            stages.Wavelengths = {[], selector};
            res = patworks.modelSelection.screenPLS(stages, 1:2, X, y, Splits=splits, NJobs=1);
            testCase.verifyTrue(ismember("CovSel(5)", string(categories(res.Models.Wavelengths))));
        end

        function emptySelectionFailsItsPipelineQuietly(testCase)
            % A selector that keeps nothing fails its pipelines with a clear
            % error ID and no per-fold warning; the other pipelines pass.
            [X, y, splits] = syntheticSpectra(32, 30, 17);
            stages = struct();
            stages.Scatter = {[], patworks.preprocessing.SNV()};
            stages.Wavelengths = {[], patworks.featureSelection.FoldPLSSelector(Method="sr", Threshold=1e6)};
            names = struct('Wavelengths', ["Full", "SR"]);
            run = @() patworks.modelSelection.screenPLS(stages, 1:2, X, y, Splits=splits, ...
                Labels=names, NJobs=1);
            res = testCase.verifyWarningFree(run);
            empty = res.Models.Wavelengths == "SR";
            testCase.assertTrue(any(empty) && any(~empty));
            testCase.verifyTrue(all(res.Models.Status(empty) == "failed"));
            testCase.verifyTrue(all(res.Models.ErrorIdentifier(empty) == ...
                "patworks:modelSelection:NoVariablesSelected"));
            testCase.verifyTrue(all(res.Models.Status(~empty) == "passed"));
            testCase.verifyError(@() patworks.modelSelection.screenPLS(stages, 1:2, X, y, ...
                Splits=splits, ErrorAction="error", NJobs=1), 'patworks:modelSelection:NoVariablesSelected');
        end
    end
end

function [X, y, splits, axis] = syntheticSpectra(nSamples, nFeatures, seed)
    stream = RandStream('mt19937ar', 'Seed', seed);
    axis = linspace(1100, 1900, nFeatures);
    p1 = exp(-((axis - 1320) / 45).^2);
    p2 = exp(-((axis - 1580) / 55).^2);
    c1 = linspace(0.5, 3.0, nSamples).' + 0.1 * randn(stream, nSamples, 1);
    c2 = 1.5 + 0.6 * sin((1:nSamples).' / 4);
    gain = 0.85 + 0.30 * rand(stream, nSamples, 1);
    drift = 0.12 * rand(stream, nSamples, 1) .* ((axis - 1100) / 800).^2;
    X = abs(gain .* (c1 * p1 + c2 * p2) + drift + 0.005 * randn(stream, nSamples, nFeatures)) + 0.05;
    y = 2.5 * c1 - 0.8 * c2 + 0.03 * randn(stream, nSamples, 1);
    splits = patworks.modelSelection.makeSplits(nSamples, Method="venetian", NumFolds=4);
end

function restoreSession(oldVis, oldFigs, oldStream, oldState)
    created = setdiff(findall(groot, 'Type', 'figure'), oldFigs);
    if ~isempty(created)
        delete(created);
    end
    set(groot, 'DefaultFigureVisible', oldVis);
    oldStream.State = oldState;
    RandStream.setGlobalStream(oldStream);
end
