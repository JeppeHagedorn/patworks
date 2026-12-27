classdef Audit121PlotBTest < matlab.unittest.TestCase
    %Audit121PlotBTest - Fixes to the search, importance and confusion plots
    %   tuning, candidates, searchPath, shapley, bootstrap and confusion of
    %   patworks.plot. The search results are written by hand, so every
    %   expected value is read off the scores and settings in the test.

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

    methods (Test)
        %% Settings that differ but read alike
        function unequalValuesWithOneLabelStayApart(testCase)
            % The short name of a WhittakerFilter leaves out its Lambda.
            filters = {patworks.preprocessing.WhittakerFilter(Lambda=1e2), ...
                patworks.preprocessing.WhittakerFilter(Lambda=1e4), ...
                patworks.preprocessing.WhittakerFilter(Lambda=1e6)};
            settings = cell(3, 1);
            for k = 1:3
                settings{k} = struct('Preprocessing', filters{k});
            end
            numbered = ["WhittakerFilter"; "WhittakerFilter (2)"; "WhittakerFilter (3)"];
            columns = patworks.plot.internal.dParameters(settings);
            testCase.verifyEqual(columns.Text, numbered);
            testCase.verifyEqual(columns.Key, numbered);
            testCase.verifyEqual(columns.Values, numbered);
            testCase.verifyTrue(columns.Varying);

            repeated = patworks.plot.internal.dParameters(settings([1 2 1]));
            testCase.verifyEqual(repeated.Text, numbered([1 2 1]));
            same = patworks.plot.internal.dParameters(settings([3 3]));
            testCase.verifyEqual(same.Text, numbered([1 1]));
            testCase.verifyFalse(same.Varying);

            h = patworks.plot.tuning(handMade(settings, [0.5; 0.3; 0.4], 2), Visible="off");
            testCase.verifyEqual(h.Data.Preprocessing, numbered);
            testCase.verifyEqual(h.Data.Score, [0.5; 0.3; 0.4]);
            testCase.verifyEqual(h.Data.IsBest, [false; true; false]);
            testCase.verifyTrue(h.Info.ChosenIsDrawn);

            % One node per filter in the search path as well.
            grid = cell(6, 1);
            for k = 1:6
                grid{k} = struct('Preprocessing', filters{ceil(k/2)}, 'NumComponents', 2 - mod(k, 2));
            end
            path = patworks.plot.searchPath(handMade(grid, [6; 5; 4; 3; 2; 1], 6), Visible="off");
            testCase.verifyEqual(path.Data.Option(path.Data.Stage == 1), numbered);
        end

        function numbersSkipALabelThatIsTaken(testCase)
            settings = {struct('Recipe', struct('Name', "A", 'Window', 5)); ...
                struct('Recipe', struct('Name', "A", 'Window', 7)); ...
                struct('Recipe', struct('Name', "A (2)", 'Window', 9)); ...
                struct('Other', 1)};
            columns = patworks.plot.internal.dParameters(settings);
            testCase.verifyEqual(columns(1).Text, ["A"; "A (3)"; "A (2)"; "<none>"]);
            testCase.verifyEqual(columns(2).Text, ["<none>"; "<none>"; "<none>"; "1"]);
        end

        function numbersThatPrintAlikeStayApart(testCase)
            values = [0.1000001; 0.1000002];
            settings = {struct('Lambda', values(1)); struct('Lambda', values(2))};
            columns = patworks.plot.internal.dParameters(settings);
            testCase.verifyEqual(columns.Text, ["0.1"; "0.1"]);
            testCase.verifyNotEqual(columns.Key(1), columns.Key(2));
            testCase.verifyEqual(str2double(columns.Key), values);

            h = patworks.plot.tuning(handMade(settings, [0.4; 0.3], 2), Visible="off");
            testCase.verifyEqual(h.Data.Lambda, values);
            testCase.verifyEqual(h.Data.Score, [0.4; 0.3]);

            % Two curves of three component counts, not one of six points.
            search = cell(6, 1);
            for k = 1:6
                search{k} = struct('Lambda', values(ceil(k/3)), 'NumComponents', mod(k - 1, 3) + 1);
            end
            scores = [0.5; 0.4; 0.3; 0.6; 0.5; 0.4];
            c = patworks.plot.candidates(handMade(search, scores, 3), Visible="off");
            testCase.verifyEqual(c.Info.NumCandidates, 2);
            testCase.verifyEqual(c.Info.BestScores, [0.3; 0.4]);

            % Compared with a second search, each value meets itself.
            second = handMade(search, scores + [0.01; 0.01; 0.01; 0.02; 0.02; 0.02], 3);
            both = patworks.plot.candidates(handMade(search, scores, 3), Compare=second, Visible="off");
            testCase.verifyEqual(both.Info.MaxAbsDifference, 0.02, AbsTol=1e-12);
            testCase.verifyEqual(nnz(both.Data.Series == "Second search"), 6);
        end

        function compareMatchesObjectsByValue(testCase)
            % The label number of a filter is its order within one search.
            lambdas = [1e2 1e4 1e6];
            offsets = [0.2; 0; 0.1];
            [main, scores] = filterSearch(lambdas, offsets);
            [reordered, moved] = filterSearch(lambdas([3 1 2]), offsets([3 1 2]));
            h = patworks.plot.candidates(main, Compare=reordered, Visible="off");
            testCase.verifyEqual(h.Info.Labels, ...
                ["WhittakerFilter"; "WhittakerFilter (2)"; "WhittakerFilter (3)"]);
            testCase.verifyEqual(h.Info.MaxAbsDifference, 0);
            crosses = h.Data(h.Data.Series == "Second search", :);
            testCase.verifyEqual(height(crosses), 9);
            for c = 1:3
                testCase.verifyEqual(crosses.Score(crosses.Candidate == c), scores(3*c-2:3*c));
            end
            testCase.verifyEqual(sort(moved), sort(scores));

            % A filter that the second search lacks gets no crosses, also
            % when its label occurs there for another filter.
            subset = filterSearch(lambdas([2 3]), offsets([2 3]));
            h = patworks.plot.candidates(main, Compare=subset, Visible="off");
            testCase.verifyEqual(h.Info.MaxAbsDifference, 0);
            testCase.verifyEqual(unique(h.Data.Candidate(h.Data.Series == "Second search")), [2; 3]);
            single = filterSearch(lambdas(3), offsets(3));
            h = patworks.plot.candidates(main, Compare=single, Visible="off");
            testCase.verifyEqual(h.Info.MaxAbsDifference, 0);
            testCase.verifyEqual(unique(h.Data.Candidate(h.Data.Series == "Second search")), 3);
            other = filterSearch([1e8 1e4], [0.7; 0]);
            h = patworks.plot.candidates(main, Compare=other, Visible="off");
            testCase.verifyEqual(h.Info.MaxAbsDifference, 0);
            testCase.verifyEqual(unique(h.Data.Candidate(h.Data.Series == "Second search")), 2);
            testCase.verifyError(@() patworks.plot.candidates(main, ...
                Compare=filterSearch([1e8 1e9], [0; 0]), Visible="off"), 'patworks:plot:Compare');
        end

        function compareFallsBackToTheLabel(testCase)
            % The second search names the setting differently: "5" and "9"
            % match by their label.
            main = cell(4, 1);
            second = cell(4, 1);
            for k = 1:4
                window = 5 + 4*(k > 2);
                main{k} = struct('Window', window, 'NumComponents', 2 - mod(k, 2));
                second{5-k} = struct('Width', window, 'NumComponents', 2 - mod(k, 2));
            end
            h = patworks.plot.candidates(handMade(main, [0.4; 0.3; 0.6; 0.5], 2), ...
                Compare=handMade(second, [0.5; 0.6; 0.3; 0.4], 3), Visible="off");
            testCase.verifyEqual(h.Info.MaxAbsDifference, 0);
            testCase.verifyEqual(nnz(h.Data.Series == "Second search"), 4);
            % In the plot a bare number carries the name of its setting.
            testCase.verifyEqual(h.Info.Labels, ["Window 5"; "Window 9"]);
        end

        %% The chosen setting of a tolerance search
        function toleranceChoiceIsMarkedOnItsSetting(testCase)
            % SNV has its best score 0.30 with 7 LV; the search chose 4 LV
            % (0.33) within its tolerance. MSC is best with 7 LV (row 15).
            result = toleranceSearch();
            h = patworks.plot.tuning(result, Parameters="Preprocessing", Visible="off");
            testCase.verifyEqual(h.Data.Preprocessing, ["SNV"; "MSC"]);
            testCase.verifyEqual(h.Data.Candidate, [7; 15]);
            testCase.verifyEqual(h.Data.Score, [0.30; 0.42]);
            testCase.verifyEqual(h.Data.IsBest, [true; false]);
            testCase.verifyEqual(h.Graphics.Best.YData, 0.30);
            testCase.verifyEqual(h.Info.BestIndex, 4);
            testCase.verifyEqual(h.Info.BestScore, 0.33);
            testCase.verifyFalse(h.Info.ChosenIsDrawn);
            card = cardText(h);
            testCase.verifyTrue(contains(card, "RMSECV 0.33"));
            testCase.verifyTrue(contains(card, "with NumComponents = 4"));
            testCase.verifyTrue(endsWith(card, "Point drawn: best over NumComponents, RMSECV 0.3"));

            % With both parameters drawn the chosen row is its own cell.
            full = patworks.plot.tuning(result, Visible="off");
            testCase.verifyEqual(full.Info.Layout, "heatmap");
            testCase.verifyEqual(full.Data.Candidate(full.Data.IsBest), 4);
            testCase.verifyTrue(full.Info.ChosenIsDrawn);
        end

        function heatmapNamesTheScoreOfTheChosenCell(testCase)
            % Rows: recipe SNV or MSC, window 5 or 9, 1 or 2 LV. Row 1 is
            % chosen, its cell shows row 2.
            settings = cell(8, 1);
            recipes = ["SNV" "MSC"];
            windows = [5 9];
            for k = 1:8
                settings{k} = struct('Recipe', recipes(ceil(k/4)), ...
                    'Window', windows(mod(ceil(k/2) - 1, 2) + 1), 'NumComponents', 2 - mod(k, 2));
            end
            scores = [0.33; 0.30; 0.50; 0.40; 0.60; 0.55; 0.70; 0.65];
            h = patworks.plot.tuning(handMade(settings, scores, 1), ...
                Parameters=["Recipe" "Window"], Units="mg", Visible="off");
            testCase.verifyEqual(h.Info.Layout, "heatmap");
            testCase.verifyEqual(h.Data.Candidate(h.Data.IsBest), 2);
            subtitle = strjoin(reshape(string(h.Axes.Subtitle.String), 1, []), " ");
            testCase.verifyTrue(contains(subtitle, "RMSECV 0.33 mg (cell: best, 0.3 mg)"));
        end

        function chosenOfEqualScoresIsThePointDrawn(testCase)
            settings = {struct('Recipe', "SNV", 'NumComponents', 3); ...
                struct('Recipe', "SNV", 'NumComponents', 2); ...
                struct('Recipe', "MSC", 'NumComponents', 2)};
            h = patworks.plot.tuning(handMade(settings, [0.3; 0.3; 0.4], 2), ...
                Parameters="Recipe", Visible="off");
            testCase.verifyEqual(h.Data.Candidate, [2; 3]);
            testCase.verifyEqual(h.Data.IsBest, [true; false]);
            testCase.verifyTrue(h.Info.ChosenIsDrawn);
            testCase.verifyFalse(contains(cardText(h), "Point drawn"));
        end

        %% Units
        function mseUsesSquaredUnits(testCase)
            settings = {struct('NumComponents', 1); struct('NumComponents', 2)};
            search = handMade(settings, [0.4; 0.3], 2);
            expected = struct('rmse', " mg", 'mae', " mg", 'sep', " mg", 'syx', " mg", ...
                'mse', " (mg)²", 'r2', "", 'rpd', "");
            for metric = string(fieldnames(expected)).'
                search.Scoring = metric;
                s = patworks.plot.internal.dScoring(search, "mg");
                testCase.verifyEqual(s.UnitText, expected.(metric), metric);
                s = patworks.plot.internal.dScoring(search);
                testCase.verifyEqual(s.UnitText, "", metric);
            end

            search.Scoring = "mse";
            h = patworks.plot.tuning(search, Units="mg", Visible="off");
            testCase.verifyTrue(contains(cardText(h), "CV MSE 0.3 (mg)²"));
            c = patworks.plot.candidates(search, Units="mg", Visible="off");
            testCase.verifyTrue(contains(cardText(c), "CV MSE 0.3 (mg)²"));
            search.Scoring = "rmse";
            c = patworks.plot.candidates(search, Units="mg", Visible="off");
            testCase.verifyTrue(contains(cardText(c), "RMSECV 0.3 mg"));
        end

        function unitFreeBaselineHasNoUnit(testCase)
            % Predictions are 0.1 above the reference: RMSE 0.1, MSE 0.01.
            stream = RandStream('mt19937ar', 'Seed', 12);
            X = randn(stream, 24, 40);
            beta = [zeros(4, 1); 0.5*ones(8, 1); zeros(28, 1)];
            d = patworks.SpectralData(X, Axis=1000:10:1390, AxisName="Wavelength", AxisUnits="nm", ...
                Y=X*beta, ResponseNames="API", ResponseUnits="mg");
            bands = arrayfun(@(k) k:k+9, 1:10:40, 'UniformOutput', false);
            labels = struct('rmse', "Δ RMSE when permuted (mg)", ...
                'mse', "Δ MSE when permuted ((mg)²)", 'r2', "Δ R2 when permuted");
            cards = struct('rmse', "Baseline RMSE 0.1 mg", 'mse', "Baseline MSE 0.01 (mg)²", ...
                'r2', "Baseline R2 ");
            for metric = string(fieldnames(labels)).'
                result = patworks.explain.permutationImportance(@(raw) raw*beta + 0.1, X, X*beta, ...
                    VariableGroups=bands, NumRepeats=2, Scoring=metric);
                h = patworks.plot.shapley(result, d, Visible="off");
                testCase.verifyEqual(string(h.Axes.YLabel.String), labels.(metric));
                testCase.verifyTrue(contains(cardText(h), cards.(metric)), metric);
                testCase.verifyEqual(contains(cardText(h), "mg"), metric ~= "r2", metric);
            end
        end

        %% Limit lines and colours
        function toleranceLineIsInView(testCase)
            % Every score lies within the tolerance of the optimum.
            settings = arrayfun(@(k) struct('NumComponents', k), (1:4).', 'UniformOutput', false);
            result = handMade(settings, [0.32; 0.31; 0.305; 0.30], 1);
            result.OptimalIndex = 4;
            result.ScoreTolerance = 0.05;
            h = patworks.plot.candidates(result, Visible="off");
            testCase.verifyEqual(h.Graphics.Tolerance.Value, 0.35, AbsTol=1e-12);
            testCase.verifyGreaterThan(h.Axes.YLim(2), 0.35);
            testCase.verifyLessThanOrEqual(h.Axes.YLim(1), 0.30 + 1e-9);

            result.Results.MeanScore = [0.90; 0.92; 0.93; 0.94];
            result.Scoring = "r2";
            h = patworks.plot.candidates(result, Visible="off");
            testCase.verifyEqual(h.Graphics.Tolerance.Value, 0.89, AbsTol=1e-12);
            testCase.verifyLessThan(h.Axes.YLim(1), 0.89);
            testCase.verifyGreaterThanOrEqual(h.Axes.YLim(2), 0.94 - 1e-9);
        end

        function vipThresholdIsInView(testCase)
            vip = 0.8 + 0.3*sin((1:20).'/3);
            block = struct('Original', vip, 'Lower', vip - 0.1, 'Upper', vip + 0.1);
            shifted = struct('Original', vip + 5, 'Lower', vip + 4.9, 'Upper', vip + 5.1);
            result = struct('Type', "PLS", 'Method', "percentile", 'Confidence', 0.95, ...
                'VIP', block, 'RegressionCoefficients', shifted);
            h = patworks.plot.bootstrap(result, Threshold=3, Visible="off");
            testCase.verifyEqual(h.Graphics.Reference.Value, 3);
            testCase.verifyGreaterThan(h.Axes.YLim(2), 3);
            testCase.verifyLessThan(h.Axes.YLim(1), min(vip) - 0.1);

            % The zero line of coefficients is no limit: the axes keep the
            % automatic frame of the data.
            h = patworks.plot.bootstrap(result, Quantity="coefficients", Visible="off");
            testCase.verifyEqual(h.Graphics.Reference.Value, 0);
            testCase.verifyEqual(string(h.Axes.YLimMode), "auto");
            testCase.verifyGreaterThan(h.Axes.YLim(1), 0);
        end

        function manyCandidatesSayThatColoursRepeat(testCase)
            settings = cell(20, 1);
            for k = 1:20
                settings{k} = struct('Window', 3 + 2*ceil(k/2), 'NumComponents', 2 - mod(k, 2));
            end
            result = handMade(settings, linspace(1, 0.5, 20).', 20);
            ten = patworks.plot.candidates(result, TopK=10, Visible="off");
            testCase.assertEqual(ten.Info.NumShown, 10);
            testCase.verifyTrue(contains(string(ten.Axes.Subtitle.String), "curve colours repeat"));
            testCase.verifyEqual(ten.Graphics.Curves(10).Color, ten.Graphics.Curves(1).Color);
            nine = patworks.plot.candidates(result, TopK=9, Visible="off");
            testCase.verifyFalse(contains(string(nine.Axes.Subtitle.String), "repeat"));
            colours = vertcat(nine.Graphics.Curves.Color);
            testCase.verifyEqual(size(unique(colours, 'rows'), 1), 9);
        end

        %% Confusion matrix
        function confusionCellsNeverRoundToAFalseStatement(testCase)
            % 299 of 300 is 99.67 %, 1 of 200 exactly 0.5 %.
            testCase.verifyEqual(shares(testCase, [299 1; 0 300]), [">99 %" "<1 %"; "0 %" "100 %"]);
            testCase.verifyEqual(shares(testCase, [199 1; 1 199]), [">99 %" "1 %"; "1 %" ">99 %"]);
            testCase.verifyEqual(shares(testCase, [3 1; 2 2]), ["75 %" "25 %"; "50 %" "50 %"]);
        end
    end
end

function result = handMade(parameters, scores, best)
    % A completed search with one row per cell of PARAMETERS.
    results = table(scores, repmat("passed", numel(scores), 1), parameters(:), ...
        'VariableNames', {'MeanScore', 'Status', 'Parameters'});
    result = struct('Results', results, 'BestIndex', best, 'Scoring', "rmse");
end

function [result, scores] = filterSearch(lambdas, offsets)
    % Whittaker filters with these LAMBDAS and 1 to 3 LV; the scores of each
    % filter are 0.5, 0.4 and 0.3 plus its offset.
    settings = cell(3*numel(lambdas), 1);
    scores = zeros(3*numel(lambdas), 1);
    for k = 1:numel(settings)
        f = ceil(k/3);
        a = mod(k - 1, 3) + 1;
        settings{k} = struct('Preprocessing', ...
            patworks.preprocessing.WhittakerFilter(Lambda=lambdas(f)), 'NumComponents', a);
        scores(k) = 0.6 - 0.1*a + offsets(f);
    end
    [~, best] = min(scores);
    result = handMade(settings, scores, best);
end

function result = toleranceSearch()
    % SNV and MSC with 1 to 8 LV; the fewest LV within 0.05 of the optimum
    % 0.30 (row 7) are the 4 LV of row 4.
    recipes = ["SNV" "MSC"];
    settings = cell(16, 1);
    for k = 1:16
        settings{k} = struct('Preprocessing', recipes(ceil(k/8)), 'NumComponents', mod(k - 1, 8) + 1);
    end
    scores = [0.50; 0.45; 0.40; 0.33; 0.32; 0.31; 0.30; 0.31; ...
        0.60; 0.55; 0.50; 0.45; 0.44; 0.43; 0.42; 0.43];
    result = handMade(settings, scores, 4);
    result.OptimalIndex = 7;
    result.ScoreTolerance = 0.05;
end

function text = cardText(h)
    % The metrics card as one line, however MATLAB splits it.
    text = strjoin(reshape(string(h.Graphics.Metrics.String), 1, []), " ");
end

function printed = shares(testCase, counts)
    % Percent texts of the confusion plot of a classifier with these COUNTS
    % (rows true a and b, columns predicted a and b).
    training = [0 0 0; 0.1 0 0; 0 0.1 0; 1 1 1; 0.9 1 1; 1 0.9 1];
    model = fit(patworks.classification.PLSDA(NumComponents=1), training, ...
        ["a"; "a"; "a"; "b"; "b"; "b"]);
    order = [counts(1, :), counts(2, :)];
    truth = repelem(["a"; "a"; "b"; "b"], order(:));
    isB = repelem([0; 1; 0; 1], order(:));
    h = patworks.plot.confusion(model, isB * ones(1, 3), Truth=truth, Visible="off");
    testCase.assertEqual(h.Info.Counts, counts);
    printed = strings(2, 2);
    for i = 1:2
        for j = 1:2
            lines = string(h.Graphics.Text(i, j).String);
            printed(i, j) = lines(2);
        end
    end
end
