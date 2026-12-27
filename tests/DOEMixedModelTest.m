classdef DOEMixedModelTest < matlab.unittest.TestCase
    %DOEMixedModelTest - Check fits of split-plot and blocked experiments
    %   Expected values are published results, closed forms of the analysis of
    %   variance computed here, and an independent Python implementation (see
    %   tests/fixtures/make_doe_mixed_fixture.py and doetest.mixedReference).
    properties (TestParameter)
        dataSet = struct('stroup', "stroup", 'sixty', "sixty", 'nested', "nested", ...
            'unbalanced', "unbalanced", 'fixedBlocks', "unbalanced, fixed blocks", ...
            'zeroPlots', "zero whole-plot variance", ...
            'twoPlotDF', "two plot degrees of freedom", ...
            'fewPlots', "unbalanced, few plots", ...
            'nestedZeroPlots', "two components, zero whole-plot variance", ...
            'nestedZeroBlocks', "two components, zero block variance")
    end
    properties
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
            testCase.Reference = doetest.mixedReference();
        end
    end
    methods (Test)
        function everyReferenceCaseIsTested(testCase)
            names = [testCase.Reference.Name];
            tested = struct2cell(testCase.dataSet);
            testCase.verifyEqual(sort(names), sort([tested{:}]));
        end

        function reproducesPublishedSplitPlot(testCase)
            % Gilmour, Goos and Grossmann (2025), arXiv 2504.16531,
            % Section 4.2 and Tables 2 and 3.
            model = fitCase(testCase, named(testCase.Reference, "sixty"));
            testCase.verifyEqual(model.VarianceComponents.Variance, [3.1085; 6.3957], AbsTol=6e-5);
            published = [.8551; .8551; .4215; .4215; 1.0473; .5655; .5655; .5655; .5655; ...
                .5162; 1.2867; 1.2867; .7245; .7245];
            testCase.verifyEqual(model.CoefficientStandardError(2:end), published, AbsTol=6e-5);
        end

        function reproducesStroupExample(testCase)
            % SAS/STAT 9.3 User's Guide, the MIXED procedure, example 58.1.
            item = named(testCase.Reference, "stroup");
            fit = fitCustom(item);
            testCase.verifyEqual(fit.Theta, [62.3958, 15.3819, 9.3611], AbsTol=6e-5);
            rows = {2:3, 4, 5:6}; F = zeros(1, 3); df = zeros(1, 3);
            for k = 1:3
                [F(k), ~, df(k)] = patworks.doe.internal.mixedContrastTest( ...
                    fit, selectRows(6, rows{k}));
            end
            testCase.verifyEqual(F, [4.07, 19.39, 4.02], AbsTol=.005);
            testCase.verifyEqual(df, [6, 9, 9], AbsTol=1e-6);
        end

        function matchesIndependentReference(testCase, dataSet)
            item = named(testCase.Reference, dataSet);
            numTerms = size(item.X, 2);
            if item.Model == "custom"
                [fit, df] = fitCustom(item);
                variances = fit.Theta; atZero = fit.AtZero;
                [coefficients, standardError, termDF, variance] = ...
                    patworks.doe.internal.mixedContrast(fit, eye(numTerms), 0);
                testCase.verifyEqual(sqrt(variance), item.StandardErrorGLS, RelTol=1e-7);
                runTest = @(C) patworks.doe.internal.mixedContrastTest(fit, C);
            else
                model = fitCase(testCase, item);
                testCase.verifyEqual(model.ErrorStructure.Type, "mixed");
                testCase.verifyEqual(model.DFE, NaN);
                parts = model.VarianceComponents;
                variances = parts.Variance.'; atZero = parts.AtZero.';
                df = parts.DegreesOfFreedom.';
                coefficients = model.Coefficients;
                standardError = model.CoefficientStandardError;
                termDF = model.CoefficientDFE;
                testCase.verifyEqual(model.ResidualVariance, variances(end));
                runTest = @(C) scaledTest(model, C);
            end
            testCase.verifyEqual(variances, item.Components, RelTol=1e-7);
            testCase.verifyEqual(atZero, [item.AtZero, false]);
            testCase.verifyEqual(df, item.ComponentDF);
            testCase.verifyEqual(coefficients, item.Coefficients, RelTol=1e-7);
            testCase.verifyEqual(standardError, item.StandardError, RelTol=1e-7);
            testCase.verifyEqual(termDF, item.DF, RelTol=1e-6);
            for k = 1:numel(item.Tests)
                expected = item.Tests(k);
                [F, dfNum, dfDen, scale] = runTest(selectRows(numTerms, expected.Rows));
                testCase.verifyEqual(F, expected.F, RelTol=1e-6);
                testCase.verifyEqual(dfNum, expected.DFNum);
                testCase.verifyEqual(dfDen, expected.DFDen, RelTol=1e-6);
                testCase.verifyEqual(scale, expected.Scale, RelTol=1e-6);
            end
            if ~isempty(item.Points)
                points = codedTable(item.Points.Runs);
                [prediction, ~, ~, details] = model.predict(points);
                testCase.verifyEqual(prediction, item.Points.Prediction, RelTol=1e-7);
                testCase.verifyEqual(details.StandardError, item.Points.MeanSE, RelTol=1e-7);
                testCase.verifyEqual(details.DFE, item.Points.MeanDF, RelTol=1e-6);
                [~, ~, ~, details] = model.predict(points, Interval="prediction");
                testCase.verifyEqual(details.StandardError, item.Points.NewRunSE, RelTol=1e-7);
                testCase.verifyEqual(details.DFE, item.Points.NewRunDF, RelTol=1e-6);
            end
        end

        function balancedSplitPlotEqualsAnova(testCase)
            data = balancedSplitPlot([.9; -.8; -1.1; .7; .4; .3; -.6; .2]);
            testCase.assertGreaterThan(data.PlotMeanSquare, data.RunMeanSquare);
            model = patworks.doe.fitResponseSurface(data.Schema, data.Runs, data.Y, ...
                Model="interactions", WholePlots=data.WholePlots);
            expected = [(data.PlotMeanSquare - data.RunMeanSquare)/4; data.RunMeanSquare];
            testCase.verifyEqual(model.VarianceComponents.Variance, expected, RelTol=1e-8);
            testCase.verifyEqual(model.VarianceComponents.Component, ["WholePlot"; "Run"]);
            testCase.verifyEqual(model.VarianceComponents.DegreesOfFreedom, [6; 22]);
            testCase.verifyFalse(any(model.VarianceComponents.AtZero));
            testCase.verifyEqual(model.Coefficients, data.X\data.Y, AbsTol=1e-10);
            strata = [data.PlotMeanSquare; data.PlotMeanSquare; data.RunMeanSquare; data.RunMeanSquare];
            testCase.verifyEqual(model.CoefficientStandardError, sqrt(strata/32), RelTol=1e-8);
            testCase.verifyEqual(model.CoefficientDFE, [6; 6; 22; 22], RelTol=1e-7);
            testCase.verifyEqual(model.FittedResponse + model.Residuals, data.Y, AbsTol=1e-12);
        end

        function zeroEstimateKeepsPlotDegreesOfFreedom(testCase)
            data = balancedSplitPlot(zeros(8, 1));
            testCase.assertLessThan(data.PlotMeanSquare, data.RunMeanSquare);
            model = testCase.verifyWarning(@() patworks.doe.fitResponseSurface( ...
                data.Schema, data.Runs, data.Y, Model="interactions", ...
                WholePlots=data.WholePlots), 'patworks:doe:ZeroVarianceComponent');
            residual = data.Y - data.X*(data.X\data.Y);
            pooled = sum(residual.^2)/28;
            testCase.verifyEqual(model.VarianceComponents.Variance, [0; pooled], RelTol=1e-10);
            testCase.verifyEqual(model.VarianceComponents.AtZero, [true; false]);
            testCase.verifyEqual(model.CoefficientStandardError, ...
                repmat(sqrt(pooled/32), 4, 1), RelTol=1e-10);
            testCase.verifyEqual(model.CoefficientDFE, [6; 6; 22; 22], RelTol=1e-7);
        end

        function fewPlotsGiveTheAnovaF(testCase)
            % A category that changes between whole plots, five or four plots
            % of four runs: 2 or 1 denominator degrees of freedom.
            item = named(testCase.Reference, "two plot degrees of freedom");
            schema = patworks.doe.FactorSchema(["Method", "Time"], ...
                Types=["categorical", "continuous"], Bounds=[NaN NaN; -1 1], ...
                Levels={["a", "b", "c"], []});
            method = ["a"; "b"; "c"; "a"; "b"];
            literal = [1.6955198290, 1.6351342801];
            for numPlots = 4:5
                rows = 1:4*numPlots; plots = item.Groups(rows);
                runs = table(method(plots), item.X(rows, 4), VariableNames=["Method", "Time"]);
                model = patworks.doe.fitResponseSurface(schema, runs, item.Y(rows), ...
                    WholePlots=plots);
                [F, dfNum, dfDen, p, scale] = contrastTest(model, selectRows(4, 2:3), 1);
                plotMean = mean(reshape(item.Y(rows), 4, []), 1).';
                group = findgroups(method(1:numPlots));
                levelMean = splitapply(@mean, plotMean, group);
                between = sum((plotMean - levelMean(group)).^2)/(numPlots - 3);
                total = sum((plotMean - mean(plotMean)).^2);
                expected = (total - between*(numPlots - 3))/2/between;
                testCase.verifyEqual(F, expected, RelTol=1e-8);
                testCase.verifyEqual(F, literal(numPlots - 3), RelTol=1e-8);
                testCase.verifyEqual([dfNum, dfDen], [2, numPlots - 3], AbsTol=1e-9);
                testCase.verifyEqual(scale, 1);
                % closed form of the F distribution with 2 numerator df
                testCase.verifyEqual(p, (1 + 2*F/dfDen)^(-dfDen/2), RelTol=1e-8);
            end
        end

        function fewUnbalancedPlotsKeepTheirF(testCase)
            % The published scale would turn this F into 0.35.
            fit = fitCustom(named(testCase.Reference, "unbalanced, few plots"));
            [F, dfNum, dfDen, scale] = patworks.doe.internal.mixedContrastTest( ...
                fit, selectRows(4, 2:3));
            testCase.verifyEqual(F, 22.1072881628, RelTol=1e-7);
            testCase.verifyEqual(dfNum, 2);
            testCase.verifyEqual(dfDen, 1.9936710812, RelTol=1e-7);
            testCase.verifyEqual(scale, 1);
        end

        function zeroComponentNextToAnother(testCase)
            % Five blocks of four plots of two runs. Adjacent strata whose mean
            % squares are in the wrong order are pooled. The other component is
            % also made very large, where the likelihood is nearly flat.
            names = ["two components, zero whole-plot variance", ...
                "two components, zero block variance"];
            shifts = [repelem([3; -1; -4; 0; 2], 8, 1), repelem(sin((1:20).'), 2, 1)];
            for setting = [1 1 1 2 2 2; 0 100 1000 0 100 1000]
                k = setting(1);
                item = named(testCase.Reference, names(k));
                item.Y = item.Y + setting(2)*shifts(:, k);
                model = fitCase(testCase, item);
                y = item.Y; b = item.X\y; residual = y - item.X*b;
                plotMean = mean(reshape(y, 2, []), 1).';
                blockMean = mean(reshape(y, 8, []), 1).';
                blockSum = 8*sum((blockMean - mean(y)).^2);
                plotSum = 2*sum((plotMean - repelem(blockMean, 4, 1) - ...
                    b(2)*item.X(1:2:end, 2)).^2);
                runSum = sum((residual - ...
                    repelem(mean(reshape(residual, 2, []), 1).', 2, 1)).^2);
                if k == 1
                    run = (plotSum + runSum)/32;
                    expected = [(blockSum/4 - run)/8; 0; run];
                    strata = [blockSum/4; run; run; run];
                else
                    run = runSum/18; upper = (blockSum + plotSum)/18;
                    expected = [0; (upper - run)/2; run];
                    strata = [upper; upper; run; run];
                end
                parts = model.VarianceComponents;
                testCase.verifyEqual(parts.Component, ["Block"; "WholePlot"; "Run"]);
                testCase.verifyEqual(parts.Variance, expected, RelTol=1e-8);
                testCase.verifyEqual(parts.AtZero, [k == 2; k == 1; false]);
                testCase.verifyEqual(model.CoefficientStandardError, sqrt(strata/40), RelTol=1e-8);
                testCase.verifyEqual(model.CoefficientDFE, [4; 14; 18; 18], RelTol=1e-7);
            end
        end

        function contrastTestOfOrdinaryFits(testCase)
            [schema, runs, y, blocks] = blockedExperiment();
            C = [0 1 0 0; 0 0 0 1];
            for blocked = [false, true]
                settings = {}; full = orthogonalColumns(runs);
                if blocked
                    settings = {'Blocks', blocks};
                    full = [full, double(blocks == [1, 2])]; %#ok<AGROW>
                end
                model = patworks.doe.fitResponseSurface(schema, runs, y, ...
                    'Model', "interactions", settings{:});
                reduced = full; reduced(:, [2, 4]) = [];
                sse = sum((y - full*(full\y)).^2);
                sseReduced = sum((y - reduced*(reduced\y)).^2);
                dfe = 12 - size(full, 2);
                [F, dfNum, dfDen, p, scale] = contrastTest(model, C, 1);
                testCase.verifyEqual(F, ((sseReduced - sse)/2)/(sse/dfe), RelTol=1e-9);
                testCase.verifyEqual([dfNum, dfDen, scale], [2, dfe, 1]);
                testCase.verifyEqual(p, (1 + 2*F/dfe)^(-dfe/2), RelTol=1e-9);
                [estimate, standardError, df] = contrast(model, C(1, :), 1);
                testCase.verifyEqual(contrastTest(model, C(1, :), 1), ...
                    (estimate/standardError)^2, RelTol=1e-12);
                testCase.verifyEqual(df, dfe);
                % The intercept of the dummy regression is that of block 3.
                variance = diag((full.'*full)\eye(size(full, 2)))*sse/dfe;
                testCase.verifyEqual(model.CoefficientStandardError(2:4), ...
                    sqrt(variance(2:4)), RelTol=1e-9);
                testCase.verifyEqual(model.CoefficientDFE, repmat(dfe, 4, 1));
            end
        end

        function fixedBlocksEqualDummyRegression(testCase)
            [schema, runs, y, blocks] = blockedExperiment();
            labels = ["Monday"; "Tuesday"; "Friday"];
            model = patworks.doe.fitResponseSurface(schema, runs, y, ...
                Model="interactions", Blocks=labels(blocks));
            % One intercept per block; the reported one is their average.
            full = [double(blocks == [1, 2, 3]), orthogonalColumns(runs)];
            full(:, 4) = [];
            b = full\y; sse = sum((y - full*b).^2);
            testCase.verifyEqual(model.Coefficients, [mean(b(1:3)); b(4:6)], AbsTol=1e-10);
            testCase.verifyEqual(model.BlockCoefficients, b(1:3) - mean(b(1:3)), AbsTol=1e-10);
            testCase.verifyEqual(model.DFE, 6);
            testCase.verifyEqual(model.ResidualVariance, sse/6, RelTol=1e-10);
            testCase.verifyEqual(model.FittedResponse, full*b, AbsTol=1e-10);
            testCase.verifyEqual(model.ErrorStructure.Type, "fixed-blocks");
            testCase.verifyEqual(model.ErrorStructure.Blocks, blocks);
            testCase.verifyEmpty(model.VarianceComponents);
            % Prediction for the average block, against the dummy regression.
            row = [1 1 1 0 0 0]/3;             % centre point: only intercepts
            variance = row*((full.'*full)\row.')*sse/6;
            center = table(50, 6, VariableNames=["Temperature", "pH"]);
            [prediction, lower, upper, details] = model.predict(center, Interval="prediction");
            testCase.verifyEqual(prediction, mean(b(1:3)), AbsTol=1e-10);
            testCase.verifyEqual(details.StandardError, sqrt(variance + sse/6), RelTol=1e-9);
            testCase.verifyEqual(upper - lower, ...
                2*2.4469118511*details.StandardError, RelTol=1e-9);       % t, 6 df
            space = patworks.doe.designSpaceMC(model, [0 Inf], GridSize=5, NumSimulations=100);
            testCase.verifySize(space.JointProbability, [5 5]);
        end

        function noStructureIsBitIdentical(testCase)
            [schema, runs, y] = blockedExperiment();
            y = [y, 3 - 2*y.^2];
            points = runs(1:5, :);
            model = patworks.doe.fitResponseSurface(schema, runs, y, Model="interactions");
            [prediction, lower, upper, details] = model.predict(points, Interval="prediction");
            % The formulas of version 1.2.0.
            X = patworks.doe.modelMatrix(schema, runs, Model="interactions");
            C = patworks.doe.modelMatrix(schema, points, Model="interactions");
            [Q, R] = qr(X, 0);
            b = R\(Q.'*y);
            variance = sum((y - X*b).^2, 1)/8;
            tail = betaincinv(.05, 8/2, .5);
            critical = sqrt(8*(1/tail - 1));
            half = critical*sqrt((sum((C/R).^2, 2) + 1)*variance);
            testCase.verifyTrue(isequal(model.Coefficients, b));
            testCase.verifyTrue(isequal(model.ResidualVariance, variance));
            testCase.verifyTrue(isequal(prediction, C*b));
            testCase.verifyTrue(isequal(lower, C*b - half));
            testCase.verifyTrue(isequal(upper, C*b + half));
            testCase.verifyEqual(details.CriticalValue, critical);
            testCase.verifyEqual(model.ErrorStructure.Type, "independent");
            testCase.verifyEmpty(model.VarianceComponents);
            testCase.verifyEmpty(model.BlockCoefficients);
        end

        function predictionIntervals(testCase)
            data = balancedSplitPlot([.9; -.8; -1.1; .7; .4; .3; -.6; .2]);
            model = patworks.doe.fitResponseSurface(data.Schema, data.Runs, data.Y, ...
                Model="interactions", WholePlots=data.WholePlots);
            points = codedTable([1 0; -1 1; .3 -.6]);
            [prediction, lower, upper, details] = model.predict(points);
            half = details.StandardError.*details.CriticalValue;
            testCase.verifyEqual(upper - prediction, half, RelTol=1e-10);
            testCase.verifyEqual(prediction - lower, half, RelTol=1e-10);
            testCase.verifyTrue(details.UncertaintyDefined);
            % At S = 0 only the whole-plot stratum counts: t with 6 df.
            testCase.verifyEqual(details.DFE(1), 6, RelTol=1e-7);
            testCase.verifyEqual(details.CriticalValue(1), 2.4469118511, RelTol=1e-7);
            testCase.verifyEqual(details.StandardError(1), ...
                sqrt(2*data.PlotMeanSquare/32), RelTol=1e-8);
            parts = model.VarianceComponents.Variance;
            testCase.verifyEqual(details.Leverage(1), ...
                2*data.PlotMeanSquare/32/parts(2), RelTol=1e-7);
            [~, newLower, newUpper, new] = model.predict(points, Interval="prediction");
            testCase.verifyLessThan(newLower, lower);
            testCase.verifyGreaterThan(newUpper, upper);
            testCase.verifyEqual(new.StandardError.^2, ...
                details.StandardError.^2 + sum(parts), RelTol=1e-8);
            testCase.verifyEqual(new.Leverage, details.Leverage);
            testCase.verifySubstring(char(new.Assumptions), 'new whole plot');
        end

        function responsesAreIndependentFits(testCase)
            data = balancedSplitPlot([.9; -.8; -1.1; .7; .4; .3; -.6; .2]);
            second = 1e4*balancedSplitPlot(zeros(8, 1)).Y;
            fit = @(y) patworks.doe.fitResponseSurface(data.Schema, data.Runs, y, ...
                Model="interactions", WholePlots=data.WholePlots);
            both = testCase.verifyWarning(@() fit([data.Y, second]), ...
                'patworks:doe:ZeroVarianceComponent');
            one = fit(data.Y);
            two = testCase.verifyWarning(@() fit(second), 'patworks:doe:ZeroVarianceComponent');
            testCase.verifyEqual(both.VarianceComponents.Response, [1; 1; 2; 2]);
            testCase.verifyEqual(both.VarianceComponents.Variance, ...
                [one.VarianceComponents.Variance; two.VarianceComponents.Variance], RelTol=1e-12);
            testCase.verifyEqual(both.VarianceComponents.AtZero, [false; false; true; false]);
            testCase.verifyEqual(both.CoefficientStandardError, ...
                [one.CoefficientStandardError, two.CoefficientStandardError], RelTol=1e-12);
            testCase.verifyEqual(both.CoefficientDFE, ...
                [one.CoefficientDFE, two.CoefficientDFE], RelTol=1e-12);
            [~, ~, upper, details] = both.predict(data.Runs(1:3, :));
            [~, ~, upperTwo] = two.predict(data.Runs(1:3, :));
            testCase.verifyEqual(upper(:, 2), upperTwo, RelTol=1e-12);
            testCase.verifySize(details.DFE, [3 2]);
            testCase.verifySize(details.CriticalValue, [3 2]);
            testCase.verifySize(details.Leverage, [3 2]);
        end

        function randomBlocksAlone(testCase)
            % Randomized complete blocks: the slopes are compared within blocks
            % and keep the residual degrees of freedom, the mean between them.
            [schema, runs, y, blocks] = blockedExperiment();
            model = patworks.doe.fitResponseSurface(schema, runs, y, ...
                Model="interactions", Blocks=blocks, BlockEffects="random");
            X = orthogonalColumns(runs);
            b = X\y; blockMean = mean(reshape(y, 4, []), 1).';
            blockSquare = 4*sum((blockMean - mean(y)).^2)/2;
            runSquare = (sum((y - X*b).^2) - 2*blockSquare)/6;
            testCase.assertGreaterThan(blockSquare, runSquare);
            testCase.verifyEqual(model.VarianceComponents.Component, ["Block"; "Run"]);
            testCase.verifyEqual(model.VarianceComponents.Variance, ...
                [(blockSquare - runSquare)/4; runSquare], RelTol=1e-8);
            testCase.verifyEqual(model.CoefficientStandardError, ...
                sqrt([blockSquare; runSquare; runSquare; runSquare]/12), RelTol=1e-8);
            testCase.verifyEqual(model.CoefficientDFE, [2; 6; 6; 6], RelTol=1e-7);
            testCase.verifyEmpty(model.BlockCoefficients);
            [~, ~, ~, details] = model.predict(runs(1, :), Interval="prediction");
            testCase.verifySubstring(char(details.Assumptions), 'new block');
        end

        function unestimableComponentErrors(testCase)
            [schema, runs, y] = replicatedSquare();
            fit = @(varargin) patworks.doe.fitResponseSurface(schema, runs, y, varargin{:});
            id = 'patworks:doe:VarianceComponents';
            perSetting = 1 + (runs.Temperature > 50);
            verifyFailure(testCase, @() fit('WholePlots', perSetting), id, 'between whole plots');
            verifyFailure(testCase, @() fit('WholePlots', perSetting), id, 'NumWholePlots');
            verifyFailure(testCase, @() fit('WholePlots', 1:8), id, 'between the runs of one whole plot');
            verifyFailure(testCase, @() fit('Blocks', perSetting, 'BlockEffects', "random"), ...
                id, 'between blocks');
            % The plot mean copied to all its runs.
            data = balancedSplitPlot([.9; -.8; -1.1; .7; .4; .3; -.6; .2]);
            copied = repelem([3; 1; 4; 1; 5; 9; 2; 6], 4, 1);
            verifyFailure(testCase, @() patworks.doe.fitResponseSurface(data.Schema, ...
                data.Runs, copied, WholePlots=data.WholePlots), id, 'Response 1');
        end

        function labelsAreChecked(testCase)
            [schema, runs, y] = replicatedSquare();
            fit = @(varargin) patworks.doe.fitResponseSurface(schema, runs, y, varargin{:});
            plots = [1; 1; 2; 2; 3; 3; 4; 4];
            id = 'patworks:doe:WholePlots';
            testCase.verifyError(@() fit('WholePlots', 1:7), id);
            testCase.verifyError(@() fit('WholePlots', [1:7, NaN]), id);
            testCase.verifyError(@() fit('WholePlots', ones(8, 1)), id);
            testCase.verifyError(@() fit('WholePlots', plots, 'Blocks', [1 2 1 1 2 2 2 2]), id);
            id = 'patworks:doe:Blocks';
            testCase.verifyError(@() fit('Blocks', 1:7), id);
            testCase.verifyError(@() fit('Blocks', [repmat("a", 7, 1); missing]), id);
            testCase.verifyError(@() fit('Blocks', repmat("a", 8, 1)), id);
            testCase.verifyError(@() fit('BlockEffects', "random"), id);
            % Fixed blocks that repeat a factor.
            testCase.verifyError(@() fit('Blocks', runs.pH), 'patworks:doe:RankDeficient');
            labels = patworks.doe.internal.runLabels( ...
                categorical(["b", "a", "b", "c"]), 4, "WholePlots");
            testCase.verifyEqual(labels, [1; 2; 1; 3]);
        end

        function exactResponseHasNoInterval(testCase)
            data = balancedSplitPlot(zeros(8, 1));
            b = [10; 1; 2; .5];
            model = patworks.doe.fitResponseSurface(data.Schema, data.Runs, data.X*b, ...
                Model="interactions", WholePlots=data.WholePlots);
            [prediction, lower, upper, details] = model.predict(codedTable([1 1]));
            testCase.verifyEqual(model.Coefficients, b, AbsTol=1e-12);
            testCase.verifyEqual(prediction, 13.5, AbsTol=1e-12);
            testCase.verifyTrue(isnan(lower) && isnan(upper));
            testCase.verifyFalse(details.UncertaintyDefined);
            testCase.verifyEqual(model.VarianceComponents.Variance, [0; 0]);
            testCase.verifyEqual(model.CoefficientStandardError, zeros(4, 1));
            testCase.verifyTrue(all(isnan(model.CoefficientDFE)));
            [F, ~, ~, p] = contrastTest(model, selectRows(4, 2:3), 1);
            testCase.verifyTrue(isnan(F) && isnan(p));
        end

        function mixedModelRefusedByDesignSpace(testCase)
            data = balancedSplitPlot([.9; -.8; -1.1; .7; .4; .3; -.6; .2]);
            model = patworks.doe.fitResponseSurface(data.Schema, data.Runs, data.Y, ...
                Model="interactions", WholePlots=data.WholePlots);
            id = 'patworks:doe:MixedModelNotSupported';
            testCase.verifyError(@() patworks.doe.designSpaceMC(model, [0 Inf]), id);
            testCase.verifyError(@() inverseRFactor(model), id);
            best = patworks.doe.optimizeCandidates(model, codedTable([-1 -1; 1 1; 0 0]), Bounds=[0 20]);
            testCase.verifyEqual(best.SelectedIndices, 2);
        end

        function guideExampleOfTheFit(testCase)
            % Three blocks that each repeat both temperatures.
            factors = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[20 80; 4 8]);
            plan = patworks.doe.design(factors, Replicates=3, Blocks=repelem((1:3).', 4), ...
                HardToChange="Temperature");
            wholePlot = findgroups(plan.Blocks, plan.PhysicalRuns.Temperature);
            shift = [.6; -.4; -.7; .5; .1; -.3];
            noise = repmat([.1; -.2; .15; -.05; .2; -.1], 2, 1);
            y = 50 + 4*plan.CodedRuns.Temperature - 2*plan.CodedRuns.pH + shift(wholePlot) + noise;
            model = patworks.doe.fitResponseSurface(factors, plan.PhysicalRuns, y, ...
                WholePlots=wholePlot);
            testCase.verifyEqual(model.VarianceComponents.DegreesOfFreedom, [4; 5]);
            testCase.verifyFalse(any(model.VarianceComponents.AtZero));
            testCase.verifyEqual(model.CoefficientDFE, [4; 4; 5], RelTol=1e-6);
        end

        function errorStructureMatchesItsDefinition(testCase)
            plots = [1; 1; 2; 2; 2; 3; 3; 4]; blocks = [5; 5; 5; 5; 5; 2; 2; 2];
            Zw = double(plots == 1:4); Zb = [ones(5, 1), zeros(5, 1); zeros(3, 1), ones(3, 1)];
            V = eye(8) + 2*(Zw*Zw.');
            s = patworks.doe.internal.errorStructure(8, WholePlots=plots, ...
                WholePlotVarianceRatio=2);
            testCase.verifyEqual(s.Precision, V\eye(8), AbsTol=1e-13);
            testCase.verifyEqual(s.PlotIndicator, Zw);
            testCase.verifyEmpty(s.BlockIndicator);
            testCase.verifySize(s.BlockColumns, [8 0]);
            s = patworks.doe.internal.errorStructure(8, WholePlots=plots, Blocks=blocks, ...
                BlockEffects="random", WholePlotVarianceRatio=2, BlockVarianceRatio=.5);
            testCase.verifyEqual(s.Precision, (V + .5*(Zb*Zb.'))\eye(8), AbsTol=1e-13);
            testCase.verifyEqual(s.BlockIndicator, Zb);
            s = patworks.doe.internal.errorStructure(8, WholePlots=plots, Blocks=blocks, ...
                BlockEffects="fixed", WholePlotVarianceRatio=2);
            W = [ones(5, 1); -ones(3, 1)];
            expected = V\eye(8) - (V\W)*((V\W).')/(W.'*(V\W));
            testCase.verifyEqual(s.BlockColumns, W);
            testCase.verifyEqual(s.Precision, expected, AbsTol=1e-13);
            testCase.verifyEqual(s.Factor.'*s.Factor, expected, AbsTol=1e-13);
            s = patworks.doe.internal.errorStructure(8);
            testCase.verifyEqual(s.Precision, eye(8));
        end

        function degreesOfFreedomComeFromRanks(testCase)
            x = [-1; -1; 1; 1; -1; -1; 1; 1]; plots = [1; 1; 2; 2; 3; 3; 4; 4];
            Zw = double(plots == 1:4); Zb = double([1; 1; 1; 1; 2; 2; 2; 2] == 1:2);
            [df, basis] = patworks.doe.internal.errorDegreesOfFreedom([ones(8, 1), x], {Zb, Zw});
            testCase.verifyEqual(df, [1 1 4]);
            testCase.verifyEqual(basis.'*basis, eye(4), AbsTol=1e-13);
            % A repeated column in the model does not count twice.
            df = patworks.doe.internal.errorDegreesOfFreedom([ones(8, 1), x, x], {Zw});
            testCase.verifyEqual(df, [2 4]);
        end
    end
end

function item = named(items, name)
    item = items([items.Name] == name);
end

function C = selectRows(numTerms, rows)
    C = eye(numTerms);
    C = C(rows, :);
end

function runs = codedTable(values)
    % Settings of factors bounded by -1 and 1, where coded equals physical.
    names = ["A", "B", "C", "D"];
    runs = array2table(values, VariableNames=names(1:size(values, 2)));
end

function model = fitCase(testCase, item)
    % Fit a polynomial reference case; a zero variance must warn.
    numFactors = size(item.Runs, 2);
    names = ["A", "B", "C", "D"];
    schema = patworks.doe.FactorSchema(names(1:numFactors), ...
        Bounds=repmat([-1 1], numFactors, 1));
    settings = {'Model', item.Model, 'WholePlots', item.Groups(:, end)};
    if size(item.Groups, 2) == 2
        settings = [settings, {'Blocks', item.Groups(:, 1), 'BlockEffects', "random"}];
    elseif ~isempty(item.FixedBlocks)
        settings = [settings, {'Blocks', item.FixedBlocks}];
    end
    fit = @() patworks.doe.fitResponseSurface(schema, codedTable(item.Runs), item.Y, settings{:});
    if any(item.AtZero)
        model = testCase.verifyWarning(fit, 'patworks:doe:ZeroVarianceComponent');
    else
        model = testCase.verifyWarningFree(fit);
    end
end

function [fit, df] = fitCustom(item)
    % Fit the stored model matrix with the internal function.
    names = ["Block", "WholePlot"];
    count = size(item.Groups, 2);
    indicators = cell(1, count);
    for k = 1:count
        labels = unique(item.Groups(:, k)).';
        indicators{k} = double(item.Groups(:, k) == labels);
    end
    [fit, df] = patworks.doe.internal.fitVarianceComponents(item.X, item.Y, ...
        indicators, names(end-count+1:end));
end

function [F, dfNum, dfDen, scale] = scaledTest(model, C)
    [F, dfNum, dfDen, ~, scale] = contrastTest(model, C, 1);
end

function data = balancedSplitPlot(shift)
    % Eight whole plots of four runs, A between plots and B within them, with
    % the mean squares between and within plots of the analysis of variance.
    plots = repelem((1:8).', 4, 1);
    a = repmat([1; -1], 4, 1);
    b = repmat([-1; 1; -1; 1], 8, 1);
    X = [ones(32, 1), a(plots), b, a(plots).*b];
    y = X*[10; 1; 2; .5] + shift(plots) + .8*sin(2.7*(1:32).');
    plotMean = mean(reshape(y, 4, 8), 1).';
    between = [ones(8, 1), a];
    plotSum = 4*sum((plotMean - between*(between\plotMean)).^2);
    runSum = sum((y - X*(X\y)).^2) - plotSum;
    data = struct('Schema', patworks.doe.FactorSchema(["A", "B"], Bounds=[-1 1; -1 1]), ...
        'Runs', codedTable(X(:, 2:3)), 'X', X, 'Y', y, 'WholePlots', plots, ...
        'PlotMeanSquare', plotSum/6, 'RunMeanSquare', runSum/22);
end

function [schema, runs, y, blocks] = blockedExperiment()
    % A 2^2 factorial in each of three blocks.
    schema = doetest.processSchema();
    runs = table(repmat([20; 80; 20; 80], 3, 1), repmat([4; 4; 8; 8], 3, 1), ...
        VariableNames=["Temperature", "pH"]);
    blocks = repelem((1:3).', 4, 1);
    y = [12.1; 15.3; 9.2; 14.8; 14.0; 17.5; 11.9; 16.1; 10.7; 13.6; 8.8; 12.5];
end

function X = orthogonalColumns(runs)
    a = (runs.Temperature - 50)/30; b = (runs.pH - 6)/2;
    X = [ones(height(runs), 1), a, b, a.*b];
end

function [schema, runs, y] = replicatedSquare()
    % A 2^2 factorial, made twice.
    schema = doetest.processSchema();
    runs = table(repmat([20; 80; 20; 80], 2, 1), repmat([4; 4; 8; 8], 2, 1), ...
        VariableNames=["Temperature", "pH"]);
    y = [3; 5; 4; 7; 2; 6; 4; 8];
end

function verifyFailure(testCase, action, identifier, text)
    % The error has this identifier and names TEXT in its message.
    try
        action();
        testCase.verifyFail("No error was raised; expected " + identifier);
    catch exception
        testCase.verifyEqual(exception.identifier, identifier);
        testCase.verifySubstring(exception.message, text);
    end
end
