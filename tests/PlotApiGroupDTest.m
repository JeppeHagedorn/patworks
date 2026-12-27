classdef PlotApiGroupDTest < matlab.unittest.TestCase
    %PlotApiGroupDTest - patworks.plot model selection and validation plots:
    %   tuning, candidates, cvSchemes, permutation, stability and the
    %   Shewhart / precomputed-value trajectory charts

    properties
        Data
        ClassX
        ClassLabels
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            stream = RandStream('mt19937ar', 'Seed', 11);
            n = 30; axis = 1000:10:1490;
            concentration = linspace(1, 10, n).' + 0.2*randn(stream, n, 1);
            peak = exp(-((axis - 1250)/40).^2);
            other = exp(-((axis - 1100)/60).^2);
            X = concentration * peak + randn(stream, n, 1) * other + 0.5 ...
                + 0.05*randn(stream, n, numel(axis));
            role = repmat("calibration", n, 1); role(25:end) = "test";
            specimen = "P" + string(ceil((1:n).' / 3));
            samples = table("S" + string(1:n).', role, specimen, 2*(1:n).', ...
                'VariableNames', {'SampleID', 'Role', 'Specimen', 'Time'});
            testCase.Data = patworks.SpectralData(X, Axis=axis, AxisName="Wavelength", ...
                AxisUnits="nm", Y=concentration, ResponseNames="API", ResponseUnits="mg", ...
                Samples=samples, Name="synthetic", Info=struct('TimeUnits', "min"));

            % Two overlapping classes of twelve samples each, ten variables.
            labels = repelem(["a"; "b"], 12);
            shift = [zeros(12, 10); 0.9*ones(12, 10)];
            testCase.ClassX = shift + randn(stream, 24, 10);
            testCase.ClassLabels = labels;
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % ---------------------------------------------------------------- tuning
        function tuningOneParameterLine(testCase)
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            factory = @(p) patworks.regression.PLS(NumComponents=p.NumComponents);
            result = patworks.modelSelection.gridSearch(factory, ...
                struct('NumComponents', {4, 1, 3, 2}), cal.X, cal.Y, Splits=splits, NJobs=1);
            h = patworks.plot.tuning(result, cal, Visible="off");
            testCase.verifyClass(h, 'patworks.plot.Plot');
            testCase.verifyEqual(h.Info.Layout, "line");
            testCase.verifyEqual(h.Data.NumComponents, (1:4).');
            [~, order] = sort([4 1 3 2]);
            testCase.verifyEqual(h.Data.Score, result.Results.SelectionScore(order), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Candidate, order.');
            testCase.verifyEqual(find(h.Data.IsBest), find(order == result.BestIndex));
            testCase.verifyEqual(h.Info.BestScore, result.BestScore, AbsTol=1e-12);
            testCase.verifyEqual(h.Info.BestFoldSD, std(result.BestCV.FoldScores), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.Direction, "minimize");
            testCase.verifyEqual(h.Info.LogScale, false);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "NumComponents");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "RMSECV (mg), lower is better");
            testCase.verifyEqual(h.Graphics.Best.XData, result.BestParameters.NumComponents);
            testCase.verifyEqual(h.Graphics.Best.YData, result.BestScore, AbsTol=1e-12);
            testCase.verifyEmpty(h.Graphics.ErrorBars);   % gridSearch keeps no per-candidate fold scores
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(contains(card, "NumComponents = " + result.BestParameters.NumComponents)));
        end

        function tuningSingleFieldNamedN(testCase)
            % Candidates differing only in one field N: each candidate has
            % one field name, so the new names of the second are an empty
            % set difference that must stack with the names found so far.
            columns = patworks.plot.internal.dParameters({struct('N', 1); struct('N', 2)});
            testCase.verifyEqual([columns.Name], "N");
            testCase.verifyTrue(columns.IsNumeric);
            testCase.verifyEqual(columns.Values, [1; 2]);
            testCase.verifyTrue(columns.Varying);
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            factory = @(p) patworks.regression.PLS(NumComponents=p.N);
            result = patworks.modelSelection.gridSearch(factory, ...
                struct('N', {1, 2}), cal.X, cal.Y, Splits=splits, NJobs=1);
            h = patworks.plot.tuning(result, Visible="off");
            testCase.verifyEqual(h.Info.Layout, "line");
            testCase.verifyEqual(h.Data.N, [1; 2]);
            testCase.verifyEqual(h.Data.Score, result.Results.SelectionScore, AbsTol=1e-12);
        end

        function tuningSvmHeatmapOnLogAxes(testCase)
            X = testCase.ClassX; labels = testCase.ClassLabels;
            splits = patworks.modelSelection.makeSplits(numel(labels), Method="stratified", ...
                Labels=labels, NumFolds=3, Seed=5);
            candidateGrid = patworks.modelSelection.parameterGrid(struct( ...
                'KernelScale', [0.1 1 10 100], 'BoxConstraint', [0.1 1 10 100]));
            factory = @(p) patworks.classification.SVMDA(Kernel="rbf", ...
                KernelScale=p.KernelScale, BoxConstraint=p.BoxConstraint, NJobs=1);
            result = patworks.modelSelection.gridSearch(factory, candidateGrid, X, labels, ...
                Splits=splits, Scoring="balancedAccuracy", NJobs=1);
            h = patworks.plot.tuning(result, Visible="off");
            testCase.verifyEqual(h.Info.Layout, "heatmap");
            testCase.verifyEqual(h.Info.Parameters, ["KernelScale" "BoxConstraint"]);
            testCase.verifyEqual(h.Info.LogScale, [true true]);
            testCase.verifyEqual(string(h.Axes.XScale), "log");
            testCase.verifyEqual(string(h.Axes.YScale), "log");
            testCase.verifyEqual(h.Info.Direction, "maximize");
            testCase.verifyEqual(height(h.Data), 16);
            scores = result.Results.SelectionScore;
            for k = 1:numel(candidateGrid)
                row = find(h.Data.KernelScale == candidateGrid(k).KernelScale & ...
                    h.Data.BoxConstraint == candidateGrid(k).BoxConstraint);
                testCase.verifyEqual(h.Data.Score(row), scores(k), AbsTol=1e-12);
                value = h.Info.Grid([0.1 1 10 100] == candidateGrid(k).BoxConstraint, ...
                    [0.1 1 10 100] == candidateGrid(k).KernelScale);
                testCase.verifyEqual(value, scores(k), AbsTol=1e-12);
            end
            testCase.verifyEqual(h.Graphics.Best(1).XData, result.BestParameters.KernelScale);
            testCase.verifyEqual(h.Graphics.Best(1).YData, result.BestParameters.BoxConstraint);
            testCase.verifyTrue(contains(string(h.Graphics.Colorbar.Label.String), "higher is better"));
            testCase.verifyTrue(contains(string(h.Graphics.Colorbar.Label.String), "balanced accuracy"));
            % Cells span half way (geometrically) to the neighbouring grid values.
            testCase.verifyEqual(h.Axes.XLim, [10^-1.5 10^2.5], RelTol=1e-12);
        end

        function tuningSummarisesTheOtherParameters(testCase)
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            candidateGrid = patworks.modelSelection.parameterGrid(struct( ...
                'NumComponents', [1 2 3], 'Scale', {{true, false}}, 'Window', [5 9]));
            factory = @(p) patworks.Pipeline({ ...
                patworks.preprocessing.SavGol(Window=p.Window, PolyOrder=2), ...
                patworks.regression.PLS(NumComponents=p.NumComponents, Scale=p.Scale)});
            result = patworks.modelSelection.gridSearch(factory, candidateGrid, cal.X, cal.Y, ...
                Splits=splits, NJobs=1);
            h = patworks.plot.tuning(result, Parameters=["NumComponents" "Scale"], Visible="off");
            testCase.verifyEqual(h.Info.Summarised, "Window");
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "best over Window")));
            testCase.verifyEqual(height(h.Data), 6);
            components = cellfun(@(p) p.NumComponents, result.Results.Parameters);
            scale = cellfun(@(p) p.Scale, result.Results.Parameters);
            for k = 1:height(h.Data)
                same = components == h.Data.NumComponents(k) & ...
                    string(scale) == h.Data.Scale(k);
                testCase.verifyEqual(h.Data.Score(k), min(result.Results.SelectionScore(same)), ...
                    AbsTol=1e-12);
            end
            testCase.verifyEqual(h.Info.Layout, "heatmap");   % Scale is categorical (true/false)
            testCase.verifyEqual(h.Info.LogScale, [false false]);
        end

        function tuningRandomSearchScatter(testCase)
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            candidateGrid = patworks.modelSelection.parameterGrid(struct( ...
                'NumComponents', [1 2 3 4], 'Window', [5 9 13]));
            factory = @(p) patworks.Pipeline({ ...
                patworks.preprocessing.SavGol(Window=p.Window, PolyOrder=2), ...
                patworks.regression.PLS(NumComponents=p.NumComponents)});
            result = patworks.modelSelection.randomSearch(factory, candidateGrid, cal.X, cal.Y, ...
                Splits=splits, NumCandidates=5, Seed=3, NJobs=1);
            h = patworks.plot.tuning(result, Visible="off");
            complete = numel(unique(cellfun(@(p) p.NumComponents, result.Results.Parameters))) * ...
                numel(unique(cellfun(@(p) p.Window, result.Results.Parameters))) == 5;
            testCase.verifyEqual(h.Info.Layout == "heatmap", complete);
            testCase.verifyEqual(height(h.Data), 5);
            testCase.verifyEqual(sort(h.Data.Score), sort(result.Results.SelectionScore), AbsTol=1e-12);
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "random search")));
        end

        function tuningRejectsUnknownInput(testCase)
            testCase.verifyError(@() patworks.plot.tuning(struct('A', 1), Visible="off"), ...
                'patworks:plot:Search');
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=3);
            result = patworks.modelSelection.gridSearch( ...
                @(p) patworks.regression.PLS(NumComponents=p.NumComponents), ...
                struct('NumComponents', {1, 2}), cal.X, cal.Y, Splits=splits, NJobs=1);
            testCase.verifyError(@() patworks.plot.tuning(result, Parameters="Nope", Visible="off"), ...
                'patworks:plot:Parameter');
        end

        % ---------------------------------------------------------------- candidates
        function candidatesFromAComponentPathSearch(testCase)
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            recipes = struct('Name', {"MC", "SNV", "SG"});
            search = patworks.modelSelection.plsPathSearch(@prefix, recipes, 1:4, ...
                cal.X, cal.Y, Splits=splits, NJobs=1);
            h = patworks.plot.candidates(search, cal, TopK=2, Visible="off");
            t = search.Results;
            best = zeros(3, 1);
            for c = 1:3
                best(c) = min(t.SelectionScore(t.PreprocessingCandidate == c));
            end
            testCase.verifyEqual(h.Info.BestScores, best, AbsTol=1e-12);
            [~, ranking] = sort(best);
            testCase.verifyEqual(h.Info.Ranking, ranking);
            testCase.verifyEqual(h.Info.Shown, ranking(1:2));
            testCase.verifyEqual(h.Info.Labels, ["MC"; "SNV"; "SG"]);
            testCase.verifyEqual(h.Info.Chosen, search.BestPreprocessingIndex);
            testCase.verifyEqual(h.Info.ChosenComponents, search.BestNumComponents);
            testCase.verifyEqual(height(h.Data), 8);
            for k = 1:height(h.Data)
                row = t.PreprocessingCandidate == h.Data.Candidate(k) & ...
                    t.NumComponents == h.Data.NumComponents(k);
                testCase.verifyEqual(h.Data.Score(k), t.SelectionScore(row), AbsTol=1e-12);
            end
            testCase.verifyEqual(string(h.Graphics.Legend.String), h.Info.Labels(ranking(1:2)).');
            testCase.verifyEqual(h.Graphics.Curves(1).LineWidth, 2.6);   % the chosen one ranks first
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "best 2 of 3 candidates shown")));
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Number of latent variables (LV)");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "RMSECV (mg), lower is better");
            testCase.verifyEmpty(h.Graphics.Tolerance);
            testCase.verifyEqual(h.Graphics.Chosen.YData, search.BestScore, AbsTol=1e-12);
        end

        function candidatesMarkTheToleranceRule(testCase)
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            search = patworks.modelSelection.plsPathSearch(@prefix, struct('Name', {"MC", "SNV"}), ...
                1:5, cal.X, cal.Y, Splits=splits, ScoreTolerance=0.5, NJobs=1);
            h = patworks.plot.candidates(search, Visible="off");
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Tolerance.Value, search.OptimalScore + 0.5, AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Tolerance.Color, coral, AbsTol=1e-12);
            testCase.verifyEqual(h.Info.OptimalComponents, search.OptimalNumComponents);
            testCase.verifyEqual(h.Info.ChosenComponents, search.BestNumComponents);
            testCase.verifyEqual(isempty(h.Graphics.Optimum), search.OptimalIndex == search.BestIndex);
            % Curves never use coral (reserved for limits).
            for k = 1:numel(h.Graphics.Curves)
                testCase.verifyGreaterThan(norm(h.Graphics.Curves(k).Color - coral), 0.05);
            end
        end

        function candidatesFromGridSearchWithCompare(testCase)
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            names = ["MC" "SNV"];
            componentPath = patworks.modelSelection.plsPathSearch(@prefix, struct('Name', num2cell(names)), ...
                1:3, cal.X, cal.Y, Splits=splits, NJobs=1);
            candidateGrid = patworks.modelSelection.parameterGrid(struct('Name', names, 'NumComponents', 1:3));
            factory = @(p) patworks.Pipeline({prefix(p), patworks.regression.PLS(NumComponents=p.NumComponents)});
            independent = patworks.modelSelection.gridSearch(factory, candidateGrid, cal.X, cal.Y, ...
                Splits=splits, NJobs=1);
            h = patworks.plot.candidates(independent, cal, Compare=componentPath, ...
                CompareName="Component path", Visible="off");
            testCase.verifyEqual(h.Info.NumCandidates, 2);
            testCase.verifyEqual(sort(h.Info.Labels), ["MC"; "SNV"]);
            % The largest gap, computed straight from both Results tables.
            gap = 0;
            for k = 1:numel(candidateGrid)
                row = componentPath.Results.PreprocessingCandidate == find(names == candidateGrid(k).Name) & ...
                    componentPath.Results.NumComponents == candidateGrid(k).NumComponents;
                gap = max(gap, abs(independent.Results.SelectionScore(k) - componentPath.Results.SelectionScore(row)));
            end
            testCase.verifyEqual(h.Info.MaxAbsDifference, gap, AbsTol=1e-12);
            testCase.verifyEqual(nnz(h.Data.Series == "Component path"), 6);
            testCase.verifyTrue(any(string(h.Graphics.Legend.String) == "Component path"));
            testCase.verifyError(@() patworks.plot.candidates(independent, ...
                ComponentParameter="Name", Visible="off"), 'patworks:plot:ComponentParameter');
        end

        % ---------------------------------------------------------------- cvSchemes
        function cvSchemesGeneratesAndComparesDesigns(testCase)
            d = testCase.Data;
            designs = ["venetian" "contiguous" "random" "group"];
            h = patworks.plot.cvSchemes(d, designs, GroupBy="Specimen", NumFolds=3, ...
                Seed=9, Visible="off");
            testCase.verifyEqual(h.Info.Names, designs.');
            testCase.verifyEqual(h.Info.NumSplits, [3; 3; 3; 3]);
            testCase.verifyEqual(h.Info.Coverage, ones(4, 1));
            testCase.verifyEqual(height(h.Data), 4 * d.NumSamples);
            [~, ~, code] = unique(d.Samples.Specimen);
            for s = 1:4
                if designs(s) == "group"
                    plan = patworks.modelSelection.makeSplits(d.NumSamples, Method="group", ...
                        Groups=d.Samples.Specimen, NumFolds=3, Seed=9);
                else
                    plan = patworks.modelSelection.makeSplits(d.NumSamples, Method=designs(s), ...
                        NumFolds=3, Seed=9);
                end
                fold = zeros(1, d.NumSamples);
                shared = false(max(code), 1);
                for k = 1:numel(plan)
                    fold(plan(k).TestIndices) = k;
                    shared(intersect(code(plan(k).TrainIndices), code(plan(k).TestIndices))) = true;
                end
                testCase.verifyEqual(h.Info.FoldCodes(s, :), fold(h.Info.Order));
                testCase.verifyEqual(h.Info.SharedGroups(s), nnz(shared));
                rows = h.Data(h.Data.Scheme == designs(s), :);
                testCase.verifyEqual(rows.TestFold, fold(rows.RowNumber).');
            end
            testCase.verifyEqual(h.Info.SharedGroups(4), 0);
            testCase.verifyGreaterThan(h.Info.SharedGroups(1), 0);   % blinds split specimens
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Sample, grouped by Specimen");
            testCase.verifyTrue(contains(string(h.Axes.YTickLabel{4}), "0 shared"));
            % Fold colours never use coral.
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            map = colormap(h.Axes);
            testCase.verifyGreaterThan(min(vecnorm(map - coral, 2, 2)), 0.05);
            testCase.verifyEqual(string(h.Graphics.Legend.String), ["Fold 1" "Fold 2" "Fold 3"]);
        end

        function cvSchemesTakesSplitArraysAndMarksUntested(testCase)
            n = 20;
            holdout = patworks.modelSelection.makeSplits(n, Method="holdout", TestFraction=0.25);
            kfold = patworks.modelSelection.makeSplits(n, NumFolds=4);
            h = patworks.plot.cvSchemes(n, struct('Holdout', holdout, 'KFold', kfold), Visible="off");
            testCase.verifyEqual(h.Info.Names, ["Holdout"; "KFold"]);
            testCase.verifyEqual(h.Info.Coverage, [numel(holdout.TestIndices) / n; 1]);
            testCase.verifyEqual(nnz(h.Info.FoldCodes(1, :) == 0), n - numel(holdout.TestIndices));
            testCase.verifyEmpty(h.Info.SharedGroups);
            testCase.verifyTrue(any(string(h.Graphics.Legend.String) == "Not tested"));
            testCase.verifyEqual(h.Graphics.Image.CData, h.Info.FoldCodes);
            listed = patworks.plot.cvSchemes(n, {kfold}, Names="Four folds", Visible="off");
            testCase.verifyEqual(listed.Info.Names, "Four folds");
            testCase.verifyError(@() patworks.plot.cvSchemes(n, "group", Visible="off"), ...
                'patworks:plot:Groups');
            testCase.verifyError(@() patworks.plot.cvSchemes(n, 42, Visible="off"), ...
                'patworks:plot:Schemes');
        end

        % ---------------------------------------------------------------- permutation
        function permutationCriticalValueMatchesThePValueRule(testCase)
            nullScores = (1:19).' / 10;
            for direction = ["maximize" "minimize"]
                for alpha = [0.05 0.1 0.2]
                    result = struct('ObservedStatistic', 2.5, 'NullStatistics', nullScores, ...
                        'PValue', 0.05, 'Direction', direction, 'NumPermutations', 19);
                    h = patworks.plot.permutation(result, Alpha=alpha, Visible="off");
                    % Brute force: the least extreme null value that an observation just beyond
                    % it would beat with p <= alpha.
                    expected = NaN;
                    ordered = sort(nullScores, 'descend');
                    if direction == "minimize"
                        ordered = sort(nullScores);
                    end
                    for c = reshape(ordered, 1, [])
                        if direction == "maximize"
                            p = (1 + nnz(nullScores >= c + 1e-9)) / 20;
                        else
                            p = (1 + nnz(nullScores <= c - 1e-9)) / 20;
                        end
                        if p <= alpha + 1e-12
                            expected = c;
                        end
                    end
                    testCase.verifyEqual(h.Info.CriticalValue, expected, AbsTol=1e-12);
                    h.close();
                end
            end
        end

        function permutationFromARealTest(testCase)
            d = testCase.Data;
            workflow = @(X, y) abs(X(:, 26).' * (y - mean(y)));
            result = patworks.modelSelection.permutationTest(workflow, d.X, d.Y, ...
                NumPermutations=19, Seed=4, NJobs=1, Direction="maximize");
            h = patworks.plot.permutation(result, StatisticLabel="Covariance", Visible="off");
            testCase.verifyEqual(h.Info.PValue, result.PValue);
            testCase.verifyEqual(h.Info.Observed, result.ObservedStatistic);
            testCase.verifyEqual(sum(h.Data.Count), 19);
            testCase.verifyEqual(h.Graphics.Observed.Value, result.ObservedStatistic);
            testCase.verifyEqual(h.Info.CriticalValue, max(result.NullStatistics));
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Critical.Color, coral, AbsTol=1e-12);
            testCase.verifyGreaterThan(norm(h.Graphics.Observed.Color - coral), 0.3);
            testCase.verifyGreaterThan(norm(h.Graphics.Histogram.FaceColor - coral), 0.3);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Covariance");
            % No bar touches the frame, and the legend leaves the card alone.
            testCase.verifyGreaterThan(h.Axes.YLim(2), max(h.Data.Count));
            testCase.verifyNotEqual(string(h.Graphics.Legend.Location), "best");
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(contains(card, "19 permutations")));
            few = result;
            few.NullStatistics = result.NullStatistics(1:9);
            short = patworks.plot.permutation(few, Visible="off");
            testCase.verifyTrue(isnan(short.Info.CriticalValue));
            testCase.verifyEmpty(short.Graphics.Critical);
            testCase.verifyError(@() patworks.plot.permutation(struct('A', 1), Visible="off"), ...
                'patworks:plot:PermutationResult');
        end

        % ---------------------------------------------------------------- stability
        function stabilityFromASelectionStabilityResult(testCase)
            d = testCase.Data;
            covariance = @(X, y) abs((X - mean(X)).' * (y - mean(y)));
            selector = @(X, y, ~) covariance(X, y) >= max(covariance(X, y)) / 2;
            result = patworks.modelSelection.selectionStability(selector, d.X, d.Y, ...
                NumResamples=10, Seed=8, Metadata=d.metadata(), NJobs=1);
            h = patworks.plot.stability(result, d, Visible="off");
            testCase.verifyEqual(h.Data.Frequency, result.SelectionFrequency(:), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Axis, d.Axis(:));
            testCase.verifyEqual(h.Info.Threshold, result.Threshold);
            testCase.verifyEqual(h.Info.StableIndices, result.StableIndices(:).');
            testCase.verifyEqual(h.Info.NumStable, numel(result.StableIndices));
            testCase.verifyEqual(h.Info.NumResamples, result.SuccessfulResamples);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Threshold.Value, result.Threshold);
            testCase.verifyEqual(h.Graphics.Threshold.Color, coral, AbsTol=1e-12);
            testCase.verifyGreaterThan(norm(h.Graphics.Frequency.FaceColor - coral), 0.3);
            testCase.verifyNotEmpty(h.Graphics.Spectrum);
            testCase.verifyEqual(string(h.Graphics.Legend.Location), "northoutside");
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(h.Axes.YLim, [0 1.05]);
        end

        function stabilityFromAFrequencyVector(testCase)
            frequency = [0 0.1 0.6 0.9 1 0.4];
            h = patworks.plot.stability(frequency, Visible="off");
            testCase.verifyEmpty(h.Graphics.Threshold);
            testCase.verifyEqual(h.Data.Index, (1:6).');
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Variable (index)");
            limited = patworks.plot.stability(frequency, Threshold=0.5, Visible="off");
            testCase.verifyEqual(limited.Info.StableIndices, [3 4 5]);
            testCase.verifyError(@() patworks.plot.stability([0.2 1.4], Visible="off"), ...
                'patworks:plot:StabilityResult');
        end

        % ---------------------------------------------------------------- trajectory
        function trajectoryShewhartOnPrecomputedResiduals(testCase)
            stream = RandStream('mt19937ar', 'Seed', 21);
            residuals = [0.2*randn(stream, 30, 1); 0.2*randn(stream, 15, 1) + 0.9];
            h = patworks.plot.trajectory(residuals, Chart="shewhart", ChartReference=1:30, ...
                Target=0, YLabel="Prediction minus reference", Visible="off");
            s = std(residuals(1:30));
            testCase.verifyEqual(h.Data.Predicted, residuals);
            testCase.verifyEqual(h.Data.UpperLimit, repmat(3*s, 45, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.LowerLimit, repmat(-3*s, 45, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Alarm, abs(residuals) > 3*s);
            testCase.verifyEqual(h.Info.NumAlarms, nnz(abs(residuals) > 3*s));
            testCase.verifyEqual(h.Info.ReferenceScale, s, AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Centre.Value, 0);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(numel(h.Graphics.Limits), 2);
            testCase.verifyEqual(h.Graphics.Limits(1).Color, coral, AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Limits(1).Value, 3*s, AbsTol=1e-12);
            testCase.verifyGreaterThan(norm(h.Graphics.Lines(1).Color - coral), 0.3);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Sample order");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Prediction minus reference");
            testCase.verifyTrue(any(string(h.Graphics.Legend.String) == "Outside limits"));
            counted = patworks.plot.trajectory(residuals, 45, Visible="off");
            testCase.verifyEqual(counted.Data.Predicted, residuals);
            testCase.verifyEqual(string(counted.Axes.YLabel.String), "Value");
        end

        function trajectoryPrecomputedPredictionsMatchTheModel(testCase)
            d = testCase.Data;
            model = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=2)}).fit(d.role("calibration"));
            predictions = predict(model, d);
            fromModel = patworks.plot.trajectory(model, d, Chart="ewma", Visible="off");
            fromValues = patworks.plot.trajectory(predictions, d, Chart="ewma", Visible="off");
            testCase.verifyEqual(fromValues.Data.Predicted, fromModel.Data.Predicted, AbsTol=1e-12);
            testCase.verifyEqual(fromValues.Data.EWMA, fromModel.Data.EWMA, AbsTol=1e-12);
            testCase.verifyEqual(fromValues.Data.Reference, d.Y);
            testCase.verifyEqual(string(fromValues.Axes.XLabel.String), "Time (min)");
            testCase.verifyEqual(string(fromValues.Axes.YLabel.String), "API (mg)");
            testCase.verifyEqual(string(fromValues.Axes.Subtitle.String), "synthetic (n = 30)");
            grouped = patworks.plot.trajectory(predictions, d, GroupBy="Specimen", ...
                Chart="shewhart", Visible="off");
            testCase.verifyEqual(numel(grouped.Graphics.Lines), 10);
            % One chart per specimen, its limits from the first half of that specimen.
            testCase.verifyNumElements(grouped.Info.Target, numel(grouped.Info.Groups));
            for k = 1:numel(grouped.Info.Groups)
                p = grouped.Data.Predicted(grouped.Data.Group == grouped.Info.Groups(k));
                first = p(1:max(2, ceil(numel(p)/2)));
                testCase.verifyEqual(grouped.Info.Target(k), mean(first), AbsTol=1e-12);
            end
            testCase.verifyError(@() patworks.plot.trajectory(predictions(1:5), d, Visible="off"), ...
                'patworks:plot:Prediction');
        end
    end
end

function step = prefix(p)
    % Preprocessing recipe of a candidate by name.
    switch p.Name
        case "MC"
            step = patworks.preprocessing.MeanCenter();
        case "SNV"
            step = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
        otherwise
            step = patworks.Pipeline({patworks.preprocessing.SavGol(Window=7, PolyOrder=2), ...
                patworks.preprocessing.MeanCenter()});
    end
end
