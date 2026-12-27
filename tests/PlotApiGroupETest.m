classdef PlotApiGroupETest < matlab.unittest.TestCase
    %PlotApiGroupETest - patworks.plot: embeddings, Shapley values,
    %   effect curves and landscapes

    properties
        Classes          % SpectralData: three separated classes of 10
        Axis             % spectral axis of the explanation data
        Beta             % coefficients of the known linear model
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            stream = RandStream('mt19937ar', 'Seed', 5);
            wavelength = 1000:10:1150;
            centres = [exp(-((wavelength - 1030)/30).^2); exp(-((wavelength - 1080)/30).^2); ...
                exp(-((wavelength - 1130)/30).^2)];
            labels = repelem(["a"; "b"; "c"], 10);
            X = centres(repelem((1:3).', 10), :) + 0.02*randn(stream, 30, numel(wavelength));
            testCase.Classes = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", ...
                AxisUnits="nm", Samples=table("K" + string(1:30).', labels, ...
                'VariableNames', {'SampleID', 'Class'}), Name="classes");
            testCase.Axis = 1000:10:1390;      % 40 variables
            beta = zeros(40, 1);
            beta(5:12) = 0.5;
            beta(25:30) = -0.3;
            testCase.Beta = beta;
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % -------------------------------------------------------------- embedding
        function embeddingDrawsTheTrainingMapWithPurity(testCase)
            d = testCase.Classes;
            umap = patworks.decomposition.UMAP(NumNeighbors=5, MaxIterations=60, Seed=3, ...
                NJobs=1).fit(d.X);
            h = patworks.plot.embedding(umap, d, ColorBy="Class", Visible="off");
            testCase.verifyClass(h, 'patworks.plot.Plot');
            testCase.verifyTrue(h.Info.IsTraining);
            testCase.verifyEqual(h.Data.Coordinate1, umap.Embedding(:, 1));
            testCase.verifyEqual(h.Data.Coordinate2, umap.Embedding(:, 2));
            testCase.verifyEqual(h.Data.SampleID, d.SampleID);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "UMAP 1");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "UMAP 2");
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "5 neighbours")));
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "min dist 0.1")));
            testCase.verifyEqual(h.Info.Settings.NumNeighbors, 5);

            % Independent brute-force neighbourhood purity.
            [expected, perSample] = bruteForcePurity(umap.Embedding, d.Samples.Class, 5);
            testCase.verifyEqual(h.Info.NumNeighbors, 5);
            testCase.verifyEqual(h.Info.Purity, expected, AbsTol=1e-12);
            testCase.verifyEqual(h.Data.NeighborPurity, perSample, AbsTol=1e-12);
            testCase.verifyEqual(h.Info.ChancePurity, 3*10*9/(30*29), AbsTol=1e-12);
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(contains(card, "5-NN class purity")));
            testCase.verifyEqual(numel(h.Graphics.Legend.String), 3);

            % The same map as a plain coordinate matrix.
            plain = patworks.plot.embedding(umap.Embedding, d, ColorBy="Class", AxisLabel="Map", ...
                Visible="off");
            testCase.verifyEqual(string(plain.Axes.XLabel.String), "Map 1");
            testCase.verifyEqual(plain.Info.Purity, expected, AbsTol=1e-12);
            testCase.verifyFalse(plain.Info.IsTraining);

            % Without data: the stored training map, coloured by a vector.
            bare = patworks.plot.embedding(umap, ColorBy=(1:30).' / 7, Visible="off");
            testCase.verifyTrue(bare.Info.IsTraining);
            testCase.verifyEqual(bare.Info.ColorKind, "continuous");
            testCase.verifyTrue(isnan(bare.Info.Purity));
            testCase.verifyTrue(any(contains(string(bare.Axes.Subtitle.String), "training map, n = 30")));
        end

        function embeddingPlacesNewRowsOnTheFixedUMAPMap(testCase)
            d = testCase.Classes;
            umap = patworks.decomposition.UMAP(NumNeighbors=5, MaxIterations=60, TransformEpochs=20, ...
                Seed=3, NJobs=1).fit(d.X);
            newRows = d.rows(1:4).withX(d.X(1:4, :) + 0.01);
            h = patworks.plot.embedding(umap, newRows, ShowReference=true, Visible="off");
            testCase.verifyFalse(h.Info.IsTraining);
            expected = umap.transform(newRows.X);
            testCase.verifyEqual([h.Data.Coordinate1 h.Data.Coordinate2], expected(:, 1:2), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.ReferenceCoordinates, umap.Embedding(:, 1:2));
            testCase.verifyEqual(numel(h.Graphics.Reference.XData), 30);
            testCase.verifyEqual(string(h.Graphics.Legend.String), ["Training map", "New rows"]);
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "new rows")));

            % A pipeline: training rows are recognised after the preprocessing.
            pipe = patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false), ...
                patworks.decomposition.UMAP(NumNeighbors=5, MaxIterations=60, Seed=3, NJobs=1)}).fit(d.X);
            fromPipe = patworks.plot.embedding(pipe, d, Visible="off");
            testCase.verifyTrue(fromPipe.Info.IsTraining);
            testCase.verifyEqual(fromPipe.Data.Coordinate1, pipe.Steps{end}.Embedding(:, 1));
            testCase.verifyTrue(any(contains(string(fromPipe.Axes.Subtitle.String), "MC")));
        end

        function embeddingOfTSNEIsTrainingOnly(testCase)
            d = testCase.Classes;
            tsne = patworks.decomposition.TSNE(Perplexity=5, MaxIterations=200, ...
                ExaggerationIterations=50, LearningRate=50, Seed=3, NJobs=1).fit(d.X);
            h = patworks.plot.embedding(tsne, d, ColorBy="Class", Visible="off");
            testCase.verifyEqual(string(h.Axes.XLabel.String), "t-SNE 1");
            testCase.verifyEqual(h.Data.Coordinate2, tsne.Embedding(:, 2));
            testCase.verifyEqual(h.Info.Settings.Perplexity, 5);
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "perplexity 5")));
            testCase.verifyError(@() patworks.plot.embedding(tsne, d.rows(1:5), Visible="off"), ...
                'patworks:plot:Transductive');
            testCase.verifyError(@() patworks.plot.embedding(tsne, ShowReference=true, Components=[1 3], ...
                Visible="off"), 'patworks:plot:Components');
        end

        function embeddingRejectsOtherInputs(testCase)
            d = testCase.Classes;
            pca = patworks.decomposition.PCA(NumComponents=2).fit(d.X);
            testCase.verifyError(@() patworks.plot.embedding(pca, Visible="off"), ...
                'patworks:plot:EmbeddingModel');
            testCase.verifyError(@() patworks.plot.embedding(patworks.decomposition.UMAP(), ...
                Visible="off"), 'patworks:plot:EmbeddingModel');
            testCase.verifyError(@() patworks.plot.embedding(zeros(5, 1), Visible="off"), ...
                'patworks:plot:Embedding');
            testCase.verifyError(@() patworks.plot.embedding(zeros(5, 2), d, Visible="off"), ...
                'patworks:plot:Data');
            testCase.verifyError(@() patworks.plot.embedding(zeros(5, 2), ShowReference=true, ...
                Visible="off"), 'patworks:plot:Reference');
        end

        % ---------------------------------------------------------------- shapley
        function shapleySummaryAlongTheSpectralAxis(testCase)
            [result, analytical, query] = linearShapley(testCase);
            h = patworks.plot.shapley(result, query, Visible="off");
            testCase.verifyEqual(h.Info.Layout, "axis");
            testCase.verifyEqual(h.Info.Kind, "shapley");
            testCase.verifyEqual(h.Data.Value, mean(abs(analytical), 1).', AbsTol=1e-9);
            testCase.verifyEqual(h.Data.SignedMean, mean(analytical, 1).', AbsTol=1e-9);
            testCase.verifyEqual(h.Data.Low, [1000; 1100; 1200; 1300]);
            testCase.verifyEqual(h.Data.High, [1090; 1190; 1290; 1390]);
            testCase.verifyEqual(h.Data.FirstIndex, [1; 11; 21; 31]);
            testCase.verifyEqual(size(h.Graphics.Positive.Faces, 1), 4);
            blue = patworks.plotting.internal.colorRgb("#4E79A7");
            testCase.verifyEqual(h.Graphics.Positive.FaceColor, blue, AbsTol=1e-3);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Mean |Shapley value| (mg)");
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "16 permutations")));
            testCase.verifyEqual(h.Info.NumExplained, 4);
            testCase.verifyEqual(h.Info.BaseValue, result.BaseValue);

            signed = patworks.plot.shapley(result, query, Signed=true, Visible="off");
            testCase.verifyEqual(signed.Graphics.SignedMean.YData(:), mean(analytical, 1).', AbsTol=1e-9);
            testCase.verifyEqual(numel(signed.Graphics.Legend.String), 2);
        end

        function shapleySampleViewIsSignedAndAddsUp(testCase)
            [result, analytical, query] = linearShapley(testCase);
            h = patworks.plot.shapley(result, query, View="sample", Sample="Q3", Visible="off");
            testCase.verifyEqual(h.Info.Sample, 3);
            testCase.verifyEqual(h.Info.SampleID, "Q3");
            testCase.verifyEqual(h.Data.Value, analytical(3, :).', AbsTol=1e-9);
            testCase.verifyLessThan(abs(h.Info.AccountingError), 1e-9);
            testCase.verifyEqual(h.Info.Prediction, result.Prediction(3));
            positive = nnz(analytical(3, :) >= 0);
            faces = 0;
            if ~isempty(h.Graphics.Positive)
                faces = size(h.Graphics.Positive.Faces, 1);
                testCase.verifyEqual(h.Graphics.Positive.FaceColor, ...
                    patworks.plotting.internal.colorRgb("#4E79A7"), AbsTol=1e-3);
            end
            testCase.verifyEqual(faces, positive);
            if ~isempty(h.Graphics.Negative)
                testCase.verifyEqual(h.Graphics.Negative.FaceColor, ...
                    patworks.plotting.internal.colorRgb("#F28E2B"), AbsTol=1e-3);
            end
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(startsWith(card, "Base ")));
            testCase.verifyTrue(contains(string(h.Axes.Title.String), "Q3"));
            testCase.verifyEqual(h.Graphics.Zero.Value, 0);

            byRow = patworks.plot.shapley(result, View="sample", Sample=2, Visible="off");
            testCase.verifyEqual(byRow.Data.Value, analytical(2, :).', AbsTol=1e-9);
            testCase.verifyEqual(string(byRow.Axes.XLabel.String), "Variable");
            testCase.verifyError(@() patworks.plot.shapley(result, query, View="sample", ...
                Sample="nope", Visible="off"), 'patworks:plot:Sample');
            testCase.verifyError(@() patworks.plot.shapley(result, View="sample", Sample=9, ...
                Visible="off"), 'patworks:plot:Sample');
        end

        function shapleyDrawsSortedBarsForFewFeatures(testCase)
            stream = RandStream('mt19937ar', 'Seed', 11);
            X = randn(stream, 20, 5);
            weights = [3; -1; 0.2; 2; -0.5];
            f = @(raw) raw * weights;
            result = patworks.explain.permutationShapley(f, X(1:3, :), X(4:15, :), ...
                VariableGroupNames=["w", "x", "y", "z", "v"], NumPermutations=8);
            analytical = (X(1:3, :) - mean(X(4:15, :), 1)) .* weights.';
            h = patworks.plot.shapley(result, Visible="off");
            testCase.verifyEqual(h.Info.Layout, "bars");
            values = mean(abs(analytical), 1).';
            testCase.verifyEqual(h.Data.Value, values, AbsTol=1e-9);
            [~, order] = sort(values, 'descend');
            testCase.verifyEqual(h.Graphics.Bars.YData(:), values(order), AbsTol=1e-9);
            testCase.verifyEqual(string(h.Axes.YTickLabel), result.GroupNames(order));
            testCase.verifyEqual(h.Axes.YDir, 'reverse');
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Mean |Shapley value|");

            local = patworks.plot.shapley(result, View="sample", Sample=1, Visible="off");
            signedOrder = local.Graphics.Bars.YData(:);
            testCase.verifyEqual(sort(abs(signedOrder), 'descend'), abs(signedOrder), AbsTol=1e-12);
            orange = patworks.plotting.internal.colorRgb("#F28E2B");
            negative = find(signedOrder < 0, 1);
            if ~isempty(negative)
                testCase.verifyEqual(local.Graphics.Bars.CData(negative, :), orange, AbsTol=1e-3);
            end
        end

        function shapleyDrawsPermutationImportance(testCase)
            stream = RandStream('mt19937ar', 'Seed', 12);
            X = randn(stream, 24, 40);
            beta = testCase.Beta;
            y = X * beta;
            groups = arrayfun(@(k) k:k+9, 1:10:40, 'UniformOutput', false);
            result = patworks.explain.permutationImportance(@(raw) raw * beta, X, y, ...
                VariableGroups=groups, VariableGroupNames="band " + string(1:4), NumRepeats=3);
            d = patworks.SpectralData(X, Axis=testCase.Axis, AxisName="Wavelength", AxisUnits="nm", ...
                Y=y, ResponseNames="API", ResponseUnits="mg");
            h = patworks.plot.shapley(result, d, Visible="off");
            testCase.verifyEqual(h.Info.Kind, "importance");
            testCase.verifyEqual(h.Data.Value, result.MeanImportance);
            testCase.verifyEqual(h.Data.StandardDeviation, result.StandardDeviation);
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Δ RMSE when permuted (mg)");
            testCase.verifyEqual(numel(h.Graphics.Spread.XData), 4);
            testCase.verifyTrue(any(contains(string(h.Graphics.Metrics.String), "Baseline RMSE")));
            testCase.verifyError(@() patworks.plot.shapley(result, d, View="sample", Visible="off"), ...
                'patworks:plot:View');
            testCase.verifyError(@() patworks.plot.shapley(struct('x', 1), Visible="off"), ...
                'patworks:plot:ExplanationResult');
            testCase.verifyError(@() patworks.plot.shapley(result, d, Axis=1:3, Visible="off"), ...
                'patworks:plot:Axis');
        end

        function shapleyReadsTheMathWorksBridge(testCase)
            available = patworks.explain.mathworksAvailable("shapley");
            testCase.assumeTrue(available, 'Statistics and Machine Learning Toolbox shapley is not available.');
            stream = RandStream('mt19937ar', 'Seed', 13);
            X = randn(stream, 20, 4);
            weights = [1; -2; 0.5; 0];
            result = patworks.explain.mathworksExplain(@(raw) raw * weights, X(1:2, :), X(3:20, :));
            h = patworks.plot.shapley(result, View="sample", Sample=1, Visible="off");
            testCase.verifyEqual(height(h.Data), 4);
            testCase.verifyEqual(h.Info.NumExplained, 2);
            testCase.verifyLessThan(abs(h.Info.AccountingError), 1e-6);
        end

        % ---------------------------------------------------------------- effects
        function effectsDrawPartialDependenceWithICEAndRug(testCase)
            [f, X, d, beta] = effectModel(testCase);
            pdp = patworks.explain.partialDependence(f, X, Feature=3, NumGridPoints=7);
            h = patworks.plot.effects(pdp, d, Visible="off");
            testCase.verifyFalse(h.Info.Centered);
            testCase.verifyEqual(h.Info.Kinds, "PDP");
            testCase.verifyEqual(h.Data.X, pdp.Grid);
            testCase.verifyEqual(h.Data.Value, pdp.PartialDependence);
            testCase.verifyEqual(h.Info.NumICE, size(X, 1));
            testCase.verifyEqual(numel(h.Graphics.ICE.XData), (numel(pdp.Grid) + 1) * size(X, 1));
            % Linear in the feature: the range is |beta| times the grid span.
            testCase.verifyEqual(h.Info.Ranges, abs(beta(3)) * (max(pdp.Grid) - min(pdp.Grid)), ...
                AbsTol=1e-12);
            testCase.verifyLessThan(h.Axes.XLim(1), min(pdp.Grid));     % no marker on the frame
            testCase.verifyGreaterThan(h.Axes.XLim(2), max(pdp.Grid));
            testCase.verifyGreaterThan(h.Axes.YLim(2), max(pdp.PartialDependence));
            rugX = h.Graphics.Rug.XData;
            testCase.verifyEqual(reshape(unique(rugX(isfinite(rugX))), [], 1), unique(X(:, 3)), AbsTol=1e-12);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Value of variable 3 (Wavelength 1020 nm)");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Predicted API (mg)");
            testCase.verifyEqual(string(h.Axes.Title.String), "Partial dependence");
            testCase.verifyEqual(h.Graphics.Curves.Color, ...
                patworks.plotting.internal.colorRgb("#4E79A7"), AbsTol=1e-3);
        end

        function effectsCentrePDPNextToALE(testCase)
            [f, X, d] = effectModel(testCase);
            pdp = patworks.explain.partialDependence(f, X, Feature=6, NumGridPoints=9);
            ale = patworks.explain.accumulatedLocalEffects(f, X, Feature=6, NumBins=6);
            h = patworks.plot.effects({pdp, ale}, d, Visible="off");
            testCase.verifyTrue(h.Info.Centered);
            testCase.verifyEqual(h.Info.Kinds, ["PDP", "ALE"]);
            pdpRows = h.Data.Kind == "PDP";
            testCase.verifyEqual(h.Data.Value(pdpRows), pdp.PartialDependence - mean(pdp.PartialDependence), ...
                AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Value(~pdpRows), ale.Effects, AbsTol=1e-12);
            testCase.verifyEqual(h.Data.X(~pdpRows), ale.BinCenters);
            testCase.verifyEqual(string(h.Graphics.Legend.String), ["PDP" "ALE" "Single samples (ICE)"]);
            testCase.verifyEqual(h.Graphics.Zero.Value, 0);
            testCase.verifyTrue(startsWith(string(h.Axes.YLabel.String), "Centred effect on"));
            testCase.verifyEqual(string(h.Axes.Title.String), ...
                "Partial dependence and accumulated local effects");
            % ICE curves are shifted with the PDP.
            ice = reshape(h.Graphics.ICE.YData, numel(pdp.Grid) + 1, []);
            testCase.verifyEqual(ice(1:end-1, 1), pdp.ICE(1, :).' - mean(pdp.PartialDependence), ...
                AbsTol=1e-12);

            noIce = patworks.plot.effects(pdp, ICE=false, Visible="off");
            testCase.verifyEmpty(noIce.Graphics.ICE);
            testCase.verifyEqual(string(noIce.Axes.YLabel.String), "Prediction");
        end

        function effectsRejectBadInput(testCase)
            [f, X] = effectModel(testCase);
            pdps = cell(1, 3);
            for k = 1:3
                pdps{k} = patworks.explain.partialDependence(f, X, Feature=k, NumGridPoints=4);
            end
            testCase.verifyError(@() patworks.plot.effects(pdps, Visible="off"), 'patworks:plot:Features');
            twoFeatures = patworks.plot.effects(pdps(1:2), Visible="off");
            testCase.verifyEqual(twoFeatures.Info.Features, [1 2]);
            testCase.verifyEqual(string(twoFeatures.Axes.XLabel.String), "Variable value");
            testCase.verifyError(@() patworks.plot.effects(struct('a', 1), Visible="off"), ...
                'patworks:plot:EffectsResult');
        end

        % -------------------------------------------------------------- landscape
        function landscapeDrawsAPixelMap(testCase)
            Z = reshape(1:48, 6, 8);
            Z(2, 5) = NaN;
            h = patworks.plot.landscape(Z, Visible="off");
            testCase.verifyEqual(h.Info.Kind, "image");
            testCase.verifyEqual(h.Info.NaNCount, 1);
            testCase.verifyEqual(h.Info.Range, [1 48]);
            testCase.verifyEqual(h.Info.ColorLimits, [1 48]);
            testCase.verifyTrue(isequaln(h.Data.Values, Z));
            testCase.verifyEqual(h.Data.Y, (1:6).');
            testCase.verifyEqual(string(h.Axes.YDir), "reverse");
            testCase.verifyEqual(h.Axes.DataAspectRatio, [1 1 1]);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Pixel column");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Pixel row");
            testCase.verifyEqual(h.Graphics.Image.AlphaData(2, 5), 0);
            testCase.verifyEqual(colormap(h.Axes), patworks.plotting.internal.colorMap('viridis'), ...
                AbsTol=1e-12);
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "1 missing")));
        end

        function landscapeDivergingMapIsCentredAndUniform(testCase)
            Z = [-2 1 0.5; 0 1.5 -1];
            h = patworks.plot.landscape(Z, XAxis=[300 310 320], YAxis=[250 255], ...
                XLabel="Emission (nm)", YLabel="Excitation (nm)", ColorLabel="Residual", ...
                Diverging=true, Visible="off");
            testCase.verifyEqual(h.Info.Kind, "spectral");
            testCase.verifyEqual(h.Info.ColorLimits, [-2 2]);
            testCase.verifyEqual(string(h.Axes.YDir), "normal");
            testCase.verifyEqual(string(h.Graphics.Colorbar.Label.String), "Residual");
            map = colormap(h.Axes);
            testCase.verifyEqual(map, patworks.plot.internal.divergingMap(), AbsTol=1e-12);
            % Orange for negative, blue for positive, near-white in the middle.
            testCase.verifyGreaterThan(map(1, 1), map(1, 3));
            testCase.verifyGreaterThan(map(end, 3), map(end, 1));
            testCase.verifyGreaterThan(min(map(128, :)), 0.9);
            % Lightness changes monotonically and symmetrically on both halves.
            luminance = map * [0.2126; 0.7152; 0.0722];
            testCase.verifyTrue(all(diff(luminance(1:128)) > 0));
            testCase.verifyTrue(all(diff(luminance(129:end)) < 0));
            testCase.verifyEqual(luminance(1), luminance(end), AbsTol=0.03);
            testCase.verifyFalse(any(all(abs(map - [0.8824 0.3412 0.3490]) < 0.05, 2)));   % no coral

            fixed = patworks.plot.landscape(Z, ColorLimits=[-5 5], Colorbar=false, Visible="off");
            testCase.verifyEqual(fixed.Info.ColorLimits, [-5 5]);
            testCase.verifyEqual(fixed.Axes.CLim, [-5 5]);
            testCase.verifyEmpty(fixed.Graphics.Colorbar);
        end

        function landscapeOutlinesMaskedPixelsInCoral(testCase)
            Z = rand(RandStream('mt19937ar', 'Seed', 2), 4, 5);
            mask = false(4, 5);
            mask(2, 3) = true;
            h = patworks.plot.landscape(Z, Mask=mask, MaskLabel="alarms", Visible="off");
            testCase.verifyEqual(h.Info.NumMasked, 1);
            x = h.Graphics.Mask.XData;
            y = h.Graphics.Mask.YData;
            testCase.verifyEqual(nnz(isfinite(x)), 8);          % four edges of one pixel
            testCase.verifyEqual([min(x) max(x)], [2.5 3.5]);
            testCase.verifyEqual([min(y) max(y)], [1.5 2.5]);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Mask.Color(1:3), coral, AbsTol=1e-3);
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "1 alarms")));
            % Two adjacent pixels share no inner edge.
            mask(2, 4) = true;
            pair = patworks.plot.landscape(Z, Mask=mask, Visible="off");
            testCase.verifyEqual(nnz(isfinite(pair.Graphics.Mask.XData)), 12);
            testCase.verifyError(@() patworks.plot.landscape(Z, Mask=true(2), Visible="off"), ...
                'patworks:plot:Mask');
        end

        function landscapeReadsAStudyStructAndThreeWayArrays(testCase)
            T = reshape(1:(4*5*4), 4, 5, 4);
            study = struct('Name', "toy", 'Tensor', T, 'SampleMode', 1, ...
                'Axes', {{1:4, 300:10:340, 250:5:265}}, ...
                'ModeNames', ["sample", "emission", "excitation"], ...
                'AxisUnits', ["sample code", "nm", "nm"], 'SampleIDs', ["a"; "b"; "c"; "d"]);
            h = patworks.plot.landscape(study, Sample="c", Contours=3, Visible="off");
            testCase.verifyEqual(h.Data.Values, reshape(T(3, :, :), 5, 4));
            testCase.verifyEqual(h.Info.XAxis, 250:5:265);
            testCase.verifyEqual(h.Info.YAxis, 300:10:340);
            testCase.verifyEqual(h.Info.Sample, "c");
            testCase.verifyEqual(h.Info.Kind, "spectral");
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Excitation (nm)");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Emission (nm)");
            testCase.verifyEqual(string(h.Axes.Title.String), "Landscape of sample c");
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "toy (n = 4)")));
            testCase.verifyEqual(string(h.Graphics.Colorbar.Label.String), "Intensity");
            levels = h.Graphics.Contours.LevelList;
            testCase.verifyEqual(numel(levels), 3);
            testCase.verifyTrue(all(levels > h.Info.Range(1) & levels < h.Info.Range(2)));

            moved = patworks.plot.landscape(permute(T, [2 3 1]), Sample=2, SampleMode=3, Visible="off");
            testCase.verifyEqual(moved.Data.Values, reshape(T(2, :, :), 5, 4));
            testCase.verifyEqual(moved.Info.Kind, "image");
            testCase.verifyError(@() patworks.plot.landscape(study, Sample="z", Visible="off"), ...
                'patworks:plot:Sample');
            testCase.verifyError(@() patworks.plot.landscape(T, Sample=9, Visible="off"), ...
                'patworks:plot:Sample');
        end

        function landscapeHandlesUnevenAxesAndRejectsBadInput(testCase)
            Z = magic(4);
            h = patworks.plot.landscape(Z, XAxis=[1 2 4 8], YAxis=1:4, Visible="off");
            testCase.verifyEqual(string(h.Graphics.Image.Type), "surface");
            testCase.verifyEqual(h.Axes.XLim, [0.5 10]);
            testCase.verifyError(@() patworks.plot.landscape("x", Visible="off"), 'patworks:plot:Landscape');
            testCase.verifyError(@() patworks.plot.landscape(Z, XAxis=1:3, Visible="off"), ...
                'patworks:plot:Axis');
            testCase.verifyError(@() patworks.plot.landscape(Z, ColorLimits=[2 1], Visible="off"), ...
                'patworks:plot:ColorLimits');
        end
    end
