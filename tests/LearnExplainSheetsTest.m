classdef LearnExplainSheetsTest < matlab.unittest.TestCase
    %LearnExplainSheetsTest - Verify the explanation and embedding lessons
    %   Structure checks read the plain-text Live Scripts; the integration
    %   tests run them and check properties that hold by construction:
    %   Shapley accounting, the group partition, the closed form of linear
    %   Shapley values and ALE slopes, finite one-row-per-sample embeddings
    %   and neighbourhood purities in [0, 1].

    properties (TestParameter)
        sheet = {"beerExplainingPredictions", "exploringWithEmbeddings"}
    end

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function sheetsAreStructuredLiveScripts(testCase, sheet)
            source = sheetFile(sheet);
            testCase.assertTrue(isfile(source), 'The Live Script is missing.');
            contents = fileread(source);
            sections = regexp(contents, '(?m)^%\[text\] ## (?!Recap\s*$)', 'match');  % lesson sections; the Recap is outline

            testCase.verifyTrue(startsWith(contents, '%[text] # '));
            testCase.verifyGreaterThanOrEqual(numel(sections), 5);
            testCase.verifyLessThanOrEqual(numel(sections), 8);
            testCase.verifyNotEmpty(regexp(contents, '(?m)^%\[text\] ## Try this', 'once'));
            testCase.verifyTrue(contains(contents, 'patworks.datasets.load('));
            testCase.verifyTrue(contains(contents, 'learnResult = struct(''Name'', "' + sheet + '"'));
            testCase.verifyFalse(contains(contents, ["onCleanup", "restoreSession", "learnFigures", ...
                "loadPLSToolboxDemo", "tiledlayout"]));
            testCase.verifyEmpty(regexp(contents, ...
                '(?m)^\s*(clear\s+all|close\s+all|addpath\s*\(|cd\s*\(|rng\s*\()', 'once'));
            testCase.verifyEmpty(regexp(contents, '[A-Za-z]:[\\/]', 'once'));
            testCase.verifyNotEmpty(regexp(contents, ['%\[appendix\]\{"version":"1.0"\}\s*%---\s*' ...
                '%\[metadata:view\]\s*%   data: \{"layout":"inline"\}\s*%---\s*$'], 'once'));
        end

        function beerSheetBoundsTheShapleyWork(testCase)
            contents = fileread(sheetFile("beerExplainingPredictions"));
            testCase.verifyTrue(contains(contents, 'Applied Spectroscopy'));
            testCase.verifyTrue(contains(contents, 'NumPermutations=8'));
            testCase.verifyTrue(contains(contents, 'numWindows = 20;'));
            testCase.verifyEmpty(regexp(contents, '(?m)^function\s', 'once'));
        end

        function embeddingSheetStatesTheCaveats(testCase)
            contents = fileread(sheetFile("exploringWithEmbeddings"));
            testCase.verifyTrue(contains(contents, 'transductive'));
            testCase.verifyTrue(contains(contents, 'Seed='));
            testCase.verifyTrue(contains(contents, 'do not preserve how far apart groups are'));
            testCase.verifyTrue(contains(contents, 'NJobs=1'));
        end
    end

    methods (Test, TestTags = {'Integration', 'Learn'})
        function beerShapleyValuesAddUpAndMatchTheLinearModel(testCase)
            w = runSheet(testCase, "beerExplainingPredictions");
            model = w.model;
            shap = w.shap;
            p = w.cal.NumVariables;

            % The windows partition every channel, within the explainer's limits.
            members = [w.windows{:}];
            testCase.verifyEqual(sort(members), 1:p);
            testCase.verifyEqual(numel(members), p);
            testCase.verifyLessThanOrEqual(numel(w.windows), 32);
            testCase.verifyLessThanOrEqual(shap.QueryCount, 32);
            testCase.verifyLessThanOrEqual(shap.BackgroundCount, 64);
            testCase.verifySize(shap.Values, [w.test.NumSamples, numel(w.windows)]);

            % Base + sum = prediction, the prediction is the model's, and the
            % base value is the mean calibration prediction (= mean extract).
            testCase.verifyEqual(shap.BaseValue + sum(shap.Values, 2), shap.Prediction, AbsTol=1e-9);
            testCase.verifyEqual(shap.Prediction, predict(model, w.test.X), AbsTol=1e-10);
            testCase.verifyEqual(shap.BaseValue, mean(predict(model, w.cal.X)), AbsTol=1e-10);
            testCase.verifyEqual(shap.BaseValue, mean(w.cal.Y), AbsTol=1e-9);
            testCase.verifyLessThan(abs(w.beerPlot.Info.AccountingError), 1e-9);
            testCase.verifyEqual(w.beerPlot.Info.Sample, w.row);

            % Linear model: group value = b times the deviation from the background mean.
            b = model.Coef(1, :).';
            testCase.verifyEqual(w.b, b, AbsTol=1e-12);
            deviation = w.test.X - mean(w.cal.X, 1);
            for k = 1:numel(w.windows)
                columns = w.windows{k};
                testCase.verifyEqual(shap.Values(:, k), deviation(:, columns) * b(columns), ...
                    AbsTol=1e-9 * max(1, max(abs(shap.Values), [], 'all')));
            end
            testCase.verifyLessThan(w.learnResult.Metrics.MaxClosedFormError, 1e-8);

            % ALE of one channel of a linear model has slope b_j in every bin.
            slopes = w.ale.LocalDifferences ./ diff(w.ale.Edges);
            slopes = slopes(isfinite(slopes));
            testCase.verifyNotEmpty(slopes);
            testCase.verifyEqual(slopes, repmat(b(w.centre), size(slopes)), ...
                AbsTol=1e-6 * max(abs(b)));
            testCase.verifyTrue(ismember(w.centre, w.windows{w.top}));

            % Every method ranks every window exactly once.
            testCase.verifyEqual(sort(w.ranks, 1), repmat((1:numel(w.windows)).', 1, 4));
            testCase.verifyEqual(height(w.comparison), numel(w.windows));
            testCase.verifyEqual(diag(table2array(w.rankCorrelation)), ones(4, 1), AbsTol=1e-12);
            testCase.verifyEqual(w.learnResult.Metrics.Windows, 20);
            testCase.verifyEqual(w.learnResult.Metrics.CalibrationRows, 40);
            testCase.verifyEqual(w.learnResult.Metrics.TestRows, 20);
            testCase.verifyNumElements(w.learnResult.Figures, 6);

            % Trustworthiness and continuity are scores between about 0.5
            % (random) and 1; the sweeps have one row per setting.
            scores = [w.pcaTrust; w.umapTrust; w.trust; w.continuity; w.packedTrust; ...
                w.tsneTrust; w.tsneContinuity];
            testCase.verifyTrue(all(scores > 0.4 & scores <= 1));
            testCase.verifyEqual(height(w.umapSweep), 3);
            testCase.verifyEqual(height(w.tsneSweep), 5);
            testCase.verifyEqual(w.umapTrust, ...
                patworks.metrics.trustworthiness(corn.X, w.umap.Embedding, NumNeighbors=10), AbsTol=1e-12);
            testCase.verifySize(w.umapSNV.Embedding, [corn.NumSamples, 2]);
            % "MinDist only changes how tightly points pack, so it should
            % hardly move the scores"
            testCase.verifyEqual(w.packedTrust, w.trust(2), AbsTol=0.05);
        end

        function embeddingsAreFiniteAndPuritiesAreFractions(testCase)
            w = runSheet(testCase, "exploringWithEmbeddings");
            corn = w.corn;
            iris = w.iris;
            testCase.verifyEqual(corn.NumSamples, 240);
            testCase.verifyEqual(iris.NumSamples, 150);

            % One finite row per sample in every map.
            testCase.verifySize(w.umap.Embedding, [corn.NumSamples, 2]);
            testCase.verifySize(w.pcaModel.XScores, [corn.NumSamples, 2]);
            for model = {w.tsneSmall, w.tsneLarge, w.seedA, w.seedB}
                testCase.verifySize(model{1}.Embedding, [iris.NumSamples, 2]);
                testCase.verifyTrue(all(isfinite(model{1}.Embedding), 'all'));
            end
            testCase.verifyTrue(all(isfinite(w.umap.Embedding), 'all'));
            testCase.verifyEqual(height(w.umapPlot.Data), corn.NumSamples);
            testCase.verifyEqual(w.umapPlot.Data.SampleID, corn.SampleID);
            testCase.verifyTrue(w.umapPlot.Info.IsTraining);
            testCase.verifyTrue(w.smallPlot.Info.IsTraining);
            testCase.verifyEqual(w.moisturePlot.Info.ColorKind, "continuous");

            % Purities are fractions; chance follows from the group sizes.
            purities = [w.pcaPurity; w.umapPlot.Info.Purity; w.smallPlot.Info.Purity; ...
                w.largePlot.Info.Purity; w.purity];
            testCase.verifyTrue(all(purities >= 0 & purities <= 1));
            testCase.verifyEqual(w.umapPlot.Info.ChancePurity, 3*80*79/(240*239), AbsTol=1e-12);
            testCase.verifyEqual(w.pcaPurity, bruteForcePurity(w.pcaModel.XScores, ...
                corn.Samples.Instrument, 5), AbsTol=1e-12);
            testCase.verifyEqual(w.purity(3), w.largePlot.Info.Purity, AbsTol=1e-12);
            testCase.verifyTrue(all(isfinite(w.ratio) & w.ratio > 0));

            % t-SNE cannot place new rows.
            testCase.verifyError(@() patworks.plot.embedding(w.tsneLarge, iris.rows(1:10), ...
                Visible="off"), 'patworks:plot:Transductive');
            testCase.verifyNumElements(w.learnResult.Figures, 6);

            % Trustworthiness and continuity are scores between about 0.5
            % (random) and 1; the sweeps have one row per setting.
            scores = [w.pcaTrust; w.umapTrust; w.trust; w.continuity; w.packedTrust; ...
                w.tsneTrust; w.tsneContinuity];
            testCase.verifyTrue(all(scores > 0.4 & scores <= 1));
            testCase.verifyEqual(height(w.umapSweep), 3);
            testCase.verifyEqual(height(w.tsneSweep), 5);
            testCase.verifyEqual(w.umapTrust, ...
                patworks.metrics.trustworthiness(corn.X, w.umap.Embedding, NumNeighbors=10), AbsTol=1e-12);
            testCase.verifySize(w.umapSNV.Embedding, [corn.NumSamples, 2]);
            % "MinDist only changes how tightly points pack, so it should
            % hardly move the scores"
            testCase.verifyEqual(w.packedTrust, w.trust(2), AbsTol=0.05);
        end
    end
end

function source = sheetFile(name)
    root = fileparts(fileparts(mfilename('fullpath')));
    source = fullfile(root, 'examples', 'learn', string(name) + ".m");
end

function w = runSheet(testCase, name)
    % Run a lesson with hidden figures and check it leaves caller state alone.
    originalFigures = findall(groot, 'Type', 'figure');
    visibility = get(groot, 'DefaultFigureVisible');
    testCase.addTeardown(@() set(groot, 'DefaultFigureVisible', visibility));
    testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), originalFigures)));
    set(groot, 'DefaultFigureVisible', 'off');
    originalPath = path;
    originalStream = RandStream.getGlobalStream;
    originalState = originalStream.State;
    w = sheetWorkspace(sheetFile(name));
    created = setdiff(findall(groot, 'Type', 'figure'), originalFigures);
    testCase.verifyEqual(path, originalPath);
    testCase.verifySameHandle(RandStream.getGlobalStream, originalStream);
    testCase.verifyEqual(originalStream.State, originalState);
    testCase.verifyEqual(string(w.learnResult.Name), name);
    testCase.verifyEqual(string(w.learnResult.Status), "passed");
    testCase.verifyTrue(all(structfun(@isscalar, w.learnResult.Metrics)));
    testCase.verifyTrue(all(isgraphics(w.learnResult.Figures, 'figure')));
    testCase.verifyEqual(numel(w.learnResult.Figures), numel(created));
    testCase.verifyTrue(all(ismember(w.learnResult.Figures, created)));
end

function sheetVariables = sheetWorkspace(sheetSource)
    % Run a Learn sheet in this workspace and return every variable it leaves.
    run(sheetSource);
    sheetNames = setdiff(who, {'sheetSource'});
    sheetVariables = struct();
    for sheetIndex = 1:numel(sheetNames)
        sheetVariables.(sheetNames{sheetIndex}) = eval(sheetNames{sheetIndex});
    end
end

function purity = bruteForcePurity(points, groups, k)
    points = points(:, 1:2);
    groups = string(groups);
    n = size(points, 1);
    perSample = zeros(n, 1);
    for i = 1:n
        distance = sum((points - points(i, :)).^2, 2);
        distance(i) = Inf;
        [~, order] = sort(distance);
        perSample(i) = mean(groups(order(1:k)) == groups(i));
    end
    purity = mean(perSample);
end
