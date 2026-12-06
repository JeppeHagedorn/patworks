classdef PlotLoadingViewsTest < matlab.unittest.TestCase
    %PlotLoadingViewsTest - patworks.plot.biplot, correlationLoadings and
    %   loadingsHeatmap: numbers against independent computations, models
    %   (PCA, PLS, PLSDA, Pipeline), Parent, and errors. Headless.

    properties
        X        % 30-by-40 spectra (three bands, noise)
        Y        % first band concentration
        Cal      % SpectralData of X with axis and response
        PCA      % PCA, 4 components, fitted on X
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            stream = RandStream('mt19937ar', 'Seed', 11);
            axis = linspace(1000, 1390, 40);
            bands = [exp(-((axis - 1100) / 40).^2); exp(-((axis - 1250) / 60).^2); ...
                exp(-((axis - 1330) / 30).^2)];
            concentrations = 0.2 + rand(stream, 30, 3);
            testCase.X = concentrations * bands + 0.01 * randn(stream, 30, 40);
            testCase.Y = concentrations(:, 1);
            testCase.Cal = patworks.SpectralData(testCase.X, Axis=axis, AxisName="Wavenumber", ...
                AxisUnits="cm-1", Y=testCase.Y, ResponseNames="A", Name="bands");
            testCase.PCA = fit(patworks.decomposition.PCA(NumComponents=4), testCase.X);
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % ---------------------------------------------------------------- biplot
        function biplotReproducesTheRankTwoApproximation(testCase)
            Xc = testCase.X - mean(testCase.X, 1);
            [U, S, V] = svd(Xc, 'econ');
            approximation = U(:, 1:2) * S(1:2, 1:2) * V(:, 1:2).';
            alphas = struct('symmetric', 0.5, 'scores', 1, 'loadings', 0);
            for scaling = ["symmetric", "scores", "loadings"]
                h = patworks.plot.biplot(testCase.PCA, Scaling=scaling, Visible="off");
                testCase.verifyClass(h, 'patworks.plot.Plot');
                testCase.verifyEqual(h.Info.Alpha, alphas.(scaling));
                testCase.verifyEqual(h.Info.Scaling, scaling);
                testCase.verifyEqual(h.Info.Scores * h.Info.Loadings.', approximation, AbsTol=1e-10);
                testCase.verifyEqual(h.Info.SingularValues, diag(S(1:2, 1:2)).', RelTol=1e-10);
                testCase.verifyEqual(reshape(h.Info.ExplainedVariance, 1, []), ...
                    reshape(100 * testCase.PCA.ExplainedVarianceRatio(1:2), 1, []), AbsTol=1e-10);
                testCase.verifyEqual(h.Axes.DataAspectRatio, [1 1 1]);
            end
            % alpha = 1: the points are the scores, the arrows the unit loadings.
            h = patworks.plot.biplot(testCase.PCA, Scaling="scores", Visible="off");
            testCase.verifyEqual(h.Info.Scores, testCase.PCA.XScores(:, 1:2), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.Loadings, testCase.PCA.XLoadings(:, 1:2), AbsTol=1e-12);
            % alpha = 0: the points have unit-length columns.
            h = patworks.plot.biplot(testCase.PCA, Scaling="loadings", Visible="off");
            testCase.verifyEqual(sqrt(sum(h.Info.Scores.^2, 1)), [1 1], AbsTol=1e-12);
        end

        function scoresScalingPreservesSampleDistances(testCase)
            Xc = testCase.X - mean(testCase.X, 1);
            [U, S, V] = svd(Xc, 'econ');
            approximation = U(:, 1:2) * S(1:2, 1:2) * V(:, 1:2).';
            h = patworks.plot.biplot(testCase.PCA, Scaling="scores", Visible="off");
            testCase.verifyEqual(distances(h.Info.Scores), distances(approximation), AbsTol=1e-9);
            % Not so for the other scalings (the PC variances differ).
            other = patworks.plot.biplot(testCase.PCA, Scaling="loadings", Visible="off");
            testCase.verifyGreaterThan(max(abs(distances(other.Info.Scores) - ...
                distances(approximation)), [], 'all'), 1e-3);
        end

        function biplotOfDataMatchesTheCalibrationScores(testCase)
            stored = patworks.plot.biplot(testCase.PCA, Visible="off");
            projected = patworks.plot.biplot(testCase.PCA, testCase.Cal, Visible="off");
            testCase.verifyEqual(projected.Info.Scores, stored.Info.Scores, AbsTol=1e-10);
            n = size(testCase.X, 1);
            testCase.verifyEqual(height(projected.Data), n + 40);
            testCase.verifyEqual(projected.Data.Type(1:n), repmat("sample", n, 1));
            testCase.verifyEqual(projected.Data.Coordinates(n+1:end, :), projected.Info.Loadings);
            % Variables are labelled with their axis values.
            testCase.verifyEqual(projected.Data.Label(n+1), "1000");
        end

        function maxVariablesKeepsTheLargestLoadings(testCase)
            Xc = testCase.X - mean(testCase.X, 1);
            [~, S, V] = svd(Xc, 'econ');
            expectedNorms = sqrt(sum((V(:, 1:2) .* sqrt(diag(S(1:2, 1:2))).').^2, 2));
            [~, order] = sort(expectedNorms, 'descend');
            h = patworks.plot.biplot(testCase.PCA, MaxVariables=5, Visible="off");
            testCase.verifyEqual(h.Info.Selected, sort(order(1:5)));
            testCase.verifyTrue(h.Info.Arrows);
            testCase.verifyEqual(numel(h.Graphics.Variables.UData), 5);
            testCase.verifyEqual(nnz(h.Data.Drawn(h.Data.Type == "variable")), 5);
            testCase.verifyEqual(numel(h.Graphics.VariableLabels), 5);
            % Arrows are the loadings times one display factor.
            testCase.verifyEqual(h.Graphics.Variables.UData(:), ...
                h.Info.LoadingDisplayFactor * h.Info.Loadings(h.Info.Selected, 1), AbsTol=1e-12);

            every = patworks.plot.biplot(testCase.PCA, MaxVariables="all", Visible="off");
            testCase.verifyEqual(every.Info.Selected, (1:40).');
            testCase.verifyFalse(every.Info.Arrows);             % 40 > 30: a faint line
            testCase.verifyClass(every.Graphics.Variables, 'matlab.graphics.chart.primitive.Line');
            testCase.verifyEqual(numel(every.Graphics.Variables.XData), 40);

            points = patworks.plot.biplot(testCase.PCA, MaxVariables=3, ShowArrows=false, Visible="off");
            testCase.verifyClass(points.Graphics.Variables, 'matlab.graphics.chart.primitive.Scatter');
            testCase.verifyError(@() patworks.plot.biplot(testCase.PCA, MaxVariables=0, ...
                Visible="off"), 'patworks:plot:MaxVariables');
        end

        function biplotTakesPlsAndPlsdaXScoresAndLoadings(testCase)
            pls = fit(patworks.regression.PLS(NumComponents=3), testCase.X, testCase.Y);
            h = patworks.plot.biplot(pls, Components=[1 3], Visible="off");
            testCase.verifyEqual(h.Info.Scores * h.Info.Loadings.', ...
                pls.XScores(:, [1 3]) * pls.XLoadings(:, [1 3]).', AbsTol=1e-10);
            testCase.verifyTrue(startsWith(string(h.Axes.XLabel.String), "LV1"));

            iris = patworks.datasets.load("iris");
            plsda = fit(patworks.classification.PLSDA(NumComponents=2), iris);
            g = patworks.plot.biplot(plsda, iris, ColorBy="Class", Labels=true, Visible=false);
            names = string(iris.Info.FeatureNames(:));
            testCase.verifyEqual(g.Data.Label(g.Data.Type == "variable"), names);
            testCase.verifyEqual(numel(g.Graphics.Legend.String), 4);   % 3 classes + variables
            testCase.verifyEqual(numel(g.Graphics.SampleLabels), iris.NumSamples);
            testCase.verifyEqual(string(g.Graphics.VariableLabels(1).Units), "data");
        end

        % --------------------------------------------------- correlation loadings
        function correlationLoadingsAreIndependentCorrelations(testCase)
            h = patworks.plot.correlationLoadings(testCase.PCA, testCase.X, Components=[1 3], ...
                Visible="off");
            T = testCase.PCA.XScores;
            expected = zeros(40, 2);
            components = [1 3];
            for j = 1:40
                for a = 1:2
                    r = corrcoef(testCase.X(:, j), T(:, components(a)));
                    expected(j, a) = r(1, 2);
                end
            end
            testCase.verifyEqual(h.Data.Correlations, expected, AbsTol=1e-12);
            testCase.verifyEqual(h.Data.ExplainedFraction, sum(expected.^2, 2), AbsTol=1e-12);
            testCase.verifyLessThanOrEqual(h.Data.ExplainedFraction, 1 + 1e-12);
            testCase.verifyEqual(h.Info.InnerRadius, sqrt(0.5));
            testCase.verifyEqual(h.Info.OuterRadius, 1);
            testCase.verifyEqual(h.Info.NumOuter, nnz(sum(expected.^2, 2) >= 0.5));
            testCase.verifyEqual(h.Axes.DataAspectRatio, [1 1 1]);
            testCase.verifyEqual(h.Axes.XLim, [-1.05 1.05]);
            testCase.verifyEqual(h.Axes.YLim, [-1.05 1.05]);
            testCase.verifyEqual(h.Graphics.Colorbar.Limits, [0 1]);
            % The circles are drawn at their radii.
            testCase.verifyEqual(max(hypot(h.Graphics.OuterCircle.XData, ...
                h.Graphics.OuterCircle.YData)), 1, AbsTol=1e-12);
            testCase.verifyEqual(max(hypot(h.Graphics.InnerCircle.XData, ...
                h.Graphics.InnerCircle.YData)), sqrt(0.5), AbsTol=1e-12);
            % Highlight "outer": at most 20 labels, all beyond 50 %.
            labelled = h.Data.Highlighted;
            testCase.verifyEqual(nnz(labelled), min(20, h.Info.NumOuter));
            testCase.verifyTrue(all(h.Data.ExplainedFraction(labelled) >= 0.5));
            testCase.verifyEqual(numel(h.Graphics.Labels), nnz(labelled));
        end

        function variablesInTheScoreSpaceLieOnTheOuterCircle(testCase)
            % Exactly rank-2 data: every variable is a combination of the
            % two score vectors, so r1² + r2² = 1 for every variable.
            stream = RandStream('mt19937ar', 'Seed', 3);
            X = rand(stream, 25, 2) * rand(stream, 2, 12);
            pca = fit(patworks.decomposition.PCA(NumComponents=2), X);
            h = patworks.plot.correlationLoadings(pca, X, Visible="off");
            testCase.verifyEqual(h.Data.ExplainedFraction, ones(12, 1), AbsTol=1e-10);

            % A variable equal to a score vector lands at (±1, 0): a
            % centred column orthogonal to the others and with far more
            % variance is exactly the first principal component.
            B = randn(stream, 25, 5);
            B = B - mean(B, 1);
            z = randn(stream, 25, 1);
            z = z - mean(z);
            z = z - B * (B \ z);
            z = 100 * norm(B, 'fro') * z / norm(z);
            Z = [z, B];
            model = fit(patworks.decomposition.PCA(NumComponents=2), Z);
            testCase.verifyEqual(abs(corr1(model.XScores(:, 1), z)), 1, AbsTol=1e-12);
            g = patworks.plot.correlationLoadings(model, Z, Visible="off");
            testCase.verifyEqual(abs(g.Data.Correlations(1, :)), [1 0], AbsTol=1e-10);
            testCase.verifyEqual(g.Data.ExplainedFraction(1), 1, AbsTol=1e-10);
        end

        function correlationLoadingsShowResponsesAndLabels(testCase)
            pls = fit(patworks.regression.PLS(NumComponents=3), testCase.Cal);
            h = patworks.plot.correlationLoadings(pls, testCase.Cal, Highlight=[5 10], Visible="off");
            T = pls.XScores;
            expected = [corrcoef(testCase.Y, T(:, 1)), corrcoef(testCase.Y, T(:, 2))];
            testCase.verifyEqual(h.Info.ResponseCorrelations, expected(1, [2 4]), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.ResponseNames, "A");
            testCase.verifyEqual(find(h.Data.Highlighted).', [5 10]);
            hidden = patworks.plot.correlationLoadings(pls, testCase.Cal, ShowResponses=false, ...
                Highlight="none", ColorBy="none", Visible="off");
            testCase.verifyEmpty(hidden.Info.ResponseCorrelations);
            testCase.verifyEmpty(hidden.Graphics.Labels);
            testCase.verifyEmpty(hidden.Graphics.Colorbar);

            iris = patworks.datasets.load("iris");
            model = fit(patworks.decomposition.PCA(NumComponents=2), iris);
            names = string(iris.Info.FeatureNames(:));
            g = patworks.plot.correlationLoadings(model, iris, Highlight=names(2), Visible="off");
            testCase.verifyEqual(g.Data.Label, names);
            testCase.verifyEqual(find(g.Data.Highlighted), 2);
            testCase.verifyEmpty(g.Info.ResponseCorrelations);       % PCA: no responses
            testCase.verifyError(@() patworks.plot.correlationLoadings(model, iris, ...
                Highlight="nope", Visible="off"), 'patworks:plot:Highlight');

            plsda = fit(patworks.classification.PLSDA(NumComponents=2), iris);
            c = patworks.plot.correlationLoadings(plsda, iris, Visible="off");
            testCase.verifyEqual(size(c.Info.ResponseCorrelations), [3 2]);
            testCase.verifyTrue(all(startsWith(c.Info.ResponseNames, "Class ")));
        end

        % ---------------------------------------------------------------- heatmap
        function heatmapDrawsTheLoadingMatrix(testCase)
            model = fit(patworks.decomposition.PCA(NumComponents=4), testCase.Cal);
            h = patworks.plot.loadingsHeatmap(model, testCase.Cal, Visible="off");
            P = model.XLoadings;
            testCase.verifyEqual(h.Info.Components, 1:4);
            testCase.verifyEqual(h.Graphics.Image.CData, P.', AbsTol=1e-14);
            testCase.verifyEqual(h.Info.Matrix, P.', AbsTol=1e-14);
            m = max(abs(P(:)));
            testCase.verifyEqual(h.Axes.CLim, [-m m], AbsTol=1e-14);
            testCase.verifyEqual(h.Info.ColorLimits, [-m m], AbsTol=1e-14);
            testCase.verifyEqual(h.Graphics.Image.XData, testCase.Cal.Axis([1 end]));
            testCase.verifyEqual(string(h.Axes.YDir), "reverse");
            testCase.verifyEqual(string(h.Graphics.Colorbar.Label.String), "Loading");
            testCase.verifyTrue(startsWith(string(h.Axes.YTickLabel{1}), "PC1"));
            testCase.verifyEqual(h.Axes.Colormap, patworks.plot.internal.divergingMap(), AbsTol=1e-14);

            normalized = patworks.plot.loadingsHeatmap(model, Components=[2 4], ...
                Normalize="component", Visible="off");
            expected = P(:, [2 4]).' ./ max(abs(P(:, [2 4]).'), [], 2);
            testCase.verifyEqual(normalized.Graphics.Image.CData, expected, AbsTol=1e-14);
            testCase.verifyEqual(max(abs(normalized.Info.Matrix), [], 2), [1; 1], AbsTol=1e-14);
            testCase.verifyEqual(normalized.Axes.CLim, [-1 1], AbsTol=1e-14);
            testCase.verifyEqual(normalized.Data.Scale, max(abs(P(:, [2 4])), [], 1).', AbsTol=1e-14);

            pls = fit(patworks.regression.PLS(NumComponents=3), testCase.X, testCase.Y);
            weights = patworks.plot.loadingsHeatmap(pls, Kind="weights", Visible="off");
            testCase.verifyEqual(weights.Graphics.Image.CData, pls.XWeights.', AbsTol=1e-14);
            testCase.verifyError(@() patworks.plot.loadingsHeatmap(model, Kind="weights", ...
                Visible="off"), 'patworks:plot:NoWeights');
        end

        function heatmapShowsAtMostTenComponentsByDefault(testCase)
            model = fit(patworks.decomposition.PCA(NumComponents=12), testCase.X);
            h = patworks.plot.loadingsHeatmap(model, Visible="off");
            testCase.verifyEqual(h.Info.Components, 1:10);
            testCase.verifyEqual(size(h.Graphics.Image.CData), [10 40]);
        end

        % --------------------------------------------------------------- pipeline
        function pipelineMatchesTheBareModelOnPreprocessedData(testCase)
            pipe = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.decomposition.PCA(NumComponents=3)}), testCase.Cal);
            bare = pipe.Steps{end};
            Xs = transform(pipe.Steps{1}, testCase.X);
            viaPipe = patworks.plot.correlationLoadings(pipe, testCase.Cal, Visible="off");
            viaBare = patworks.plot.correlationLoadings(bare, Xs, Visible="off");
            testCase.verifyEqual(viaPipe.Data.Correlations, viaBare.Data.Correlations, AbsTol=1e-12);
            testCase.verifyTrue(viaPipe.Info.Preprocessed);
            testCase.verifyEqual(viaPipe.Data.Axis, testCase.Cal.Axis(:));

            b1 = patworks.plot.biplot(pipe, testCase.Cal, Visible="off");
            b2 = patworks.plot.biplot(bare, Xs, Visible="off");
            testCase.verifyEqual(b1.Info.Scores, b2.Info.Scores, AbsTol=1e-12);
            testCase.verifyEqual(b1.Info.Loadings, b2.Info.Loadings, AbsTol=1e-12);

            m1 = patworks.plot.loadingsHeatmap(pipe, testCase.Cal, Visible="off");
            m2 = patworks.plot.loadingsHeatmap(bare, Visible="off");
            testCase.verifyEqual(m1.Info.Matrix, m2.Info.Matrix, AbsTol=1e-14);
            testCase.verifyEqual(m1.Info.Axis, testCase.Cal.Axis);
        end

        % ----------------------------------------------------------------- parent
        function parentAxesAreUsed(testCase)
            fig = figure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            layout = tiledlayout(fig, 1, 3);
            axesList = [nexttile(layout), nexttile(layout), nexttile(layout)];
            h1 = patworks.plot.biplot(testCase.PCA, Parent=axesList(1));
            h2 = patworks.plot.correlationLoadings(testCase.PCA, testCase.X, Parent=axesList(2));
            h3 = patworks.plot.loadingsHeatmap(testCase.PCA, Parent=axesList(3));
            testCase.verifySameHandle(h1.Axes, axesList(1));
            testCase.verifySameHandle(h2.Axes, axesList(2));
            testCase.verifySameHandle(h3.Axes, axesList(3));
            testCase.verifySameHandle(h1.Figure, fig);
            h1.close();
            testCase.verifyTrue(isgraphics(fig));     % not ours to close
        end

        % ----------------------------------------------------------------- errors
        function errorsAreClear(testCase)
            template = patworks.decomposition.PCA(NumComponents=2);
            unfittedPipe = patworks.Pipeline({patworks.preprocessing.SNV(), template});
            testCase.verifyError(@() patworks.plot.biplot(template, Visible="off"), ...
                'patworks:plot:NotFitted');
            testCase.verifyError(@() patworks.plot.biplot(unfittedPipe, Visible="off"), ...
                'patworks:plot:NotFitted');
            testCase.verifyError(@() patworks.plot.correlationLoadings(template, testCase.X, ...
                Visible="off"), 'patworks:plot:NotFitted');
            testCase.verifyError(@() patworks.plot.loadingsHeatmap(template, Visible="off"), ...
                'patworks:plot:NotFitted');

            testCase.verifyError(@() patworks.plot.biplot(testCase.PCA, Components=[1 5], ...
                Visible="off"), 'patworks:plot:Components');
            testCase.verifyError(@() patworks.plot.biplot(testCase.PCA, Components=[2 2], ...
                Visible="off"), 'patworks:plot:Components');
            testCase.verifyError(@() patworks.plot.correlationLoadings(testCase.PCA, testCase.X, ...
                Components=[2 5], Visible="off"), 'patworks:plot:Components');
            testCase.verifyError(@() patworks.plot.loadingsHeatmap(testCase.PCA, Components=7, ...
                Visible="off"), 'patworks:plot:Components');
            one = fit(patworks.decomposition.PCA(NumComponents=1), testCase.X);
            testCase.verifyError(@() patworks.plot.biplot(one, Visible="off"), ...
                'patworks:plot:Components');
            testCase.verifyError(@() patworks.plot.biplot(testCase.PCA, VariableLabels=["a" "b"], ...
                Visible="off"), 'patworks:plot:VariableLabels');
            testCase.verifyError(@() patworks.plot.biplot(testCase.PCA, Labels=["a" "b"], ...
                Visible="off"), 'patworks:plot:Labels');
        end
    end
end

function D = distances(points)
    % Euclidean distances between the rows of POINTS (no toolbox needed).
    n = size(points, 1);
    D = zeros(n);
    for i = 1:n
        D(:, i) = sqrt(sum((points - points(i, :)).^2, 2));
    end
end

function r = corr1(a, b)
    % Pearson r of two vectors (base MATLAB corrcoef).
    c = corrcoef(a, b);
    r = c(1, 2);
end
