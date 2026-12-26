classdef Audit121PlottingTest < matlab.unittest.TestCase
    %Audit121PlottingTest - Fixes in the patworks.plotting classes after 1.2.0
    %   Legends, colours and data tips of spectral stacks, the sweet-spot
    %   count of the screening plot, linked selection with InfluenceExplorer,
    %   percent labels, qualitative colormaps, markers beyond ten categories,
    %   the stems of the paired comparison and limit lines inside the axes.
    %   Expected values are the inputs of each test, closed forms or
    %   enumerations; graphics are read from their properties.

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
        function Y = waves(count)
            % COUNT distinct smooth spectra on the axis 1:50.
            rows = (1:count).';
            Y = 1 + rows/count + sin((1:50)/8 + rows/10);
        end

        function ax = newAxes()
            ax = axes(figure('Visible', 'off'));
        end

        function labels = firstOnly(name, count)
            % The labels an overlay of cohorts gives: one name, the rest blank.
            labels = repmat("", count, 1);
            labels(1) = name;
        end

        function names = legendNames(ax)
            names = strings(1, 0);
            if ~isempty(ax.Legend)
                names = reshape(string(ax.Legend.String), 1, []);
            end
        end

        function names = displayNames(ax)
            names = string(get(findall(ax, '-property', 'DisplayName'), {'DisplayName'}));
        end

        function lines = cardLines(ax)
            % The lines of the summary box, one string each.
            card = findall(ax, 'Tag', 'PATworksMetricsBox');
            lines = strtrim(splitlines(strjoin(string(card.String), newline)));
        end

        function name = shortMarker(marker)
            % MATLAB returns the long names of some markers.
            name = replace(string(marker), ["square" "diamond" "pentagram" "hexagram"], ...
                ["s" "d" "p" "h"]);
        end
    end

    methods
        function verifyInView(testCase, ax, lines)
            % Every constant line lies strictly inside the limits it crosses.
            testCase.assertNotEmpty(lines);
            for k = 1:numel(lines)
                limits = ax.YLim;
                if lower(string(lines(k).InterceptAxis)) == "x"
                    limits = ax.XLim;
                end
                testCase.verifyGreaterThan(lines(k).Value, limits(1));
                testCase.verifyLessThan(lines(k).Value, limits(2));
            end
        end

        function verifyFramed(testCase, limits, values)
            % The values lie strictly inside the limits and fill more than
            % 60 % of them (a frame padded by 8 % on each side: 86 %).
            testCase.verifyGreaterThan(min(values), limits(1));
            testCase.verifyLessThan(max(values), limits(2));
            testCase.verifyGreaterThan((max(values) - min(values))/diff(limits), 0.6);
        end
    end

    methods (Test)
        %% Spectral stacks
        function blankLabelsMakeNoLegend(testCase)
            % A blank name names nothing, in stacks of either size. Above 16
            % spectra each line was listed as "data1", "data2", ...
            for count = [10 60]
                plotObject = patworks.plotting.SpectraPlot(1:50, testCase.waves(count), ...
                    Labels=repmat("", count, 1));
                [~, ax] = plotObject.show(Visible="off");
                testCase.verifyEmpty(ax.Legend);
            end

            X = testCase.waves(60);
            pipeline = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=1)}), X, X(:, 5) - X(:, 30));
            inspector = patworks.inspector.PreprocessingInspector(pipeline, X);
            testCase.addTeardown(@() inspector.closeFigures());
            figures = struct2cell(inspector.inspect(Visible="off"));
            testCase.assertNotEmpty(figures);
            for k = 1:numel(figures)
                testCase.verifyEmpty(findall(figures{k}, 'Type', 'legend'));
            end
        end

        function cohortEntriesSurviveEveryRenderOrder(testCase)
            % Two cohorts in one axes, each with its name on the first
            % spectrum only: the legend is the two names, whichever of the
            % stacks is above 16 spectra.
            for counts = [60 10 60; 30 60 10]
                ax = testCase.newAxes();
                names = ["Train" "Test"];
                for k = 1:2
                    plotObject = patworks.plotting.SpectraPlot(1:50, testCase.waves(counts(k)), ...
                        Labels=testCase.firstOnly(names(k), counts(k)));
                    plotObject.render(ax);
                end
                testCase.verifyEqual(numel(findobj(ax, 'Type', 'line')), sum(counts));
                testCase.verifyEqual(testCase.legendNames(ax), names);
            end

            % An unnamed stack adds no entries, before or after a named one.
            blank = patworks.plotting.SpectraPlot(1:50, testCase.waves(60), Labels=repmat("", 60, 1));
            named = patworks.plotting.SpectraPlot(1:50, testCase.waves(10), ...
                Labels=testCase.firstOnly("Test", 10));
            ax = testCase.newAxes();
            blank.render(ax);
            named.render(ax);
            testCase.verifyEqual(testCase.legendNames(ax), "Test");
            ax = testCase.newAxes();
            named.render(ax);
            blank.render(ax);
            testCase.verifyEqual(testCase.legendNames(ax), "Test");

            % Nor does a stack of either size coloured by a value: it has a
            % colorbar, and makes no legend when the axes have none.
            for count = [10 60]
                valued = patworks.plotting.SpectraPlot(1:50, testCase.waves(count), ...
                    ColorBy=(1:count).');
                ax = testCase.newAxes();
                named.render(ax);
                valued.render(ax);
                testCase.verifyEqual(testCase.legendNames(ax), "Test");
                testCase.verifyNumElements(findall(ax.Parent, 'Type', 'colorbar'), 1);
                ax = testCase.newAxes();
                valued.render(ax);
                testCase.verifyEmpty(ax.Legend);
                named.render(ax);
                testCase.verifyEqual(testCase.legendNames(ax), "Test");
            end
        end

        function envelopeKeepsItsLegendRule(testCase)
            % The envelope is listed beside a small stack, not beside the
            % named entries of a large one.
            large = patworks.plotting.SpectraPlot(1:50, testCase.waves(60), ...
                Labels=testCase.firstOnly("Train", 60), ShowEnvelope=true);
            [~, ax] = large.show(Visible="off");
            testCase.verifyEqual(testCase.legendNames(ax), "Train");

            small = patworks.plotting.SpectraPlot(1:50, testCase.waves(10), ShowEnvelope=true);
            [~, ax] = small.show(Visible="off");
            testCase.verifyTrue(any(contains(testCase.legendNames(ax), "1 SD")));
        end

        function letterColoursDrawAbove16Spectra(testCase)
            % Color="k" failed in the path for more than 16 spectra.
            plotObject = patworks.plotting.SpectraPlot(1:50, testCase.waves(20));
            [~, ax] = plotObject.show(Visible="off", Color="k");
            lines = findobj(ax, 'Type', 'line');
            testCase.assertNumElements(lines, 20);
            testCase.verifyEqual(vertcat(lines.Color), zeros(20, 3));

            [~, ax] = plotObject.show(Visible="off", Color="none");
            lines = findobj(ax, 'Type', 'line');
            testCase.assertNumElements(lines, 20);
            testCase.verifyEqual(string(lines(1).Color), "none");
        end

        function batchTipsReadTheirOwnRender(testCase)
            % Line 45 of the first stack was given the name of the last
            % sample of the second one.
            first = testCase.waves(60);
            fig = figure('Visible', 'off');
            ax = axes(fig);
            firstPlot = patworks.plotting.SpectraPlot(1:50, first, Labels="A" + (1:60));
            firstPlot.render(ax);
            secondPlot = patworks.plotting.SpectraPlot(1:50, 2*testCase.waves(30), Labels="B" + (1:30));
            secondPlot.render(ax);
            lines = flipud(findobj(ax, 'Type', 'line'));
            testCase.assertNumElements(lines, 90);
            testCase.assertEqual(reshape(lines(45).YData, 1, []), first(45, :));

            cursor = datacursormode(fig);
            tip = cursor.UpdateFcn;
            lines45 = string(tip([], struct('Position', [3 0.5], 'Target', lines(45))));
            testCase.verifyEqual(reshape(lines45, 1, []), ...
                ["Spectrum: A45" "Coordinate: 3" "Intensity: 0.5"]);
            lines61 = string(tip([], struct('Position', [3 0.5], 'Target', lines(61))));
            testCase.verifyEqual(lines61(1), "Spectrum: B1");

            % Groups and values are read from the line too.
            grouped = patworks.plotting.SpectraPlot(1:50, testCase.waves(20), ...
                ColorBy=repmat(["low"; "high"], 10, 1));
            grouped.render(ax);
            valued = patworks.plotting.SpectraPlot(1:50, testCase.waves(18), ...
                ColorBy=(1:18).' + 0.25, ColorbarLabel="Extract");
            valued.render(ax);
            lines = flipud(findobj(ax, 'Type', 'line'));
            testCase.assertNumElements(lines, 128);
            groupTip = string(tip([], struct('Position', [1 1], 'Target', lines(92))));
            testCase.verifyEqual(groupTip(end), "Group: high");
            valueTip = string(tip([], struct('Position', [1 1], 'Target', lines(113))));
            testCase.verifyEqual(valueTip(end), "Extract: 3.25");
        end

        %% Screening
        function cardCountsWithTheDrawnLimits(testCase)
            % Six models counted by hand. Inside 1.05 and 1.25: models 1 and
            % 3 (also the Pareto front). Inside 1.2 and 2: models 1 to 5.
            result = screeningResult();

            standard = patworks.plotting.ScreeningRatioPlot(result);
            [~, ax] = standard.show(Visible="off");
            testCase.verifySubstring(join(testCase.cardLines(ax)), "(2 sweet-spot)");
            testCase.verifyEqual(standard.getData().SweetSpot, result.Models.InSweetSpot);

            wide = patworks.plotting.ScreeningRatioPlot(result, MaxRatio=2, RMSECVLimit=1.2);
            [~, ax] = wide.show(Visible="off");
            testCase.verifySubstring(join(testCase.cardLines(ax)), "(5 sweet-spot)");
            testCase.verifyEqual(wide.getData().SweetSpot, [true; true; true; true; true; false]);
            testCase.verifyEqual(wide.getData().InSweetSpot, result.Models.InSweetSpot);

            % No model at or below a ratio of 1: the Pareto models within
            % the RMSECV limit, as screenPLS counts them.
            none = patworks.plotting.ScreeningRatioPlot(result, MaxRatio=1);
            testCase.verifyEqual(find(none.getData().SweetSpot), [1; 3]);
            none = patworks.plotting.ScreeningRatioPlot(result, MaxRatio=1, RMSECVLimit=1.02);
            testCase.verifyEqual(find(none.getData().SweetSpot), 1);
        end

        %% Linked selection
        function influenceExplorerLinks(testCase)
            [model, X, Xnew] = componentModel();
            explorer = patworks.plotting.InfluenceExplorer(model, X, XTest=Xnew);
            testCase.addTeardown(@() delete(explorer));
            latent = patworks.plotting.LatentDiagnosticsPlot(model, X, XTest=Xnew);
            testCase.addTeardown(@() delete(latent));
            link = patworks.plotting.linkSelections({explorer, latent});
            testCase.addTeardown(@() delete(link));

            explorer.selectSamples("calibration", [3 7]);
            testCase.verifyEqual([latent.Selection.OriginalRow], [3 7]);
            latent.selectSamples("calibration", [9 2]);
            testCase.verifyEqual([explorer.Selection.OriginalRow], [9 2]);
            latent.selectSamples(struct('Cohort', {"calibration", "test"}, 'OriginalRow', {5, 2}));
            testCase.verifyEqual([explorer.Selection.Cohort], ["calibration" "test"]);
            testCase.verifyEqual([explorer.Selection.OriginalRow], [5 2]);
            testCase.verifyEqual(explorer.exportSelected().RawSpectra, [X(5, :); Xnew(2, :)]);
            latent.selectSamples(struct('Cohort', {}, 'OriginalRow', {}));
            testCase.verifyEmpty(explorer.Selection);
        end

        function influenceExplorerNamesItsSamples(testCase)
            [model, X, Xnew] = componentModel();
            explorer = patworks.plotting.InfluenceExplorer(model, X(1:5, :), ...
                OriginalRows=[50 12 90 7 21], IncludedRows=[4 2], ...
                SampleIDs=["A" "B" "C" "D" "E"], XTest=Xnew(1:2, :), TestSampleIDs=["T1" "T2"]);
            testCase.addTeardown(@() delete(explorer));

            testCase.verifyEqual(explorer.getSampleMap(), table( ...
                ["calibration"; "calibration"; "test"; "test"], ["D"; "B"; "T1"; "T2"], ...
                [7; 12; 1; 2], [4; 2; 1; 2], [1; 2; 1; 2], 'VariableNames', ...
                {'Cohort', 'SampleID', 'OriginalRow', 'InputRow', 'CohortRow'}));

            explorer.selectSamples(struct('Cohort', "test", 'OriginalRow', 2));
            testCase.verifyEqual(explorer.Selection.SampleID, "T2");
            % An excluded row, an absent cohort and a struct without rows.
            testCase.verifyError(@() explorer.selectSamples( ...
                struct('Cohort', "calibration", 'OriginalRow', 50)), ...
                'patworks:plotting:UnknownInfluenceSample');
            testCase.verifyError(@() explorer.selectSamples( ...
                struct('Cohort', "validation", 'OriginalRow', 1)), ...
                'patworks:plotting:UnknownInfluenceSample');
            testCase.verifyError(@() explorer.selectSamples(struct('Cohort', "test")), ...
                'patworks:plotting:DiagnosticSelection');
            testCase.verifyEqual(explorer.Selection.SampleID, "T2");
        end

        %% Colours
        function qualitativeMapsTakeConsecutiveColours(testCase)
            % The three groups took rows 1, 4 and 7 of the ten colours.
            tab10 = [78 121 167; 242 142 43; 89 161 79]/255;
            for name = ["tab10" "tableau10" "Tab10"]
                colors = patworks.plotting.getColorsFromLabels(["A"; "B"; "C"], name);
                testCase.verifyEqual(colors, [tab10 ones(3, 1)], AbsTol=1e-15);
            end
            vega10 = patworks.plotting.internal.colorMap("vega10");
            colors = patworks.plotting.getColorsFromLabels("L" + (11:21).', "vega10");
            testCase.verifyEqual(colors(:, 1:3), vega10([1:10 1], :));

            % A continuous map is still read at 0, 1/3 and 2/3 of its length.
            viridis = patworks.plotting.internal.colorMap("viridis");
            colors = patworks.plotting.getColorsFromLabels(["A"; "B"; "C"], "viridis");
            testCase.verifyEqual(colors(:, 1:3), viridis([1 86 171], :));
        end

        %% Paired comparison
        function stemsAreTwoLines(testCase)
            % 400 splits of one sample each: the change of a split is
            % |B| - |A| for observed values of zero. One line per colour.
            count = 400;
            change = linspace(-0.4, 0.5, count).';
            change = change(mod(7*(0:count-1).', count) + 1);   % unsorted
            predictionA = ones(count, 1);
            predictionB = 1 + change;
            split = (1:count).';
            appearances = table(repmat("y", count, 1), true(count, 1), split, "S" + split, ...
                zeros(count, 1), predictionA, predictionB, ones(count, 1), 'VariableNames', ...
                {'Response', 'Included', 'Split', 'SampleID', 'Observed', ...
                'PredictionA', 'PredictionB', 'Weight'});
            rmseB = sqrt(mean(predictionB.^2));
            summary = table("y", count, 1, rmseB, rmseB - 1, 'VariableNames', ...
                {'Response', 'Pairs', 'RMSE_A', 'RMSE_B', 'DeltaRMSE'});
            result = struct('Appearances', appearances, 'Summary', summary, ...
                'ByBatch', table(), 'BySpecimen', table(), 'ModelNames', ["one" "two"]);

            [~, view] = patworks.plotting.plotPairedModelComparison(result, ...
                Level="split", Visible="off");

            stems = findall(view.DifferenceAxes, 'Type', 'line');
            testCase.assertNumElements(stems, 2);
            points = zeros(2, 0);
            for k = 1:2
                x = reshape(stems(k).XData, 3, []);
                y = reshape(stems(k).YData, 3, []);
                testCase.verifyEqual(x(1, :), zeros(1, size(x, 2)));
                testCase.verifyTrue(all(isnan(x(3, :))));
                testCase.verifyEqual(y(1, :), y(2, :));
                testCase.verifyEqual(numel(unique(sign(x(2, :)))), 1);
                expectedColor = [78 121 167]/255;
                if x(2, 1) > 0
                    expectedColor = [242 142 43]/255;
                end
                testCase.verifyEqual(stems(k).Color(1:3), expectedColor, AbsTol=1e-12);
                points = [points, [y(2, :); x(2, :)]]; %#ok<AGROW>
            end
            points = sortrows(points.');
            testCase.verifyEqual(points(:, 1), (1:count).');
            testCase.verifyEqual(points(:, 2), sort(change), AbsTol=1e-12);
        end

        %% Percent labels
        function percentLabelsKeepTheirDigits(testCase)
            % 99.9 % was printed as "100%", 97.5 % as "98%".
            [~, ax] = patworks.plotting.ExplainedVariancePlot([0.90 0.085 0.0142], ...
                Threshold=0.999).show(Visible="off");
            testCase.verifyTrue(any(testCase.legendNames(ax) == "99.9% Threshold"));
            testCase.verifySubstring(join(testCase.cardLines(ax)), ">=99.9% at #3");
            [~, ax] = patworks.plotting.ExplainedVariancePlot([0.90 0.085 0.0142], ...
                Threshold=0.95).show(Visible="off");
            testCase.verifyTrue(any(testCase.legendNames(ax) == "95% Threshold"));

            t = (1:20).';
            [~, ax] = patworks.plotting.ScoresPlot([sin(t) cos(1.7*t)], ...
                ConfidenceEllipse=0.975).show(Visible="off");
            testCase.verifyTrue(any(testCase.displayNames(ax) == "97.5% Confidence Ellipse"));

            [model, X, y] = triageModel();
            triage = patworks.plotting.OutlierTriagePlot(model, X, y, Confidence=0.999);
            [~, ax] = triage.show(Visible="off");
            testCase.verifySubstring(string(ax.XLabel.String), "T^2_{99.9%}");
            testCase.verifySubstring(string(ax.YLabel.String), "Q_{99.9%}");
            % The lines of the card ran into each other here and below.
            lines = testCase.cardLines(ax);
            testCase.assertNumElements(lines, 2);
            testCase.verifyEqual(lines(1), "Samples: 24 | Conf: 99.9%");

            space = struct('JointProbability', [0.2; 0.99; 0.4], 'MinProbability', 0.975, ...
                'PlotFactors', "Temperature", 'PlotFactorUnits', "C", 'Axis1', [20; 30; 40], ...
                'Axis2', [], 'Mode', "scatter", 'ResponseNames', "Purity", 'NumSimulations', 100, ...
                'DesignSpaceFraction', 1/3, 'BestOperatingPoint', struct('JointProbability', 0.99));
            [~, ax] = patworks.plotting.plotDesignSpace(space, Visible="off");
            testCase.verifyTrue(any(testCase.legendNames(ax) == "Min Reliability (97.5%)"));
            testCase.verifyEqual(testCase.cardLines(ax), ...
                ["CQAs: 1 | MC: 100"; "P >= 97.5%: 33.3% of grid"; "Max P: 99.0%"]);
        end

        %% Markers
        function markersCycleBeyondTenCategories(testCase)
            % docs/VISUAL_STYLE.md: beyond ten categories, where the colours
            % repeat, the markers differ. The default marker counted as an
            % explicit one, so categories 1 and 11 looked the same.
            groups = repelem(compose("G%02d", (1:12).'), 2);
            values = (1:24).';
            cycle = string(patworks.plotting.Style.CycleMarkers);
            for kind = ["predicted" "distances"]
                for given = [false true]
                    options = {'ColorBy', groups};
                    marker = "o";
                    if given
                        options = {'ColorBy', groups, 'Marker', "s"};
                        marker = "s";
                    end
                    if kind == "predicted"
                        plotObject = patworks.plotting.PredictedVsActualPlot(values, values + 1, options{:});
                    else
                        plotObject = patworks.plotting.DistancesPlot(values, options{:});
                    end
                    testCase.verifyEqual(string(plotObject.Marker), marker);
                    [~, ax] = plotObject.show(Visible="off");
                    series = findobj(ax, 'Type', 'scatter');
                    testCase.assertNumElements(series, 12);
                    for k = 1:12
                        shown = series(endsWith(string({series.DisplayName}), compose("G%02d", k)));
                        testCase.assertNumElements(shown, 1);
                        expected = "s";
                        if ~given
                            expected = cycle(mod(k - 1, numel(cycle)) + 1);
                        end
                        testCase.verifyEqual(testCase.shortMarker(shown.Marker), expected);
                    end
                end
            end

            % Up to ten categories the colours suffice.
            few = patworks.plotting.DistancesPlot(values, ColorBy=repelem(["A"; "B"], 12));
            [~, ax] = few.show(Visible="off");
            series = findobj(ax, 'Type', 'scatter');
            testCase.verifyEqual(string({series.Marker}), ["o" "o"]);
        end

        %% Limit lines beyond the data
        function distanceLimitsAreInView(testCase)
            ax = testCase.newAxes();
            first = patworks.plotting.DistancesPlot([1 2 1.5], X=[0.1 0.3 0.2], ConfidenceLines=[1 5]);
            first.render(ax);
            testCase.verifyInView(ax, findall(ax, 'Tag', 'PATworksDistanceXLimit'));
            testCase.verifyInView(ax, findall(ax, 'Tag', 'PATworksDistanceYLimit'));

            % A second cohort beyond the first frame extends the axes and
            % repeats neither line; a limit of its own gets a line.
            second = patworks.plotting.DistancesPlot([9 2 3], X=[4 0.5 0.6], ConfidenceLines=[1 5]);
            second.render(ax);
            testCase.verifyGreaterThan(ax.XLim(2), 4);
            testCase.verifyGreaterThan(ax.YLim(2), 9);
            testCase.verifyNumElements(findall(ax, 'Tag', 'PATworksDistanceXLimit'), 1);
            testCase.verifyNumElements(findall(ax, 'Tag', 'PATworksDistanceYLimit'), 1);
            third = patworks.plotting.DistancesPlot([1 2 3], X=[1 2 3], ConfidenceLines=[6 5]);
            third.render(ax);
            lines = findall(ax, 'Tag', 'PATworksDistanceXLimit');
            testCase.verifyEqual(sort([lines.Value]), [1 6]);
            testCase.verifyInView(ax, lines);
        end

        function residualBandIsInView(testCase)
            % The population SD of +/-1 is 1: a 3 SD band ends at +/-3.
            plotObject = patworks.plotting.YResidualsPlot([1; -1; 1; -1], AddConfidenceBand=3);
            [~, ax] = plotObject.show(Visible="off");
            lines = findall(ax, 'Type', 'constantline');
            testCase.verifyEqual(sort([lines.Value]), [-3 0 3], AbsTol=1e-12);
            testCase.verifyInView(ax, lines);
        end

        function triageLimitsAreInView(testCase)
            % At 99.9 % every reduced statistic is below 0.5.
            [model, X, y] = triageModel();
            triage = patworks.plotting.OutlierTriagePlot(model, X, y, Confidence=0.999);
            testCase.assertLessThan(triage.TriageTable.ReducedT2, 0.9);
            testCase.assertLessThan(triage.TriageTable.ReducedQ, 0.9);
            [~, ax] = triage.show(Visible="off");
            lines = findall(ax, 'Type', 'constantline');
            testCase.assertNumElements(lines, 2);
            testCase.verifyInView(ax, lines);

            % There and back: the 3-D view sets its own limits.
            triage.setViewMode("3d");
            triage.setViewMode("2d");
            testCase.verifyInView(ax, findall(ax, 'Type', 'constantline'));
        end

        function linkedDiagnosticLimitsAreInView(testCase)
            [model, X] = componentModel();
            latent = patworks.plotting.LatentDiagnosticsPlot(model, X, Confidence=0.999);
            testCase.addTeardown(@() delete(latent));
            [~, ax] = latent.show(Visible="off");
            % These percentile limits never exceed the largest calibration
            % value, so the lines alone cannot leave the axes. The frame can
            % go wrong: axes widened for one component count must follow the
            % values of the next. From 3 to 1 components the largest Q rises
            % from 10.9 to 18.8 and the largest T2 falls from 7.7 to 3.9.
            calibration = latent.getData().Calibration;
            rows = (1:size(X, 1)).';
            for component = [3 1 2]
                latent.setComponent(component);
                q = calibration.Q(:, component);
                t2 = calibration.T2(:, component);
                shown = {t2, q; rows, q; rows, t2};
                for panel = 1:3
                    testCase.verifyInView(ax(panel), findall(ax(panel), 'Type', 'constantline'));
                    testCase.verifyFramed(ax(panel).XLim, shown{panel, 1});
                    testCase.verifyFramed(ax(panel).YLim, shown{panel, 2});
                end
            end

            % A straight line with errors of +/-0.1: the largest Cook's
            % distance is 0.105, below 4/24 = 0.167.
            x = (1:24).';
            y = x + 0.1*(-1).^x;
            straight = fit(patworks.regression.PLS(NumComponents=1), x*[1 2], y);
            influence = patworks.plotting.RegressionInfluencePlot(straight, x*[1 2], y);
            testCase.addTeardown(@() delete(influence));
            testCase.assertLessThan(influence.getData().CooksDistance(:), 0.11);
            [~, ax] = influence.show(Visible="off");
            line = findall(ax(1), 'Tag', 'RegressionInfluenceThreshold');
            testCase.assertNumElements(line, 1);
            testCase.verifyEqual(line.Value, 1/6, AbsTol=1e-12);
            testCase.verifyInView(ax(1), line);
        end

        function explorerThresholdsAreInView(testCase)
            [model, X] = componentModel();
            explorer = patworks.plotting.InfluenceExplorer(model, X, ...
                Thresholds=struct('Q', 100, 'T2', 1000, 'Convention', "native"));
            testCase.addTeardown(@() delete(explorer));
            [~, ax] = explorer.show(Visible="off");
            testCase.verifyInView(ax(1), findall(ax(1), 'Tag', 'InfluenceQThreshold'));
            testCase.verifyInView(ax(1), findall(ax(1), 'Tag', 'InfluenceT2Threshold'));
        end

        function screeningLimitIsInView(testCase)
            plotObject = patworks.plotting.ScreeningRatioPlot(screeningResult(), RMSECVLimit=3);
            [~, ax] = plotObject.show(Visible="off");
            line = findall(ax, 'Tag', 'PATworksRMSECVLimitLine');
            testCase.assertNumElements(line, 1);
            testCase.verifyInView(ax, line);
        end

        function detectionAndChartLimitsAreInView(testCase)
            detection = struct('Scores', (6:-1:1).', 'TargetNames', "ABS", ...
                'QResiduals', (1:6).', 'QLimit', 50, 'ImageSize', [], ...
                'Classifications', ["detected"; "clutter"; "clutter"; "possible"; "no-call"; "excluded"]);
            [~, panels] = patworks.plotting.plotTargetDetection(detection, Visible="off");
            testCase.verifyInView(panels(3), findall(panels(3), 'Type', 'constantline'));

            % CUSUM in control: both decision lines beyond the statistics.
            row = (1:20).';
            small = 0.1*sin(row);
            quiet = false(20, 1);
            chart = struct('Row', row, 'Residual', small, 'EWMA', small/2, ...
                'UpperLimit', ones(20, 1), 'LowerLimit', -ones(20, 1), 'Target', 0, ...
                'CUSUMPositive', max(small, 0), 'CUSUMNegative', min(small, 0), ...
                'EWMAAlarm', quiet, 'CUSUMAlarm', quiet, 'DecisionInterval', 5);
            fig = patworks.plotting.plotResidualControlChart(chart, Visible="off");
            lines = findall(fig, 'Type', 'constantline');
            lines = lines(abs([lines.Value]) == 5);
            testCase.assertNumElements(lines, 2);
            testCase.verifyInView(ancestor(lines(1), 'axes'), lines);
        end

        function outlierMapCutoffsAreInView(testCase)
            % No sample flagged: both cutoffs beyond every sample.
            samples = table("S" + (1:5).', (1:5).', zeros(5, 1), 10*ones(5, 1), ...
                'VariableNames', {'SampleID', 'SampleIndex', 'MeanSignedError', 'TestCount'});
            map = struct('SampleTable', samples, 'MeanAbsError', (1:5).'/10, ...
                'ErrorSD', (5:-1:1).'/10, 'MeanCutoff', 2, 'SDCutoff', 3, ...
                'Category', repmat("inlier", 5, 1), 'FlaggedIndices', zeros(0, 1), ...
                'NumIterations', 50, 'TrainFraction', 0.8, 'PooledRMSE', 0.3);
            [~, ax, handles] = patworks.plotting.plotMCCVOutliers(map, Visible="off");
            testCase.verifyInView(ax, [handles.MeanCutoffLine; handles.SDCutoffLine]);
            testCase.verifyEqual(testCase.cardLines(ax), ...
                ["MCCV RMSE: 0.3"; "Flagged: 0 / 5 (Y:0, Lev:0, Both:0)"]);
        end

        function selectionAndBootstrapLimitsAreInView(testCase)
            % Every candidate within the tolerance: the boundary is 100
            % above the best score.
            results = table(ones(4, 1), (1:4).', [4; 3; 2; 2.5], [4; 3; 1; 2], ...
                repmat("passed", 4, 1), 'VariableNames', ...
                {'PreprocessingCandidate', 'NumComponents', 'MeanScore', 'Rank', 'Status'});
            search = struct('Results', results, 'BestIndex', 1, 'Scoring', "rmse", ...
                'Direction', "minimize", 'ScoreTolerance', 100, 'Aggregation', "pooled");
            [~, view] = patworks.plotting.plotPLSComponentSelection(search, Visible="off");
            line = findall(view.Axes, 'DisplayName', 'Tolerance boundary');
            testCase.assertNumElements(line, 1);
            testCase.verifyEqual(line.Value, 102);
            testCase.verifyInView(view.Axes, line);

            % VIP below its threshold of 1 in one panel, scores far inside
            % their limits in the other figure.
            block = @(centre) struct('Original', centre, 'Lower', centre - 0.1, 'Upper', centre + 0.1);
            bootstrap = struct('VIP', block(0.4 + 0.1*sin((1:12).')), ...
                'Scores', block(0.2*cos((1:12).')), 'Confidence', 0.95, ...
                'Method', "percentile", 'NumValid', 100, ...
                'ScoreGlobalLimits', struct('Lower', -4, 'Upper', 6));
            h = patworks.plotting.plotBootstrapCI(bootstrap, "vip", Highlight=false, Visible="off");
            lines = findall(h.Axes, 'Type', 'constantline');
            testCase.verifyEqual(sort([lines.Value]), [0 1]);
            testCase.verifyInView(h.Axes, lines([lines.Value] == 1));
            h = patworks.plotting.plotBootstrapCI(bootstrap, "scores", Visible="off");
            lines = findall(h.Axes, 'Type', 'constantline');
            testCase.verifyEqual(sort([lines.Value]), [-4 0 6]);
            testCase.verifyInView(h.Axes, lines);
        end
    end
end

function result = screeningResult()
    % Six screened models; the screen's own limits are 1.05 and 1.25.
    rmsecv = [1.00; 1.02; 1.04; 1.10; 1.15; 1.30];
    ratio = [1.10; 1.30; 1.05; 1.60; 1.90; 1.20];
    models = table((1:6).', "recipe " + (1:6).', repmat("SNV", 6, 1), repmat("none", 6, 1), ...
        rmsecv, rmsecv./ratio, ratio, [2; 3; 2; 4; 5; 1], repmat(50, 6, 1), 0.9*ones(6, 1), ...
        logical([1; 0; 1; 0; 0; 0]), logical([1; 0; 1; 0; 0; 0]), repmat("passed", 6, 1), ...
        'VariableNames', {'ModelID', 'Recipe', 'Family', 'VarSelection', 'RMSECV', 'RMSEC', ...
        'Ratio', 'NumComponents', 'NumVariables', 'R2CV', 'IsPareto', 'InSweetSpot', 'Status'});
    result = struct('Models', models, 'BestModelID', 1, ...
        'Thresholds', struct('MaxRatio', 1.25, 'RMSECVLimit', 1.05));
end

function [model, X, Xnew] = componentModel()
    % A three-component PCA of 32 smooth rows, and four new rows.
    rows = (1:32).';
    X = sin(rows*(1:9)/11) + cos(rows*(1:9)/17) + 0.02*sin(rows.^2*(1:9)/13);
    model = fit(patworks.decomposition.PCA(NumComponents=3), X);
    Xnew = X([3 8 13 18], :) + 0.03*cos((1:4).'*(1:9));
end

function [model, X, y] = triageModel()
    % Two overlapping bands on ten channels with a small deterministic
    % disturbance; y depends on both concentrations.
    t = (1:24).';
    channel = 1:10;
    c1 = 1 + 0.5*sin(0.9*t) + t/24;
    c2 = 2 + cos(1.7*t);
    X = c1 * exp(-((channel - 3)/2).^2) + c2 * exp(-((channel - 7)/2).^2) + ...
        0.02*sin(1.3*t*channel);
    y = 3*c1 - c2 + 0.05*cos(2.3*t);
    model = fit(patworks.regression.PLS(NumComponents=2), X, y);
end
