classdef AuditPlotFixesTest < matlab.unittest.TestCase
    %AuditPlotFixesTest - Fixes from the plot, report, plotting and inspector audit
    %   One test per finding. Expected values are closed forms or computed
    %   independently in the test: scores on the scale of their limit, charts
    %   that skip groups without a reference spread, the direction of a
    %   maximised score, the pairing of transferred spectra, numbered set
    %   names, report key values and image links, grey for missing ColorBy
    %   values, annotations and titles of the diagnostic plots, RPD per
    %   response, axes after a width change, legends, bootstrap markers,
    %   cellstr labels and the leverage of test samples in the triage.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Static)
        function d = oneBand()
            % 30 spectra of one band, rows 1-20 calibration and 21-30 test.
            stream = RandStream('mt19937ar', 'Seed', 7);
            n = 30;
            wavelength = 1000:10:1490;
            concentration = linspace(1, 10, n).' + 0.2*randn(stream, n, 1);
            peak = exp(-((wavelength - 1250)/40).^2);
            X = concentration * peak + 0.5 + 0.05*randn(stream, n, numel(wavelength));
            role = repmat("calibration", n, 1);
            role(21:end) = "test";
            samples = table("S" + string(1:n).', role, 'VariableNames', {'SampleID', 'Role'});
            d = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", ...
                AxisUnits="nm", Y=concentration, ResponseNames="API", ResponseUnits="mg", ...
                Samples=samples, Name="one band");
        end
    end

    methods (Test)
        %% patworks.plot
        function scoresOfAWhitenedPCAAreOnTheScaleOfTheLimit(testCase)
            % The limit is built from the unwhitened calibration scores, so
            % the plotted scores must be unwhitened too. Whitened scores
            % (unit variance) all fell far inside the ellipse.
            t = (1:20).';
            X = [10*sin(0.7*t), 8*cos(1.3*t), 3*sin(2.1*t + 1), t/4];
            X(7, :) = X(7, :) + [40 30 0 0];
            model = fit(patworks.decomposition.PCA(NumComponents=2, Whiten=true), X);

            h = patworks.plot.scores(model, X, Visible="off");

            % Independent scores (component signs are arbitrary) and the
            % closed form of 2(n^2-1)/(n(n-2)) F(0.95; 2, n-2).
            n = 20;
            centred = X - mean(X, 1);
            [~, ~, V] = svd(centred, 'econ');
            T = centred * V(:, 1:2);
            t2Limit = (n^2 - 1)/n * ((1 - 0.95)^(-2/(n - 2)) - 1);
            expectedOutside = sum((T / cov(T)) .* T, 2) > t2Limit;
            testCase.assertEqual(find(expectedOutside), 7);

            testCase.verifyEqual(abs(h.Data.PC1), abs(T(:, 1)), AbsTol=1e-9);
            testCase.verifyEqual(abs(h.Data.PC2), abs(T(:, 2)), AbsTol=1e-9);
            testCase.verifyEqual(h.Info.T2Limit, t2Limit, RelTol=1e-8);
            testCase.verifyEqual(h.Data.OutsideLimit, expectedOutside);
            testCase.verifyEqual(h.Info.NumOutside, 1);
        end

        function trajectorySkipsGroupsWithoutAReferenceSpread(testCase)
            % Group B starts with three equal values and group C has one
            % sample: neither has a reference SD. They get no chart instead
            % of stopping the whole plot.
            p = [1; 2; 3; 4; 5; 6; 5; 5; 5; 7; 8; 9; 4];
            batchName = [repmat("A", 6, 1); repmat("B", 6, 1); "C"];
            d = patworks.SpectralData(zeros(13, 1), ...
                Samples=table(batchName, 'VariableNames', {'Batch'}));

            h = patworks.plot.trajectory(p, d, GroupBy="Batch", Chart="shewhart", Visible="off");

            testCase.verifyEqual(h.Info.SkippedGroups, ["B"; "C"]);
            % Group A: reference [1 2 3], so centre 2, SD 1 and limits 2 +/- 3.
            testCase.verifyEqual(h.Info.Target(1), 2, AbsTol=1e-12);
            testCase.verifyEqual(h.Info.ReferenceScale(1), 1, AbsTol=1e-12);
            testCase.verifyTrue(all(isnan(h.Info.Target(2:3))));
            inA = h.Data.Group == "A";
            testCase.verifyEqual(h.Data.Predicted(inA), (1:6).');
            testCase.verifyEqual(h.Data.LowerLimit(inA), repmat(-1, 6, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.UpperLimit(inA), repmat(5, 6, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Alarm(inA), [false; false; false; false; false; true]);
            testCase.verifyTrue(all(isnan(h.Data.LowerLimit(~inA))));
            testCase.verifyFalse(any(h.Data.Alarm(~inA)));
            testCase.verifyEqual(h.Info.NumAlarms, 1);
        end

        function cvCurveMarksTheMaximumOfAMaximisedScore(testCase)
            % Candidate 1 is not the selected one, so its own best count is
            % marked: the highest balanced accuracy, not the lowest.
            results = table([1; 1; 1; 2; 2; 2], [1; 2; 3; 1; 2; 3], ...
                [0.60; 0.70; 0.65; 0.55; 0.90; 0.80], repmat("passed", 6, 1), ...
                'VariableNames', {'PreprocessingCandidate', 'NumComponents', 'MeanScore', 'Status'});
            search = struct('Results', results, 'BestIndex', 5, ...
                'Scoring', "balancedAccuracy", 'Direction', "maximize");

            h = patworks.plot.cvCurve(search, Candidate=1, Visible="off");

            testCase.verifyEqual(h.Info.Chosen, 2);
            testCase.verifyEqual(h.Info.ChosenScore, 0.70);
            testCase.verifyEqual(h.Graphics.ChosenLine.Value, 2);

            search.Direction = "minimize";
            lowest = patworks.plot.cvCurve(search, Candidate=1, Visible="off");
            testCase.verifyEqual(lowest.Info.Chosen, 1);
            testCase.verifyEqual(lowest.Info.ChosenScore, 0.60);
        end

        function transferredMatrixFollowsTheSampleIDPairing(testCase)
            % SECONDARY is stored in another row order and paired by
            % SampleID. A TRANSFERRED matrix is SECONDARY mapped row by row,
            % so it has to be reordered the same way.
            A = (1:5).' * (1:8);
            ids = "S" + string((1:5).');
            shuffled = [3 1 5 2 4];
            primary = patworks.SpectralData(A, SampleIDs=ids);
            secondary = patworks.SpectralData(A(shuffled, :) + 0.5, SampleIDs=ids(shuffled));
            transferred = A(shuffled, :);   % a perfect transfer, in the row order of SECONDARY

            h = patworks.plot.transfer(primary, secondary, transferred, Visible="off");

            testCase.verifyEqual(h.Info.Pairing, "SampleID");
            testCase.verifyEqual(h.Info.RMSBefore, 0.5, AbsTol=1e-12);
            testCase.verifyEqual(h.Info.RMSAfter, 0, AbsTol=1e-12);
            testCase.verifyEqual(h.Info.Reduction, 100, AbsTol=1e-9);
            testCase.verifyEqual(h.Data.RMS, [0.5; 0], AbsTol=1e-12);
        end

        function duplicateSetNamesAreNumbered(testCase)
            % Two sets with the role "test" were drawn as one series each
            % holding every point. They are numbered and keep RMSEP.
            reference1 = [1; 2; 3; 4; 5];
            reference2 = [2; 4; 6; 8];
            setOne = patworks.SpectralData(zeros(5, 3), Y=reference1, ...
                Samples=table(repmat("test", 5, 1), 'VariableNames', {'Role'}), Name="first campaign");
            setTwo = patworks.SpectralData(zeros(4, 3), Y=reference2, ...
                Samples=table(repmat("test", 4, 1), 'VariableNames', {'Role'}), Name="second campaign");
            predicted1 = reference1 + [0.5; -0.5; 0.5; -0.5; 0.5];
            predicted2 = reference2 + [1; -1; 1; -1];

            h = patworks.plot.predicted(predicted1, setOne, setTwo, ...
                Predictions={[], predicted2}, Visible="off");

            testCase.verifyEqual(h.Info.Metrics.Set, ["test (1)"; "test (2)"]);
            testCase.verifyEqual(h.Info.Metrics.Metric, ["RMSEP"; "RMSEP"]);
            testCase.verifyEqual(h.Info.Metrics.N, [5; 4]);
            testCase.verifyEqual(h.Info.Metrics.RMSE, [0.5; 1], AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Set, ...
                [repmat("test (1)", 5, 1); repmat("test (2)", 4, 1)]);
            testCase.assertNumElements(h.Graphics.Points, 2);
            testCase.verifyNumElements(h.Graphics.Points(1).XData, 5);
            testCase.verifyNumElements(h.Graphics.Points(2).XData, 4);
            testCase.verifyEqual(reshape(string(h.Graphics.Legend.String), 1, []), ...
                ["test (1)", "test (2)"]);
        end

        function missingValuesOfAConstantColorByAreGrey(testCase)
            % All present values equal: the samples without a value were
            % drawn in the lowest viridis colour instead of grey.
            d = AuditPlotFixesTest.oneBand();
            colorBy = repmat(2.5, d.NumSamples, 1);   % not an integer: a continuous scale
            colorBy([4 22]) = NaN;
            grey = patworks.plot.internal.missingColor();
            viridisMap = patworks.plotting.internal.colorMap('viridis');

            h = patworks.plot.spectra(d, ColorBy=colorBy, Visible="off");
            drawn = h.Graphics.Lines;
            testCase.assertNumElements(drawn, d.NumSamples);
            for k = [4 22]
                rgb = drawn(k).Color;
                testCase.verifyEqual(rgb(1:3), grey, AbsTol=1e-12);
            end
            rgb = drawn(1).Color;
            testCase.verifyEqual(rgb(1:3), viridisMap(1, :), AbsTol=1e-12);
            testCase.verifyEqual(find(h.Data.ColorMissing), [4; 22]);

            model = fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=2)}), d.role("calibration"));
            bars = patworks.plot.distances(model, d, Statistic="t2", ColorBy=colorBy, Visible="off");
            faceColors = bars.Graphics.Bars.CData;
            testCase.assertSize(faceColors, [d.NumSamples 3]);
            testCase.verifyEqual(faceColors([4 22], :), repmat(grey, 2, 1), AbsTol=1e-12);
            testCase.verifyEqual(faceColors(1, :), viridisMap(1, :), AbsTol=1e-12);
            testCase.verifyEqual(find(bars.Data.ColorMissing), [4; 22]);
        end

        %% patworks.report
        function keyValueKeepsACharValueWhole(testCase)
            % A char value is one value, not one per character.
            r = patworks.report.Report("Key values");
            r.addSection("Setup");
            r.addKeyValue("Instrument", 'NIR-1');

            blocks = r.Sections(1).Blocks;
            block = blocks{1};
            testCase.verifyEqual(block.Names, "Instrument");
            testCase.verifyEqual(block.ValueText, "NIR-1");

            files = r.save(fullfile(temporaryFolder(testCase), "setup.md"));
            md = string(fileread(files.MarkdownFile));
            testCase.verifyTrue(contains(md, "- **Instrument**: NIR-1"));
        end

        function markdownImageLinksWithSpacesAreBracketed(testCase)
            % CommonMark reads a link destination with spaces or
            % parentheses only inside <...>.
            folder = temporaryFolder(testCase);
            r = patworks.report.Report("Links");
            r.addSection("Figures");
            fig = figure(Visible="off");
            ax = axes(fig);
            plot(ax, 1:3, [1 2 3]);
            r.addFigure(fig, Caption="trend");

            files = r.save(fullfile(folder, "run 7 (final).md"));
            md = string(fileread(files.MarkdownFile));
            testCase.verifyTrue(isfile(fullfile(folder, "run 7 (final)-figure-01.png")));
            testCase.verifyTrue(contains(md, "![trend](<run 7 (final)-figure-01.png>)"));

            plain = r.save(fullfile(folder, "plain.md"));
            md = string(fileread(plain.MarkdownFile));
            testCase.verifyTrue(contains(md, "![trend](plain-figure-01.png)"));
        end

        %% patworks.plotting
        function qqAnnotationsFollowTheSortedResiduals(testCase)
            % The points are drawn in order of size; each label must sit at
            % the residual of its own sample.
            residuals = [0.4; -1.2; 2.5; 0.1; -0.3];
            labels = "smp" + string((1:5).');
            qq = patworks.plotting.QQPlot(residuals, Annotations=labels);

            [~, ax] = qq.show(Visible='off');

            texts = findobj(ax, 'Type', 'text');
            shownLabels = strings(numel(texts), 1);
            shownY = NaN(numel(texts), 1);
            for k = 1:numel(texts)
                content = string(texts(k).String);
                if isscalar(content)
                    shownLabels(k) = content;
                    position = texts(k).Position;
                    shownY(k) = position(2);
                end
            end
            for k = 1:numel(labels)
                at = find(shownLabels == labels(k));
                testCase.assertNumElements(at, 1, 'One label per sample is expected.');
                testCase.verifyEqual(shownY(at), residuals(k), AbsTol=1e-12);
            end
        end

        function negativeResponseTitlesShowTheResolvedColumn(testCase)
            % Response=-1 is the last column: "Target 2" of two, never -1.
            R = [-1 3; 0 1; 2 -2; 1 4; 0.5 -1; -2 2];
            offset = 0.1 * [1 -1; -1 1; 1 1; -1 -1; 1 -1; -1 1];

            qq = patworks.plotting.QQPlot(R, Response=-1);
            [~, ax] = qq.show(Visible='off');
            testCase.verifyEqual(string(ax.Title.String), "Normal Q-Q Plot (Target 2)");

            distribution = patworks.plotting.ResidualDistributionPlot(R, Response=-1);
            [~, ax] = distribution.show(Visible='off');
            testCase.verifyEqual(string(ax.Title.String), "Residual Distribution (Target 2)");

            agreement = patworks.plotting.PredictedVsActualPlot(R, R + offset, Response=-1);
            [~, ax] = agreement.show(Visible='off');
            testCase.verifyEqual(string(ax.Title.String), "Predicted vs Actual (Target 2)");
        end

        function existingLegendIsStyledAndBound(testCase)
            % A legend handle was returned as an empty array and left
            % unstyled; it is now styled and gets the click-to-toggle callback.
            fig = figure('Visible', 'off');
            ax = axes(fig);
            curve = plot(ax, 1:3, [1 2 3], 'DisplayName', 'a_b');
            lgd = legend(ax);

            out = patworks.plotting.internal.enableInteractiveLegend(lgd);

            testCase.assertNumElements(out, 1);
            testCase.verifySameHandle(out, lgd);
            testCase.verifyEqual(string(lgd.Interpreter), "none");
            testCase.assertNotEmpty(lgd.ItemHitFcn);
            callback = lgd.ItemHitFcn;
            testCase.verifyEqual(string(curve.Visible), "on");
            callback(lgd, struct('Peer', curve));
            testCase.verifyEqual(string(curve.Visible), "off");
        end

        function legendKeepsClearOfTheMetricsCard(testCase)
            % Plots wrote the card first and then asked for the legend at
            % "best" (or a fixed corner), which only avoids data: the legend
            % could land on the card. Data fill the south-east, so the
            % north-west is the clearest corner unless the card takes it.
            fig = figure('Visible', 'off');
            ax = axes(fig, 'XLim', [0 1], 'YLim', [0 1]);
            plot(ax, 0.75 + 0.2*rand(RandStream('mt19937ar', 'Seed', 3), 50, 1), ...
                0.05 + 0.2*rand(RandStream('mt19937ar', 'Seed', 4), 50, 1), 'o');
            ax.XLim = [0 1];
            ax.YLim = [0 1];

            testCase.verifyEqual(patworks.plot.internal.legendCorner(ax, []), "best");
            testCase.verifyEqual(patworks.plotting.internal.chooseCorner(ax), "northwest");

            corner = patworks.plotting.internal.metricsBox(ax, "card", Location="northwest");
            testCase.verifyNotEqual(patworks.plot.internal.legendCorner(ax, corner), "northwest");
            delete(corner);

            centred = patworks.plotting.internal.metricsBox(ax, "card", Location="north");
            testCase.verifyFalse(startsWith(patworks.plot.internal.legendCorner(ax, centred), "north"), ...
                "A centred card at the top leaves both top corners to itself");
        end

        function bootstrapIntervalsExcludingZeroAreMarked(testCase)
            % Without a threshold, Highlight marks the variables whose
            % interval excludes zero: here variables 1 (above) and 2 (below).
            original = [0.5; -0.4; 0.1; 0.0; 0.3; -0.2];
            halfWidth = [0.2; 0.1; 0.3; 0.1; 0.35; 0.5];
            block = struct('Original', original, 'Lower', original - halfWidth, ...
                'Upper', original + halfWidth);
            results = struct('RegressionCoefficients', block, 'Confidence', 0.95, ...
                'Method', "percentile", 'NumValid', 100);

            h = patworks.plotting.plotBootstrapCI(results, "reg", Visible="off");
            points = h.Markers{1};
            testCase.assertNumElements(points, 1);
            testCase.verifyEqual(points.XData, [1 2]);
            testCase.verifyEqual(points.YData, [0.5 -0.4], AbsTol=1e-12);

            plain = patworks.plotting.plotBootstrapCI(results, "reg", Highlight=false, Visible="off");
            testCase.verifyEmpty(plain.Markers{1});

            results.Scores = block;
            byScore = patworks.plotting.plotBootstrapCI(results, "scores", Visible="off");
            testCase.verifyEmpty(byScore.Markers{1});
        end

        function innerRelationsAcceptCellstrColorBy(testCase)
            % A cellstr ColorBy expanded the colour struct into an array.
            T = (-2:2).';
            U = 2*T;
            inner = patworks.plotting.InnerRelationsPlot(T, U, ColorBy={'A'; 'B'; 'A'; 'B'; 'A'});

            [~, ax] = inner.show(Visible='off');

            groupA = findobj(ax, 'Type', 'scatter', 'DisplayName', 'Calibration - A');
            groupB = findobj(ax, 'Type', 'scatter', 'DisplayName', 'Calibration - B');
            testCase.assertNumElements(groupA, 1);
            testCase.assertNumElements(groupB, 1);
            testCase.verifyEqual(sort(groupA.XData(:)), [-2; 0; 2]);
            testCase.verifyEqual(sort(groupB.XData(:)), [-1; 1]);
        end

        function triageLeverageOfTestSamplesIsTheHatValue(testCase)
            % The leverage of a test sample is 1/n + t'(T'T)^-1 t for the
            % centred calibration scores T. It was taken from the reduced
            % T^2 (already divided by its limit) with a fixed factor.
            [X, y] = triageSpectra(1:24);
            [Xnew, ynew] = triageSpectra(0.5 + (2:4:22));
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);

            triage = patworks.plotting.OutlierTriagePlot(model, X, y, XTest=Xnew, YTest=ynew);

            n = 24;
            numComponents = 2;
            Tcal = model.XScores - mean(model.XScores, 1);
            Tnew = transform(model, Xnew);
            hatValue = 1/n + sum((Tnew / (Tcal.' * Tcal)) .* Tnew, 2);
            testCase.assertLessThan(hatValue, 0.95);
            errorVariance = sum((y - predict(model, X)).^2) / (n - numComponents - 1);
            residual = ynew - predict(model, Xnew);
            expectedStudentized = abs(residual) ./ sqrt(errorVariance * (1 + hatValue));

            tbl = triage.TriageTable;
            inTest = tbl.Cohort == "test";
            testCase.assertEqual(nnz(inTest), 6);
            testCase.verifyEqual(tbl.AbsStudentizedY(inTest), expectedStudentized, RelTol=1e-8);
            % A test sample is not in the fit, so it has no Cook's distance.
            testCase.verifyTrue(all(isnan(tbl.NormalizedCooksD(inTest))));
            stats = patworks.diagnostics.internal.outlierTriage(model, X, y, XTest=Xnew, YTest=ynew).Statistics;
            testCase.verifyEqual(stats.Leverage(end-5:end), hatValue, RelTol=1e-10);
        end

        %% patworks.inspector
        function rpdIsAveragedPerResponse(testCase)
            % Two responses at levels 10 and 1000: the SD pooled over both
            % columns was dominated by the level difference.
            t = linspace(-1, 1, 30).';
            X = [t, t.^2, sin(3*t), cos(2*t), t.^3];
            Y = [10 + t + 0.05*sin(17*t), 1000 + 2*t.^2 + 0.05*cos(13*t)];
            model = fit(patworks.regression.PLS(NumComponents=3), X, Y);

            S = patworks.inspector.summarizeWorkflow(model, X, Y);

            P = predict(model, X);
            rmsePerResponse = sqrt(mean((P - Y).^2, 1));
            testCase.assertGreaterThan(rmsePerResponse, 0);
            expected = mean(std(Y, 0, 1) ./ rmsePerResponse);
            testCase.verifyEqual(S.Performance.Calibration.RPD, expected, RelTol=1e-9);
        end

        function selectorAfterAWidthChangeFallsBackToIndices(testCase)
            % PCA turns nine wavelengths into three scores; the selector
            % mask then has three entries and must not index the nine axis
            % values (it returned the first and third wavelength).
            sampleRows = (1:32).';
            X = sin(sampleRows*(1:9)/11) + cos(sampleRows*(1:9)/17) + ...
                0.02*sin(sampleRows.^2*(1:9)/13);
            y = 2*X(:, 2) - X(:, 7);
            model = fit(patworks.Pipeline({ ...
                patworks.decomposition.PCA(NumComponents=3), ...
                patworks.preprocessing.IndexSelector(Features=[1 3]), ...
                patworks.regression.PLS(NumComponents=1)}), X, y);

            inspector = patworks.inspector.PLSInspector(model, X, y, Axis=900:10:980);

            testCase.verifySize(inspector.getPreprocessedData(), [32 2]);
            testCase.verifyEqual(inspector.getPreprocessedXAxis(), [1 2]);
        end

        function innerRelationsPlotAcceptsCellstrAnnotations(testCase)
            % Cellstr labels expanded the settings struct into an array.
            sampleRows = (1:36).';
            channels = 1:8;
            X = cos(pi*(sampleRows - 0.5)*channels/36) + channels;
            y = [2*X(:, 1) + 0.4*X(:, 3), X(:, 2) - 0.2*X(:, 5)];
            model = fit(patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=3, Scale=false)}), X, y);
            inspector = patworks.inspector.PLSInspector(model, X, y);
            labels = cellstr("s" + string(sampleRows));

            [fig, ~, shown] = inspector.createInnerRelationsPlot(AnnotateBy=labels, Visible="off");

            testCase.verifyTrue(isgraphics(fig, 'figure'));
            plotted = shown.getData();
            testCase.verifyEqual(plotted.Calibration.Annotations, "s" + string(sampleRows));
        end

        function preprocessingInspectorKeepsCellstrLabelsInOneDataset(testCase)
            % Cellstr labels made the training set a struct array with one
            % element per sample.
            t = (1:6).';
            X = [t, t.^2, 10 - t, sin(t)] + 5;
            fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV()}), X);
            labels = {'low'; 'low'; 'mid'; 'mid'; 'high'; 'high'};

            inspector = patworks.inspector.PreprocessingInspector(fitted, X, labels);

            trainSet = inspector.Datasets.train;
            testCase.assertNumElements(trainSet, 1);
            testCase.verifyEqual(trainSet.Y, labels);
            testCase.verifyEqual(trainSet.X, X);
            counts = inspector.NumSamples;
            testCase.verifyEqual(counts.train, 6);
        end
    end
end

function folder = temporaryFolder(testCase)
    fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
    folder = string(fixture.Folder);
end

function [X, y] = triageSpectra(t)
    % Two overlapping bands on ten channels with a small deterministic
    % disturbance; y depends on both concentrations.
    t = reshape(t, [], 1);
    channel = 1:10;
    c1 = 1 + 0.5*sin(0.9*t) + t/24;
    c2 = 2 + cos(1.7*t);
    X = c1 * exp(-((channel - 3)/2).^2) + c2 * exp(-((channel - 7)/2).^2) + ...
        0.02*sin(1.3*t*channel);
    y = 3*c1 - c2 + 0.05*cos(2.3*t);
end
