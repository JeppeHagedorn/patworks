classdef DOEGaussianProcessModelTest < matlab.unittest.TestCase
    %DOEGaussianProcessModelTest - Check the smooth model of an experiment
    %   Reference values come from doe_process_model_reference.json, written by
    %   an independent Python implementation with full matrices. The other
    %   expected values are closed forms, direct formulas in this file, or the
    %   least-squares fit of fitResponseSurface.
    properties (TestParameter)
        Case = struct('twoFactors', 1, 'threeFactors', 2, 'fiveFactors', 3, ...
            'category', 4, 'mixture', 5, 'blocks', 6)
    end
    properties
        Reference
        Windows
    end
    methods (TestClassSetup)
        function addProject(testCase)
            folder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(folder)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
            testCase.Reference = jsondecode(fileread( ...
                fullfile(folder, 'fixtures', 'doe_process_model_reference.json')));
            testCase.Windows = jsondecode(fileread( ...
                fullfile(folder, 'fixtures', 'doe_windows_reference.json')));
        end
    end
    methods (Test)
        % --- The fit --------------------------------------------------------
        function objectiveAndGradient(testCase, Case)
            item = testCase.Reference.Cases(Case);
            data = objectiveData(item);
            [value, gradient] = patworks.doe.internal.processObjective(item.Theta, data);
            testCase.verifyEqual(value, item.Objective, RelTol=1e-10);
            testCase.verifyEqual(gradient, item.Gradient, AbsTol=1e-7*max(abs(item.Gradient)));
            step = 1e-4;
            for k = 1:numel(item.Theta)
                shift = zeros(numel(item.Theta), 1);
                shift(k) = step;
                above = patworks.doe.internal.processObjective(item.Theta + shift, data);
                below = patworks.doe.internal.processObjective(item.Theta - shift, data);
                testCase.verifyEqual(gradient(k), (above - below)/(2*step), ...
                    AbsTol=1e-6*max(1, max(abs(gradient))));
            end
        end
        function parameterSets(testCase, Case)
            item = testCase.Reference.Cases(Case);
            [sets, weight] = patworks.doe.internal.processSets( ...
                item.Best, objectiveData(item), item.Normals);
            testCase.verifyEqual(sets, item.Sets, AbsTol=1e-6);
            testCase.verifyEqual(weight, item.Weights, AbsTol=1e-6);
        end
        function parameterSetsWhenEveryRuleActs(testCase)
            % A curvature below 0.25, sets on a bound, weights cut at 0.25 and
            % two sets without a Cholesky factor. The covariance is impossible:
            % run 1 shares its block with 2, and 2 with 3, but 1 not with 3.
            item = testCase.Reference.Awkward;
            data = objectiveData(item);
            data.SameBlock = item.SameBlock;
            failed = item.Failed == 1;
            [sets, weight] = patworks.doe.internal.processSets(item.Best, data, item.Normals);
            testCase.verifyEqual(sets, item.Sets, AbsTol=1e-6);
            testCase.verifyEqual(weight, item.Weights, AbsTol=1e-6);
            testCase.verifyEqual(weight(failed), zeros(nnz(failed), 1));
            testCase.verifyEqual(nnz(failed), 2);
            toBound = min(abs(sets - data.Layout.Low.'), abs(sets - data.Layout.High.'));
            testCase.verifyEqual(nnz(toBound < 1e-12), 8);
            % Before the last scaling no weight is above 0.25.
            testCase.verifyGreaterThan(max(weight), 0.25);
            for k = reshape(find(failed), 1, [])
                [value, gradient] = patworks.doe.internal.processObjective(item.Sets(k, :).', data);
                testCase.verifyEqual(value, 1e10);
                testCase.verifyEqual(gradient, zeros(5, 1));
            end

            % The sets without a factor stay out of the predictions.
            fit = modelOf(item).Processes;
            fit.Block = triu(1 - item.SameBlock(fit.Order, fit.Order));
            testCase.assertEqual(double(fit.Block == fit.Block.'), item.SameBlock(fit.Order, fit.Order));
            fit = patworks.doe.internal.processFactors(fit, item.Sets, item.Weights);
            testCase.verifyEqual(fit.InverseRoot(:, :, failed), zeros(6, 6, 2));
            [unit, labels] = coordinatesOf(item, item.New);
            [average, deviation] = patworks.doe.internal.processPrediction(fit, unit, labels, 0);
            testCase.verifyEqual(average, item.Mean, AbsTol=1e-8*fit.Scale);
            testCase.verifyEqual(deviation, item.SD, AbsTol=1e-8*fit.Scale);
        end
        function fitReachesTheReference(testCase, Case)
            item = testCase.Reference.Cases(Case);
            fit = modelOf(item).Processes;
            % The reference is the best of 12 other starts.
            testCase.verifyEqual(fit.Objective, item.BestObjective, AbsTol=1e-6);
            testCase.verifyEqual(fit.Best, item.Best, AbsTol=1e-3);
            testCase.verifySize(fit.Theta, [16, numel(item.Best)]);
            testCase.verifyEqual(sum(fit.Weight), 1, AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(fit.Weight, 0);
        end
        function parameterOrderPriorAndBounds(testCase)
            layout = patworks.doe.internal.processPrior(2, 1, true, 4);
            testCase.verifyEqual(layout.Length, [1; 2]);
            testCase.verifyEqual([layout.Noise, layout.Output, layout.Correlation, layout.Block], 3:6);
            testCase.verifyEqual(layout.Center, [log([1.4; 1.4; 0.05; 1]); NaN; log(0.05)], AbsTol=1e-14);
            testCase.verifyEqual(layout.Deviation, [0.8; 0.8; 1.5; 0.7; NaN; 1.5]);
            testCase.verifyEqual(exp(layout.Low([1 3 4 6])), [0.025; 1e-6; 1e-3; 1e-6], RelTol=1e-12);
            testCase.verifyEqual(exp(layout.High([1 3 4 6])), [50; 4; 50; 4], RelTol=1e-12);
            testCase.verifyEqual([layout.Low(5), layout.High(5)], [-6 6]);
            layout = patworks.doe.internal.processPrior(0, 2, false, 1);
            testCase.verifyEmpty(layout.Length);
            testCase.verifyEmpty(layout.Block);
            testCase.verifyEqual(layout.Correlation, [3; 4]);
        end

        % --- Predictions ----------------------------------------------------
        function predictionsWithGivenSets(testCase, Case)
            item = testCase.Reference.Cases(Case);
            fit = referenceFit(item);
            [unit, labels] = coordinatesOf(item, item.New);
            [average, deviation] = patworks.doe.internal.processPrediction(fit, unit, labels, 0);
            tolerance = 1e-8*fit.Scale;
            testCase.verifyEqual(average, item.Mean, AbsTol=tolerance);
            testCase.verifyEqual(deviation, item.SD, AbsTol=tolerance);
            testCase.verifyEqual(patworks.doe.internal.processPrediction(fit, unit, labels, 0), ...
                item.Mean, AbsTol=tolerance);
            [average, deviation] = patworks.doe.internal.processPrediction(fit, unit, labels, 3);
            testCase.verifyEqual(average, item.Mean, AbsTol=tolerance);
            testCase.verifyEqual(deviation, item.SDNewRuns, AbsTol=tolerance);
            block = item.NewBlocks;
            [average, covariance] = patworks.doe.internal.processJoint(fit, unit, labels, block);
            testCase.verifyEqual(average, item.JointMean, AbsTol=tolerance);
            testCase.verifyEqual(covariance, item.JointCovariance, AbsTol=1e-8*fit.Scale^2);
        end
        function posteriorAgainstTheDirectFormula(testCase)
            % The whole class, with its own parameter sets: explicit inverses.
            item = testCase.Reference.Cases(6);
            model = modelOf(item);
            new = tableOf(item, item.New);
            [scale, average, total, noise, shift] = directPrediction(model, new);
            [prediction, lower, upper, details] = model.predict(new);
            deviation = sqrt(diag(total));
            testCase.verifyEqual(prediction, average, AbsTol=1e-8*scale);
            testCase.verifyEqual(details.StandardError, deviation, AbsTol=1e-8*scale);
            testCase.verifyEqual(upper - prediction, 1.959963984540054*deviation, AbsTol=1e-7*scale);
            testCase.verifyEqual(prediction - lower, upper - prediction, AbsTol=1e-12*scale);
            testCase.verifyEqual(details.CriticalValue, 1.959963984540054, RelTol=1e-12);
            testCase.verifyTrue(details.UncertaintyDefined);
            testCase.verifyEqual(model.predict(new), prediction, AbsTol=1e-10*scale);
            [~, ~, ~, details] = model.predict(new, Interval="prediction", NumNewRuns=4, Confidence=0.9);
            testCase.verifyEqual(details.StandardError, sqrt(diag(total) + shift + noise/4), ...
                AbsTol=1e-8*scale);
            testCase.verifyEqual(details.CriticalValue, 1.644853626951473, RelTol=1e-12);
            testCase.verifyEqual([model.RunSD, model.BlockSD], sqrt([noise, shift]), RelTol=1e-10);
            % New runs of one new block share its shift.
            [together, covariance] = model.jointPrediction(new);
            testCase.verifyEqual(together, average, AbsTol=1e-8*scale);
            testCase.verifyEqual(covariance, total + shift + noise*eye(height(new)), AbsTol=1e-8*scale^2);
        end
        function blocksOfNewRuns(testCase)
            item = testCase.Reference.Cases(6);
            names = ["Mon"; "Tue"; "Wed"; "Thu"];
            schema = schemaOf(item);
            model = patworks.doe.GaussianProcessModel(schema, tableOf(item, item.Runs), item.Y, ...
                Blocks=names(item.Blocks));
            testCase.verifyEqual(model.Blocks, names(item.Blocks));
            testCase.verifyEqual(model.ErrorStructure.Type, "mixed");
            testCase.verifyEqual(model.ErrorStructure.BlockEffects, "random");
            testCase.verifyEqual(model.ErrorStructure.Blocks, item.Blocks);
            new = tableOf(item, item.New(1:3, :));
            [unit, labels] = coordinatesOf(item, item.New(1:3, :));
            % Old labels are known days, others are new ones.
            [average, covariance] = model.jointPrediction(new, Blocks=["Tue"; "Fri"; "Fri"]);
            [expected, spread] = patworks.doe.internal.processJoint(model.Processes, unit, labels, [2; 9; 9]);
            testCase.verifyEqual(average, expected, RelTol=1e-12);
            testCase.verifyEqual(covariance, spread, RelTol=1e-12);
            % The results of Tuesday were higher, by 3, and the model has seen it.
            average = model.jointPrediction(new, Blocks="Tue");
            testCase.verifyGreaterThan(average - model.predict(new), 1);
            [~, separate] = model.jointPrediction(new, Blocks=[11; 12; 13]);
            [~, together] = model.jointPrediction(new);
            testCase.verifyEqual(together - separate, model.BlockSD^2*(1 - eye(3)), ...
                AbsTol=1e-9*model.BlockSD^2);
            testCase.verifyError(@() model.jointPrediction(new, Blocks=[1; 2]), 'patworks:doe:Blocks');
            % One label only: no shift can be estimated and none is in the range.
            single = patworks.doe.GaussianProcessModel(schema, tableOf(item, item.Runs), item.Y, ...
                Blocks=ones(15, 1));
            testCase.verifyEqual(single.ErrorStructure.Type, "independent");
            testCase.verifyEqual(single.BlockSD, NaN);
        end
        function jointDraws(testCase)
            item = testCase.Reference.Cases(4);
            fit = referenceFit(item);
            [unit, labels] = coordinatesOf(item, item.New);
            number = 20000;
            [draws, sets] = patworks.doe.internal.processDraws(fit, unit, labels, number, 7);
            testCase.verifySize(draws, [number, 4]);
            share = accumarray(sets, 1, [16 1])/number;
            testCase.verifyEqual(share, fit.Weight, AbsTol=1.01/number);
            [average, deviation] = patworks.doe.internal.processPrediction(fit, unit, labels, 0);
            testCase.verifyEqual(mean(draws, 1).', average, AbsTol=4*max(deviation)/sqrt(number));
            testCase.verifyEqual(std(draws, 1, 1).', deviation, RelTol=4/sqrt(2*number)*1.5);
            [~, covariance] = patworks.doe.internal.processJoint(fit, unit, labels, zeros(4, 1));
            covariance = covariance - fit.Scale^2*(fit.Weight.'*fit.Noise)*eye(4);
            found = cov(draws, 1);
            limit = 6*(deviation*deviation.')/sqrt(number);
            testCase.verifyLessThan(abs(found - covariance), limit);
            % One more setting leaves the others as they are.
            fewer = patworks.doe.internal.processDraws(fit, unit(1:3, :), labels(1:3, :), 256, 7);
            more = patworks.doe.internal.processDraws(fit, unit, labels, 256, 7);
            testCase.verifyEqual(more(:, 1:3), fewer, AbsTol=1e-5*fit.Scale);
            other = patworks.doe.internal.dealSets(fit.Weight, 256, 8);
            testCase.verifyNotEqual(other, patworks.doe.internal.dealSets(fit.Weight, 256, 7));
        end
        function covarianceBetweenTwoLists(testCase)
            fit = referenceFit(testCase.Reference.Cases(6));
            [unit, labels] = coordinatesOf(testCase.Reference.Cases(6), testCase.Reference.Cases(6).New);
            [~, variance, both] = patworks.doe.internal.processMoments(fit, unit, labels, [1; 0; 2; 9; 9]);
            [~, ~, first] = patworks.doe.internal.processMoments(fit, unit(1:2, :), labels(1:2, :), [1; 0]);
            whole = patworks.doe.internal.processCovariance(fit, both, both);
            part = patworks.doe.internal.processCovariance(fit, first, both, [3 5]);
            testCase.verifySize(whole, [5 5 16]);
            testCase.verifyEqual(part, whole(1:2, :, [3 5]), AbsTol=1e-10*fit.Scale^2);
            for k = 1:16
                testCase.verifyEqual(diag(whole(:, :, k)), variance(:, k), AbsTol=1e-10*fit.Scale^2);
            end
        end
        function manySettingsInParts(testCase)
            % More than 2000 settings are predicted in parts.
            fit = referenceFit(testCase.Reference.Cases(6));
            unit = [linspace(0, 1, 4100).', repmat(0.4, 4100, 1)];
            labels = zeros(4100, 0);
            [average, variance] = patworks.doe.internal.processMoments(fit, unit, labels);
            only = patworks.doe.internal.processMoments(fit, unit, labels);
            rows = [1 2000 2001 4000 4001 4100];
            [expected, spread] = patworks.doe.internal.processMoments(fit, unit(rows, :), labels(rows, :));
            testCase.verifySize(average, [4100 16]);
            testCase.verifyEqual(average(rows, :), expected, RelTol=1e-11);
            testCase.verifyEqual(only(rows, :), expected, RelTol=1e-11);
            testCase.verifyEqual(variance(rows, :), spread, AbsTol=1e-11*fit.Scale^2);
            [none, spread] = patworks.doe.internal.processMoments(fit, zeros(0, 2), zeros(0, 0));
            testCase.verifySize(none, [0 16]);
            testCase.verifySize(spread, [0 16]);
        end

        % --- Order of runs and parts ----------------------------------------
        function orderOfRunsDoesNotMatter(testCase)
            item = testCase.Reference.Cases(6);
            model = modelOf(item);
            order = [9 3 15 1 12 5 7 2 14 11 4 10 6 13 8];
            changed = patworks.doe.GaussianProcessModel(schemaOf(item), ...
                tableOf(item, item.Runs(order, :)), item.Y(order), Blocks=item.Blocks(order));
            new = tableOf(item, item.New);
            [average, low, high] = model.predict(new, Interval="prediction");
            [average2, low2, high2] = changed.predict(new, Interval="prediction");
            testCase.verifyEqual([average2, low2, high2], [average, low, high], RelTol=1e-9);
            testCase.verifyEqual(changed.LeaveOneOut.Residuals, model.LeaveOneOut.Residuals(order), ...
                AbsTol=1e-9*std(item.Y));
        end
        function orderOfMixturePartsDoesNotMatter(testCase)
            item = testCase.Reference.Cases(5);
            order = [3 1 2];
            other = item;
            other.FactorNames = item.FactorNames(order);
            other.Bounds = item.Bounds(order, :);
            other.Runs = item.Runs(:, order);
            theta = item.Theta;
            theta(1:3) = theta(order);
            testCase.verifyEqual( ...
                patworks.doe.internal.processObjective(theta, objectiveData(other)), ...
                item.Objective, RelTol=1e-9);
            % The fixed numbers behind the sets belong to a position, so the
            % averages differ, but by little against their standard error.
            new = tableOf(item, item.New);
            [first, low, high] = modelOf(item).predict(new);
            second = modelOf(other).predict(new);
            testCase.verifyLessThan(abs(first - second), 0.5*(high - low)/(2*1.96));
        end
        function mixturePartsUseTheRangeTheyReach(testCase)
            item = testCase.Reference.Cases(5);
            % Water has the bounds 0.1 to 0.9 but can only be 0.2 to 0.8.
            blends = [0.2 0.5 0.3; 0.8 0.2 0; 0.5 0.35 0.15];
            [unit, labels, space] = coordinatesOf(item, blends);
            testCase.verifyEqual(unit, [0 1 1; 1 0 0; 0.5 0.5 0.5], AbsTol=1e-12);
            testCase.verifySize(labels, [3 0]);
            testCase.verifyEqual([space.FreeDimension, space.NumFactors, space.MinRuns], [2 2 5]);
            % A part without freedom has no length.
            schema = patworks.doe.FactorSchema(["A", "B", "C", "T"], ...
                Types=["mixture", "mixture", "mixture", "continuous"], ...
                Bounds=[0 0.4; 0 0.4; 0.6 1; 10 20]);
            [unit, ~, space] = patworks.doe.internal.processCoordinates(schema, [0.1 0.3 0.6 -1]);
            testCase.verifySize(unit, [1 4]);
            schema = patworks.doe.FactorSchema(["A", "B", "T"], ...
                Types=["mixture", "mixture", "continuous"], Bounds=[0 0.4; 0.6 0.6+1e-12; 10 20]);
            [one, ~, other] = patworks.doe.internal.processCoordinates(schema, [0.4 0.6 0]);
            testCase.verifyEqual(one, 0.5);
            testCase.verifyEqual(other.UnitFactors, 3);
            testCase.verifyEqual([space.FreeDimension, other.FreeDimension], [3 1]);
            testCase.verifyEqual([space.NumFactors, other.NumFactors], [3 2]);
        end

        % --- Leave one out --------------------------------------------------
        function leaveOneOut(testCase, Case)
            item = testCase.Reference.Cases(Case);
            fit = referenceFit(item);
            numRuns = numel(item.Y);
            [residuals, standardized] = deal(zeros(numRuns, 1));
            scaled = (fit.Y - fit.Center)/fit.Scale;
            for k = 1:16
                [each, inErrors] = patworks.doe.internal.leaveOneOut( ...
                    fit.InverseRoot(:, :, k), ones(numRuns, 1), scaled);
                residuals(fit.Order) = residuals(fit.Order) + fit.Weight(k)*fit.Scale*each;
                standardized(fit.Order) = standardized(fit.Order) + fit.Weight(k)*inErrors;
            end
            testCase.verifyEqual(residuals, item.LeaveOneOut, AbsTol=1e-9*fit.Scale);
            testCase.verifyEqual(standardized, item.Standardized, AbsTol=1e-9*max(abs(standardized)));

            % The second-order model with the variances of the same sets.
            schema = schemaOf(item);
            none = schema.decode(array2table(zeros(0, numel(schema.Names)), ...
                VariableNames=cellstr(schema.Names)));
            [~, info] = patworks.doe.modelMatrix(schema, none, Model="quadratic");
            coded = patworks.doe.internal.codeMadeRuns(schema, tableOf(item, item.Runs));
            matrix = patworks.doe.internal.expandTerms(schema, coded, info.Terms);
            testCase.verifyEqual(size(matrix, 2), item.NumTerms);
            covariance = fit.Weight.'*fit.Noise*eye(numRuns);
            if ~isempty(item.Blocks)
                covariance = covariance + ...
                    (fit.Weight.'*fit.BlockVariance)*double(item.Blocks == item.Blocks.');
            end
            [each, inErrors] = patworks.doe.internal.leaveOneOut( ...
                chol(covariance)\eye(numRuns), matrix, (item.Y - fit.Center)/fit.Scale);
            testCase.verifyEqual(fit.Scale*each, item.SecondOrder, AbsTol=1e-8*fit.Scale);
            testCase.verifyEqual(inErrors, item.SecondOrderStandardized, ...
                AbsTol=1e-8*max(abs(inErrors)));
        end
        function errorsOfTheClass(testCase)
            % Summary and order of the runs; runs without a result are NaN.
            item = testCase.Reference.Cases(2);
            y = [item.Y, 2*item.Y + 5];
            y(4, 2) = NaN;
            model = patworks.doe.GaussianProcessModel(schemaOf(item), tableOf(item, item.Runs), y);
            errors = model.LeaveOneOut;
            testCase.verifyEqual(isnan(errors.Residuals), isnan(y));
            testCase.verifyEqual(errors.Error(1), sqrt(mean(errors.Residuals(:, 1).^2)), RelTol=1e-12);
            testCase.verifyEqual(errors.R2(1), ...
                1 - sum(errors.Residuals(:, 1).^2)/sum((item.Y - mean(item.Y)).^2), RelTol=1e-12);
            rest = [1:3, 5:16];
            testCase.verifyEqual(errors.Error(2), sqrt(mean(errors.Residuals(rest, 2).^2)), RelTol=1e-12);
            % Run 7, left out by hand with each parameter set of the model.
            fit = model.Processes(1);
            place = find(fit.Order == 7);
            others = setdiff(1:16, place);
            expected = 0;
            for k = 1:16
                covariance = inv(fit.InverseRoot(:, :, k)*fit.InverseRoot(:, :, k).');
                inverse = inv(covariance(others, others));
                average = sum(inverse*fit.Y(others))/sum(inverse, 'all');
                predicted = average + covariance(place, others)*inverse*(fit.Y(others) - average);
                expected = expected + fit.Weight(k)*(fit.Y(place) - predicted);
            end
            testCase.verifyEqual(errors.Residuals(7, 1), expected, AbsTol=1e-7*fit.Scale);
        end
        function secondOrderModelAgainstLeastSquares(testCase)
            % Without blocks this is the PRESS of the least-squares fit.
            example = testCase.Windows.Example;
            names = reshape(string(example.FactorNames), 1, []);
            schema = patworks.doe.FactorSchema(names, Bounds=example.Bounds);
            runs = array2table(example.PhysicalRuns, VariableNames=names);
            model = patworks.doe.GaussianProcessModel(schema, runs, example.Responses, ...
                ResponseNames=string(example.ResponseNames));
            check = model.secondOrderCheck();
            testCase.verifyEqual(check.R2, example.PredictedR2.', AbsTol=1e-8);
            testCase.verifyEqual(check.NumTerms, 10);
            testCase.verifyEqual(check.NumRuns, [17 17]);
            testCase.verifyEqual(check.AllDefined, [true true]);
            rest = 1:16;
            part = patworks.doe.fitResponseSurface(schema, runs(rest, :), ...
                example.Responses(rest, :), Model="quadratic");
            testCase.verifyEqual(check.Residuals(17, :), example.Responses(17, :) - part.predict(runs(17, :)), ...
                AbsTol=1e-8*std(example.Responses));
            % The process model is worse here: these data come from a quadratic.
            testCase.verifyEqual(model.LeaveOneOut.Error, [4.0 0.245], RelTol=0.06);
            testCase.verifyEqual(check.Error, [1.095 0.155], AbsTol=1e-3);
        end
        function aTermThatRestsOnOneRun(testCase)
            schema = patworks.doe.FactorSchema(["x", "Resin"], Types=["continuous", "categorical"], ...
                Levels={[], ["P", "Q"]});
            x = [-1; -0.6; -0.2; 0.1; 0.5; 0.8; 1; 0.3];
            labels = [repmat("P", 7, 1); "Q"];
            runs = table(x, labels, VariableNames=["x", "Resin"]);
            model = patworks.doe.GaussianProcessModel(schema, runs, x.^2 + 0.1*x + 0.01*sin(9*x));
            check = model.secondOrderCheck();
            testCase.verifyFalse(check.AllDefined);
            testCase.verifyEqual(find(isnan(check.Residuals)), 8);
            testCase.verifyTrue(isfinite(check.Error));
            testCase.verifyFalse(any(isnan(model.LeaveOneOut.Residuals)));
            % Five runs for six terms: no run can be left out.
            item = testCase.Reference.Cases(1);
            few = tableOf(item, item.Runs(1:5, :));
            check = secondOrderCheck(patworks.doe.GaussianProcessModel(schemaOf(item), few, item.Y(1:5)));
            testCase.verifyEqual([check.NumTerms, check.NumRuns], [6 5]);
            testCase.verifyFalse(check.AllDefined);
            testCase.verifyEqual([check.Error, check.R2], [NaN NaN]);
        end
        function shiftedDaysDoNotHideASecondOrderModel(testCase)
            % A quadratic with shifts of a fifth of its range between 3 days.
            schema = patworks.doe.FactorSchema(["a", "b"]);
            [a, b] = ndgrid([-1 -0.4 0.2 1], [-1 -0.3 0.5 1]);
            runs = table(a(:), b(:), VariableNames=["a", "b"]);
            clean = 10 + 2*runs.a - runs.b - 3*runs.a.^2 - 2*runs.b.^2 + runs.a.*runs.b;
            day = [1;2;3;1; 2;3;1;2; 3;1;2;3; 1;2;3;3];
            shift = 0.2*(max(clean) - min(clean))*[1; -1; 0.3];
            y = clean + shift(day) + 0.05*sin(5*(1:16).');
            check = secondOrderCheck(patworks.doe.GaussianProcessModel(schema, runs, y, Blocks=day));
            testCase.verifyGreaterThan(check.R2, 0.9);
            ignored = secondOrderCheck(patworks.doe.GaussianProcessModel(schema, runs, y));
            testCase.verifyLessThan(ignored.R2, check.R2 - 0.05);
        end

        % --- Missing and constant results -----------------------------------
        function everyResponseHasItsOwnRuns(testCase)
            item = testCase.Reference.Cases(4);
            runs = tableOf(item, item.Runs);
            y = [item.Y, item.Y.^2, repmat(3, 18, 1)];
            y([2 9 17], 2) = NaN;
            y(1, 3) = NaN;
            model = patworks.doe.GaussianProcessModel(schemaOf(item), runs, y, ...
                ResponseNames=["Yield", "Square", "Color"]);
            has = ~isnan(y(:, 2));
            alone = patworks.doe.GaussianProcessModel(schemaOf(item), runs(has, :), y(has, 2));
            new = tableOf(item, item.New);
            [average, low, high, details] = model.predict(new, Interval="prediction");
            [expected, expectedLow] = alone.predict(new, Interval="prediction");
            testCase.verifyEqual([average(:, 2), low(:, 2)], [expected, expectedLow], RelTol=1e-12);
            % The same result in all runs: that value, without a range.
            testCase.verifyEqual(average(:, 3), repmat(3, 4, 1));
            testCase.verifyEqual([low(:, 3), high(:, 3)], NaN(4, 2));
            testCase.verifyEqual(details.UncertaintyDefined, [true true false]);
            testCase.verifyEqual(isnan(model.RunSD), [false false true]);
            testCase.verifyEqual(isnan(model.LeaveOneOut.R2), [false false true]);
            testCase.verifyEqual(model.LeaveOneOut.Error(3), 0);
            [together, covariance] = model.jointPrediction(new);
            testCase.verifyEqual(together, average, RelTol=1e-12);
            testCase.verifyEqual(sqrt(diag(covariance(:, :, 2))), details.StandardError(:, 2), RelTol=1e-9);
            testCase.verifyTrue(all(isnan(covariance(:, :, 3)), 'all'));
            testCase.verifyTrue(all(isnan(model.secondOrderCheck().Residuals(:, 3))));
            % Tables: one row per response and factor.
            testCase.verifyEqual(model.LengthScales.Response, repelem(["Yield"; "Square"; "Color"], 2));
            testCase.verifyEqual(model.LengthScales.Factor, repmat(["T"; "Time"], 3, 1));
            testCase.verifyEqual(isnan(model.LengthScales.LengthScale), [false(4, 1); true(2, 1)]);
            testCase.verifyEqual(model.LabelCorrelation.Factor, repmat("Resin", 3, 1));
            correlation = model.LabelCorrelation.Correlation(1:2);
            testCase.verifyTrue(all(correlation > 0 & correlation < 1));
        end
        function onlyCategories(testCase)
            schema = patworks.doe.FactorSchema(["Resin", "Acid"], Types=["categorical", "categorical"], ...
                Levels={["P", "Q", "R"], ["HCl", "TFA"]});
            resin = ["P"; "Q"; "R"; "P"; "Q"; "R"; "P"];
            acid = ["HCl"; "HCl"; "HCl"; "TFA"; "TFA"; "TFA"; "HCl"];
            y = [1; 2; 3; 1.5; 2.6; 3.4; 1.1];
            model = patworks.doe.GaussianProcessModel(schema, ...
                table(resin, acid, VariableNames=["Resin", "Acid"]), y);
            testCase.verifyEqual(height(model.LengthScales), 0);
            testCase.verifyEqual(height(model.LabelCorrelation), 2);
            [average, low, high] = model.predict(model.Runs);
            testCase.verifyEqual(average(1), average(7), AbsTol=1e-12);
            testCase.verifyEqual(average, y, AbsTol=0.6);
            testCase.verifyLessThan(low, high);
        end
        function sameModelOnEveryCallAndNoGlobalNumbers(testCase)
            item = testCase.Reference.Cases(1);
            before = RandStream.getGlobalStream().State;
            first = modelOf(item).predict(tableOf(item, item.New));
            clear patworks.doe.internal.fixedNormals     % and without the stored numbers
            second = modelOf(item).predict(tableOf(item, item.New));
            testCase.verifyEqual(second, first);
            testCase.verifyEqual(RandStream.getGlobalStream().State, before);
        end

        % --- Helpers --------------------------------------------------------
        function fixedNumbers(testCase)
            quantiles = sort(patworks.doe.internal.fixedNormals(16, 1));
            testCase.verifyEqual(0.5*erfc(-quantiles/sqrt(2)), ((1:16).' - 0.5)/16, AbsTol=1e-14);
            even = patworks.doe.internal.fixedNormals(16, 5);
            testCase.verifySize(even, [16 5]);
            testCase.verifyEqual(sort(even), repmat(quantiles, 1, 5));
            testCase.verifyEqual(size(unique(even, 'rows'), 1), 16);
            many = patworks.doe.internal.fixedNormals(256, 6, 3);
            testCase.verifyEqual(patworks.doe.internal.fixedNormals(256, 4, 3), many(:, 1:4));
            testCase.verifyEqual(mean(many), zeros(1, 6), AbsTol=1e-12);
            testCase.verifyLessThan(abs(corrcoef(many) - eye(6)), 0.3);
            testCase.verifyNotEqual(patworks.doe.internal.fixedNormals(256, 6, 4), many);
        end
        function expectedDistanceToATarget(testCase)
            cases = testCase.Reference.ExpectedDistance;
            found = patworks.doe.internal.expectedDistance(cases(:, 1), cases(:, 2), cases(:, 3));
            testCase.verifyEqual(found, cases(:, 4), RelTol=1e-10);
            % Exactly known: the distance itself, also on target.
            testCase.verifyEqual(patworks.doe.internal.expectedDistance([2 5], [0 0], 5), [3 0]);
        end
        function madeRunsMayMissABound(testCase)
            schema = patworks.doe.FactorSchema(["T", "A", "B"], ...
                Types=["continuous", "mixture", "mixture"], Bounds=[40 80; 0 0.6; 0.3 1]);
            runs = table([0.3; 0.4; 0.62; 0.295], [40; 82; 60; 80], [0.7; 0.6; 0.38; 0.70], ...
                VariableNames=["A", "T", "B"]);
            [coded, inside] = patworks.doe.internal.codeMadeRuns(schema, runs);
            testCase.verifyEqual(coded, [-1 0.3 0.7; 1.1 0.4 0.6; 0 0.62 0.38; 1 0.295 0.70], AbsTol=1e-12);
            testCase.verifyEqual(inside, [true; false; false; false]);
            testCase.verifyEqual(coded(1, :), table2array(schema.encode(runs(1, :))), AbsTol=1e-15);
            wrong = runs(1, :);
            wrong.T = 84.5;
            testCase.verifyError(@() patworks.doe.internal.codeMadeRuns(schema, wrong), ...
                'patworks:doe:FactorBounds');
            wrong = runs(1, :);
            wrong.A = -0.01;
            wrong.B = 1.01;
            testCase.verifyError(@() patworks.doe.internal.codeMadeRuns(schema, wrong), ...
                'patworks:doe:FactorBounds');
            wrong = runs(1, :);
            wrong.B = 0.68;
            testCase.verifyError(@() patworks.doe.internal.codeMadeRuns(schema, wrong), ...
                'patworks:doe:MixtureSum');
            testCase.verifyError(@() patworks.doe.internal.codeMadeRuns(schema, runs(:, 1:2)), ...
                'patworks:doe:FactorNames');
        end
        function insideMeansThatEncodeAcceptsTheRun(testCase)
            % A part computed as the rest, 1 - 0.7, is above 0.3 by rounding.
            schema = patworks.doe.FactorSchema(["T", "A", "B"], ...
                Types=["continuous", "mixture", "mixture"], Bounds=[0 0.3; 0 0.3; 0.7 1]);
            a = [1 - 0.7; 0.3 + 1e-9; 0.3 + 4e-11; 0.1; 0.1; 0.1; -5e-13; 0.1];
            b = [0.7; 0.7; 0.7; 0.9; 0.9; 0.9; 1; 0.9 + 1e-9];
            t = [0.1; 0.1; 0.1; 1 - 0.7; 0.3 + 1e-12; -1e-18; 0.1; 0.1];
            runs = table(t, a, b, VariableNames=["T", "A", "B"]);
            accepted = true(8, 1);
            for k = 1:8
                try
                    schema.encode(runs(k, :));
                catch exception
                    testCase.verifySubstring(exception.identifier, 'patworks:doe:');
                    accepted(k) = false;
                end
            end
            testCase.verifyGreaterThan(runs{1, "A"}, 0.3);
            testCase.verifyGreaterThan(runs{4, "T"}, 0.3);
            testCase.verifyEqual(accepted, logical([1; 0; 0; 1; 0; 1; 1; 0]));
            [~, inside] = patworks.doe.internal.codeMadeRuns(schema, runs);
            testCase.verifyEqual(inside, accepted);
        end
        function refusalNamesTheAcceptedRange(testCase)
            % A part ends at 0 and at 1, not a tenth of its range farther.
            schema = patworks.doe.FactorSchema(["T", "A", "B"], ...
                Types=["continuous", "mixture", "mixture"], Bounds=[40 80; 0 0.6; 0.4 1]);
            blend = table(60, -0.01, 1.01, VariableNames=["T", "A", "B"]);
            testCase.verifySubstring(messageOf(@() patworks.doe.internal.codeMadeRuns(schema, blend)), ...
                'A needs finite numbers from 0 to 0.66.');
            hot = table(85, 0.5, 0.5, VariableNames=["T", "A", "B"]);
            testCase.verifySubstring(messageOf(@() patworks.doe.internal.codeMadeRuns(schema, hot)), ...
                'T needs finite numbers from 36 to 84.');
        end

        % --- The functions that take a model --------------------------------
        function bestSettingOfASmoothPeak(testCase)
            [model, runs] = peakModel();
            best = patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; -Inf 1.2], Round=false);
            [T, P] = meshgrid(linspace(40, 80, 81), linspace(5, 8, 61));
            grid = table(T(:), P(:), VariableNames=["Temperature", "pH"]);
            values = model.predict(grid);
            testCase.verifyEqual(best.BestAlone(1), max(values(:, 1)), AbsTol=0.1);
            testCase.verifyGreaterThanOrEqual(best.BestAlone(1), max(values(:, 1)) - 1e-9);
            allowed = values(:, 2) <= 1.2;
            testCase.verifyGreaterThanOrEqual(best.Predicted(1), max(values(allowed, 1)) - 1e-6);
            testCase.verifyEqual(best.LimitsMet, [true true]);
            testCase.verifyEqual(best.Predicted, model.predict(best.Setting), AbsTol=1e-9);
            [~, low, high] = model.predict(best.Setting, Interval="prediction");
            testCase.verifyEqual([best.Lower; best.Upper], [low; high]);
            % The run made at 81 degrees is outside; no setting is.
            testCase.verifyEqual(max(runs.Temperature), 81);
            testCase.verifyLessThanOrEqual(best.Setting.Temperature, 80);
            % The range of a new run inside the limit costs yield.
            careful = patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; -Inf 1.2], Require="interval");
            testCase.verifyTrue(careful.AllLimitsMet);
            testCase.verifyLessThanOrEqual(careful.Upper(2), 1.2 + 1e-6);
            testCase.verifyLessThan(careful.Predicted(1), best.Predicted(1));
            testCase.verifyTrue(careful.Rounded);

            check = patworks.doe.confirmRuns(model, best.Setting, best.Predicted + [0 0; 0.1 0; -0.1 0]);
            [~, low, high] = model.predict(best.Setting, Interval="prediction", NumNewRuns=3);
            testCase.verifyEqual([check.Lower, check.Upper], [low; high].');
            testCase.verifyEqual(check.Inside, [true; true]);
            ranked = patworks.doe.optimizeCandidates(model, grid(1:20:end, :), Goals=["maximize", "minimize"], ...
                Bounds=[0 100; 0 5], TopK=2);
            testCase.verifyEqual(ranked.Prediction, model.predict(ranked.PhysicalRuns), AbsTol=1e-9);
            testCase.verifyGreaterThanOrEqual(ranked.Desirability(1), ranked.Desirability(2));
            testCase.verifyError(@() patworks.doe.designSpaceMC(model, [0 100; 0 5]), ...
                'patworks:doe:InvalidModels');
        end
        function regionWithTwoKindsOfModel(testCase)
            [model, runs, y] = peakModel();
            inside = runs.Temperature <= 80;
            line = patworks.doe.fitResponseSurface(model.Schema, runs(inside, :), y(inside, 2));
            region = patworks.doe.goalRegion({model, line}, Limits=[60 Inf; -Inf 1.5; -Inf 1.5], ...
                GridSize=21, Require="interval");
            [yield, low, high] = model.predict(region.Settings, Interval="prediction");
            [plain, ~, plainHigh] = line.predict(region.Settings, Interval="prediction");
            testCase.verifyEqual(reshape(region.Predicted, [], 3), [yield, plain], AbsTol=1e-8);
            testCase.verifyEqual(reshape(region.Upper, [], 3), [high, plainHigh], AbsTol=1e-8);
            testCase.verifyEqual(reshape(region.AllMet, [], 1), ...
                low(:, 1) >= 60 & high(:, 2) <= 1.5 & plainHigh <= 1.5);
            testCase.verifyGreaterThan(region.RegionShare, 0);
            testCase.verifyLessThan(region.RegionShare, 1);
        end
        function constantResponseWithALimit(testCase)
            [model, runs, y] = peakModel();
            model = patworks.doe.GaussianProcessModel(model.Schema, runs, [y(:, 1), repmat(2, height(runs), 1)]);
            best = patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; -Inf 1]);
            testCase.verifyEqual(best.LimitsMet, [true false]);
            testCase.verifySubstring(char(best.Scope), 'response 2');
            testCase.verifyEqual(best.ResponseRange(2), 0);
            testCase.verifyError(@() patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; -Inf 3], Require="interval"), 'patworks:doe:GoalSettings');
            % The reason is the constant response and not a lack of runs.
            testCase.verifySubstring(messageOf(@() patworks.doe.findBestSetting(model, ...
                Goals=["maximize", "limit"], Limits=[-Inf Inf; -Inf 3], Require="interval")), ...
                'all results of this response are the same');
            testCase.verifySubstring(messageOf(@() patworks.doe.goalRegion(model, ...
                Limits=[-Inf Inf; -Inf 3], Require="interval")), 'not defined for response 2');
            alone = patworks.doe.GaussianProcessModel(model.Schema, runs, repmat(2, height(runs), 1));
            best = patworks.doe.findBestSetting(alone, Goals="limit", Limits=[-Inf 3]);
            testCase.verifyTrue(best.AllLimitsMet);
            testCase.verifyEqual([best.Predicted, best.Lower, best.Upper], [2 NaN NaN]);
            testCase.verifySubstring(char(best.Scope), 'all results of a response are the same');
        end
        function scoreOfValuesIsTheScoreOfASetting(testCase)
            model = peakModel();
            fitted = patworks.doe.internal.responseModels(model, 0.95);
            coded = [0 0; 0.5 -0.5; -1 1; 0.9 0.9];
            options = struct('Goals', ["maximize", "minimize"], 'Limits', [50 Inf; -Inf 1.6], ...
                'Targets', [], 'Importance', [2 1]);
            goals = patworks.doe.internal.goalSettings(options, 2);
            goals.Range = [60 2];
            goals = patworks.doe.internal.goalScales(goals, [90 0.5], [20 0.5], [90 2.5]);
            testCase.verifyEqual(goals.Ends, [50 90; 0.5 1.6]);
            values = patworks.doe.internal.predictResponses(fitted, coded);
            [score, kept, desirability] = patworks.doe.internal.goalScore(fitted, goals, coded, 1);
            [given, givenKept, givenDesirability] = patworks.doe.internal.scoreOfValues( ...
                goals, values, values, values, [], fitted.Tolerance);
            testCase.verifyEqual([given, givenDesirability], [score, desirability], AbsTol=1e-12);
            testCase.verifyEqual(givenKept, kept);
            % By hand: two scales, weights 2 and 1; broken limits as a share.
            byHand = zeros(4, 1);
            for k = 1:4
                broken = max((50 - values(k, 1))/60, (values(k, 2) - 1.6)/2);
                one = min(max((values(k, 1) - 50)/40, 0), 1);
                two = min(max((1.6 - values(k, 2))/1.1, 0), 1);
                byHand(k) = (one^2*two)^(1/3);
                if broken > 0, byHand(k) = -broken; end
            end
            testCase.verifyEqual(given, byHand, AbsTol=1e-8);
            testCase.verifyTrue(any(byHand > 0) && any(byHand < 0));
        end

        % --- Refusals -------------------------------------------------------
        function wrongInputsAreRefused(testCase)
            item = testCase.Reference.Cases(1);
            schema = schemaOf(item);
            runs = tableOf(item, item.Runs);
            make = @(varargin) patworks.doe.GaussianProcessModel(schema, varargin{:});
            testCase.verifyError(@() make(runs(1:4, :), item.Y(1:4)), 'patworks:doe:TooFewResults');
            y = [item.Y, item.Y];
            y(1:6, 2) = NaN;
            testCase.verifyError(@() make(runs, y), 'patworks:doe:TooFewResults');
            testCase.verifyError(@() make(runs, item.Y(1:9)), 'patworks:doe:ResponseSize');
            testCase.verifyError(@() make(runs, [item.Y(1:9); Inf]), 'patworks:doe:ResponseSize');
            testCase.verifyError(@() make(runs, item.Y, 'ResponseNames', ["a", "b"]), ...
                'patworks:doe:ResponseSize');
            testCase.verifyError(@() make(runs, item.Y, 'Blocks', [1 2 3]), 'patworks:doe:Blocks');
            far = runs;
            far.T(1) = 90;
            testCase.verifyError(@() make(far, item.Y), 'patworks:doe:FactorBounds');
            model = make(runs, item.Y);
            testCase.verifyError(@() model.predict(far), 'patworks:doe:FactorBounds');
            testCase.verifyError(@() model.predict(runs, NumNewRuns=2), 'patworks:doe:NewRuns');
            % Seven factors need eight results.
            many = patworks.doe.FactorSchema("x" + (1:7));
            settings = array2table(2*mod((1:7).'*[1 2 3 4 5 6 7], 8)/7 - 1, VariableNames="x" + (1:7));
            testCase.verifyError(@() patworks.doe.GaussianProcessModel(many, settings, (1:7).'), ...
                'patworks:doe:TooFewResults');
        end
    end
end

% --- Reading a case of the reference ----------------------------------------
function schema = schemaOf(item)
    names = reshape(string(item.FactorNames), 1, []);
    types = reshape(string(item.Types), 1, []);
    bounds = item.Bounds;
    bounds(types == "categorical", :) = NaN;
    levels = cell(1, numel(names));
    levels(types == "categorical") = {reshape(string(item.Labels), 1, [])};
    schema = patworks.doe.FactorSchema(names, Types=types, Bounds=bounds, Levels=levels);
end

function runs = tableOf(item, values)
    types = reshape(string(item.Types), 1, []);
    names = reshape(string(item.FactorNames), 1, []);
    runs = array2table(values, VariableNames=names);
    for name = names(types == "categorical")
        labels = string(item.Labels);
        runs.(name) = reshape(labels(runs.(name)), [], 1);
    end
end

function block = blocksOf(item)
    block = ones(numel(item.Y), 1);
    if ~isempty(item.Blocks), block = item.Blocks; end
end

function model = modelOf(item)
    model = patworks.doe.GaussianProcessModel(schemaOf(item), tableOf(item, item.Runs), item.Y, ...
        Blocks=blocksOf(item));
end

function [unit, labels, space] = coordinatesOf(item, values)
    schema = schemaOf(item);
    coded = patworks.doe.internal.codeMadeRuns(schema, tableOf(item, values));
    [unit, labels, space] = patworks.doe.internal.processCoordinates(schema, coded);
end

function data = objectiveData(item)
    % The runs in the order of the reference; fitProcess sorts them.
    [unit, labels, space] = coordinatesOf(item, item.Runs);
    block = blocksOf(item);
    data = struct('Y', (item.Y - mean(item.Y))/std(item.Y), ...
        'Pairs', patworks.doe.internal.processPairs(unit, labels, unit, labels), ...
        'SameBlock', double(block == block.'), ...
        'Layout', patworks.doe.internal.processPrior(size(unit, 2), size(labels, 2), ...
        max(block) > 1, space.FreeDimension));
end

function fit = referenceFit(item)
    % The fit of the class, with the parameter sets of the reference.
    fit = patworks.doe.internal.processFactors(modelOf(item).Processes, item.Sets, item.Weights);
end

function text = messageOf(call)
    % The text of the error that CALL raises; empty when there is none.
    text = '';
    try
        call();
    catch exception
        text = exception.message;
    end
end

function [scale, average, total, noise, shift] = directPrediction(model, new)
    % Average over the sets with explicit inverses: two continuous factors and
    % blocks. TOTAL is the covariance of the true response, NOISE and SHIFT are
    % the variances of a run and of a block.
    fit = model.Processes;
    low = model.Schema.Bounds(:, 1).';
    width = diff(model.Schema.Bounds, 1, 2).';
    old = (table2array(model.Runs) - low)./width;
    settings = (table2array(new) - low)./width;
    block = model.Blocks;
    scale = std(model.Y);
    y = (model.Y - mean(model.Y))/scale;
    numNew = size(settings, 1);
    numSets = numel(fit.Weight);
    means = zeros(numNew, numSets);
    spread = zeros(numNew, numNew, numSets);
    for k = 1:numSets
        value = exp(fit.Theta(k, :));            % two lengths, noise, output, block
        within = kernelOf(old, old, value) + value(5)*(block == block.') + (value(3) + 1e-9)*eye(numel(y));
        inverse = inv(within);
        across = kernelOf(settings, old, value);
        center = sum(inverse*y)/sum(inverse, 'all');
        lever = 1 - across*sum(inverse, 2);
        means(:, k) = center + across*inverse*(y - center); %#ok<MINV>
        spread(:, :, k) = kernelOf(settings, settings, value) - across*inverse*across.' + ...
            lever*lever.'/sum(inverse, 'all'); %#ok<MINV>
    end
    middle = means*fit.Weight;
    total = zeros(numNew);
    for k = 1:numSets
        apart = means(:, k) - middle;
        total = total + fit.Weight(k)*(spread(:, :, k) + apart*apart.');
    end
    average = mean(model.Y) + scale*middle;
    total = scale^2*total;
    noise = scale^2*(fit.Weight.'*exp(fit.Theta(:, 3)));
    shift = scale^2*(fit.Weight.'*exp(fit.Theta(:, 5)));
end

function values = kernelOf(a, b, value)
    values = zeros(size(a, 1), size(b, 1));
    for i = 1:size(a, 1)
        for j = 1:size(b, 1)
            r = sqrt(5*sum(((a(i, :) - b(j, :))./value(1:2)).^2));
            values(i, j) = value(4)*(1 + r + r^2/3)*exp(-r);
        end
    end
end

function [model, runs, y] = peakModel()
    % Yield with a peak near 62 degrees and pH 6.4, impurity that rises with
    % both; one run was made just outside the bounds.
    schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[40 80; 5 8]);
    temperature = [40; 44; 48; 52; 56; 60; 64; 68; 72; 76; 81; 58; 62; 66];
    pH = [6.2; 7.6; 5.2; 6.8; 5.8; 7.8; 6.4; 5.4; 7.2; 6; 6.6; 6.2; 6.6; 7];
    runs = table(temperature, pH, VariableNames=["Temperature", "pH"]);
    scatter = sin(7*(1:14).');
    yield = 20 + 70*exp(-((temperature - 62)/14).^2 - ((pH - 6.4)/1.3).^2) + 0.8*scatter;
    impurity = 0.6 + ((temperature - 40)/40).^2 + 0.3*(pH - 5) + 0.03*cos(5*(1:14).');
    y = [yield, impurity];
    model = patworks.doe.GaussianProcessModel(schema, runs, y);
end