end

function [purity, perSample] = bruteForcePurity(points, groups, k)
    n = size(points, 1);
    groups = string(groups);
    perSample = zeros(n, 1);
    for i = 1:n
        distance = sqrt(sum((points - points(i, :)).^2, 2));
        distance(i) = Inf;
        [~, order] = sort(distance);
        perSample(i) = mean(groups(order(1:k)) == groups(i));
    end
    purity = mean(perSample);
end

function [result, analytical, query] = linearShapley(testCase)
    % Exact group Shapley values of a known linear model (additive game).
    stream = RandStream('mt19937ar', 'Seed', 21);
    X = randn(stream, 16, 40);
    beta = testCase.Beta;
    background = X(1:12, :);
    rows = X(13:16, :);
    groups = arrayfun(@(k) k:k+9, 1:10:40, 'UniformOutput', false);
    result = patworks.explain.permutationShapley(@(raw) 2 + raw * beta, rows, background, ...
        VariableGroups=groups, VariableGroupNames="band " + string(1:4), NumPermutations=16);
    analytical = zeros(4, 4);
    for g = 1:4
        columns = groups{g};
        analytical(:, g) = (rows(:, columns) - mean(background(:, columns), 1)) * beta(columns);
    end
    query = patworks.SpectralData(rows, Axis=testCase.Axis, AxisName="Wavelength", AxisUnits="nm", ...
        Y=2 + rows * beta, ResponseNames="API", ResponseUnits="mg", SampleID="Q" + string(1:4).');
end

function [f, X, d, beta] = effectModel(testCase)
    stream = RandStream('mt19937ar', 'Seed', 31);
    X = randn(stream, 12, 40);
    beta = testCase.Beta;
    beta(3) = 0.7;
    beta(6) = 0.5;
    f = @(raw) 1 + raw * beta;
    d = patworks.SpectralData(X, Axis=testCase.Axis, AxisName="Wavelength", AxisUnits="nm", ...
        Y=f(X), ResponseNames="API", ResponseUnits="mg");
end
