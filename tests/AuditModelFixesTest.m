classdef AuditModelFixesTest < matlab.unittest.TestCase
    %AuditModelFixesTest - Fixes from the model selection, regression and transfer audit
    %   One test per finding. Expected values are closed forms or computed
    %   independently in the test. PLS with as many components as (full-rank)
    %   variables is ordinary least squares with an intercept, which gives
    %   the reference for the cross-validation engines; the tree, Bayesian
    %   and transfer checks use small designs with known answers.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        %% Model selection
        function screenPLSPoolsEveryRepeatOfARepeatedDesign(testCase)
            % Two repeats of three folds. RMSECV is the mean over the two
            % responses of the RMSE over all 24 held-out predictions; before,
            % only the last repeat was scored and the responses were pooled.
            n = 12;
            t = (1:n).';
            X = wavePredictors(n);
            Y = [X*[1; -2; 0.5] + 0.3*sin(5.1*t), 10*(X*[0.2; 1; -1]) + 2*cos(3.3*t)];
            blocks = {1:4, 5:8, 9:12, 1:3:12, 2:3:12, 3:3:12};
            splits = repmat(struct('TrainIndices', [], 'TestIndices', []), 1, numel(blocks));
            for k = 1:numel(blocks)
                splits(k).TestIndices = blocks{k}.';
                splits(k).TrainIndices = setdiff((1:n).', blocks{k}.');
            end
            stages = {{[]}, {[], patworks.preprocessing.MeanCenter()}};

            result = patworks.modelSelection.screenPLS(stages, [1 3], X, Y, ...
                Splits=splits, Refit=false, NJobs=1);

            models = result.Models;
            testCase.assertEqual(height(models), 4);
            testCase.verifyTrue(all(models.Status == "passed"));
            raw = models(models.Recipe == "Raw" & models.NumComponents == 3, :);
            centred = models(models.Recipe ~= "Raw" & models.NumComponents == 3, :);
            testCase.assertEqual(height(raw), 1);
            testCase.assertEqual(height(centred), 1);

            [prediction, truth] = olsHeldOut(X, Y, splits);       % 24-by-2, both repeats
            expectedRMSECV = mean(sqrt(mean((prediction - truth).^2, 1)));
            design = [ones(n, 1), X];
            calibration = design*(design\Y);
            expectedRMSEC = mean(sqrt(mean((calibration - Y).^2, 1)));
            testCase.verifyEqual(raw.RMSECV, expectedRMSECV, RelTol=1e-9);
            testCase.verifyEqual(centred.RMSECV, expectedRMSECV, RelTol=1e-9);
            testCase.verifyEqual(raw.RMSEC, expectedRMSEC, RelTol=1e-9);

            % One row per sample in the elite pool: the last repeat.
            position = find(result.ElitePool.ModelID == raw.ModelID);
            testCase.assertNumElements(position, 1);
            outOfFold = result.ElitePool.OutOfFoldPredictions{position};
            testCase.assertSize(outOfFold, [n 2]);
            lastRepeat = zeros(n, 2);
            lastRepeat(vertcat(splits(4:6).TestIndices), :) = prediction(n + 1:end, :);
            testCase.verifyEqual(outOfFold, lastRepeat, AbsTol=1e-9);
        end

        function plsCVWorkflowKeepsCellstrFoldIDsInOneWorkflow(testCase)
            % A cellstr of fold labels made struct() build a 24-by-1 struct
            % array, and the workflow failed when called.
            n = 24;
            t = (1:n).';
            X = wavePredictors(n);
            y = X*[1; -2; 0.5] + 4 + 0.3*sin(5.1*t);
            folds = mod((0:n - 1).', 4) + 1;
            letters = {'a'; 'b'; 'c'; 'd'};
            labels = letters(folds);

            workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=3, FoldIDs=labels);
            result = workflow(X, y);

            testCase.assertTrue(isstruct(result) && isscalar(result));
            [prediction, truth] = olsHeldOut(X, y, foldSplits(folds));
            testCase.verifyEqual(result.Score, sqrt(mean((prediction - truth).^2)), RelTol=1e-9);

            fromStrings = patworks.modelSelection.plsCVWorkflow(NumComponents=3, FoldIDs=string(labels));
            other = fromStrings(X, y);
            testCase.verifyEqual(result.Score, other.Score, AbsTol=1e-12);
        end

        function imputedCrossValidateRoutesClassLabelsForAFactory(testCase)
            % A SpectralData with a class column and a numeric response: a
            % classifier given as @() factory must get the class labels, as
            % the template itself does (before, it got the numeric response).
            n = 24;
            t = (1:n).';
            v = 1:10;
            labels = repelem(["a"; "b"; "c"], 8);
            code = repelem((1:3).', 8);
            shapes = [linspace(0, 1, 10); linspace(1, 0, 10); 0.5 + 0.5*sin(v)];
            X = 0.05*sin(0.7*t*v/10 + v) + double(code == 1:3)*shapes + 1;
            X(2, 3) = NaN;
            X(11, 7) = NaN;
            X(15, 9) = NaN;
            X(20, 1) = NaN;
            data = patworks.SpectralData(X, Y=t, ResponseNames="Age", ...
                Samples=table(labels, VariableNames={'Class'}));
            folds = mod((0:n - 1).', 3) + 1;
            factory = @() patworks.classification.PLSDA(NumComponents=2);

            fromFactory = patworks.modelSelection.imputedCrossValidate(factory, data, ...
                FoldIDs=folds, NJobs=1);
            explicit = patworks.modelSelection.imputedCrossValidate(factory, X, labels, ...
                FoldIDs=folds, NJobs=1);
            fromTemplate = patworks.modelSelection.imputedCrossValidate( ...
                patworks.classification.PLSDA(NumComponents=2), data, FoldIDs=folds, NJobs=1);

            testCase.verifyEqual(fromFactory.Scoring, "accuracy");
            testCase.verifyEqual(fromFactory.OutOfFoldPredictions, explicit.OutOfFoldPredictions);
            testCase.verifyEqual(fromFactory.OutOfFoldPredictions, fromTemplate.OutOfFoldPredictions);
            testCase.assertSize(fromFactory.OutOfFoldPredictions, [n 1]);
            testCase.verifyEqual(fromFactory.Score, ...
                mean(fromFactory.OutOfFoldPredictions == labels), AbsTol=1e-12);
        end

        function foldGramPressIsNeverNegativeForExactFits(testCase)
            % Twelve responses that three components fit exactly: the three
            % terms of yy - 2 b'sh + b'Gh b cancel to +/- eps*yy, and a
            % held-out sum of squares must not come out negative.
            n = 24;
            X = wavePredictors(n);
            splits = foldSplits(mod((0:n - 1).', 4) + 1);
            trainRows = {splits.TrainIndices};
            testRows = {splits.TestIndices};
            m = 1:12;
            coefficients = cos(1.3*m + (0:2).');
            Y = X*coefficients + (m - 6);

            gram = patworks.regression.internal.FoldGram.fromSplits(X, trainRows, testRows, true);
            gram = gram.setResponse(Y);
            heldOut = gram.press([], 3, false, 3);
            heldOutSS = gram.YY.';

            testCase.assertSize(heldOut, [4 12]);
            testCase.verifyGreaterThanOrEqual(heldOut, 0);
            testCase.verifyLessThanOrEqual(heldOut, 1e-9*heldOutSS);
        end

        function permutationTestRecomputesCancelledExactFits(testCase)
            % A noise-free response: the batched statistic of the observed
            % order is pure cancellation (sqrt of +/- eps), so it must come
            % from the exact workflow call. The shuffled responses keep the
            % batched engine and match least squares.
            n = 24;
            X = wavePredictors(n);
            y = X*[1; -2; 0.5] + 4;
            folds = mod((0:n - 1).', 4) + 1;
            workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=3, FoldIDs=folds);
            order = [(n:-1:1).', circshift((1:n).', 5)];

            result = patworks.modelSelection.permutationTest(workflow, X, y, ...
                Permutations=order, NJobs=1);

            testCase.verifyTrue(isreal(result.ObservedStatistic));
            testCase.verifyGreaterThanOrEqual(real(result.ObservedStatistic), 0);
            testCase.verifyEqual(result.ObservedStatistic, 0, AbsTol=1e-10);
            splits = foldSplits(folds);
            expectedNull = zeros(2, 1);
            for k = 1:2
                shuffled = y(order(:, k));
                [prediction, truth] = olsHeldOut(X, shuffled, splits);
                expectedNull(k) = sqrt(mean((prediction - truth).^2));
            end
            testCase.verifyEqual(result.NullStatistics, expectedNull, RelTol=1e-8);
            testCase.verifyEqual(result.PValue, 1/3, AbsTol=1e-12);
        end

        %% Trees and selectors
        function binPredictorsCutsAtQuantileRanks(testCase)
            % 100 distinct values in two bins: the cut is the median (50.5),
            % not the midpoint of the two largest values (99.5).
            x = (1:100).';

            [codes, cuts] = patworks.internal.trees.binPredictors(x, 2);
            [~, quartiles] = patworks.internal.trees.binPredictors(x, 4);

            testCase.verifyEqual(cuts, 50.5);
            testCase.verifyEqual(codes, uint16([ones(50, 1); 2*ones(50, 1)]));
            testCase.verifyEqual(quartiles, [25.5; 50.5; 75.5]);
        end

        function selectivityRatioDoesNotDependOnTheUnitsOfX(testCase)
            % Orthogonal columns with sums of squares 2; the PLS direction is
            % [2 1]/sqrt(5), so the explained sums of squares are 1.6 and
            % 0.4 and the ratios 1.6/0.4 and 0.4/1.6 at any scale of X.
            X = [-1 0; 0 -1; 1 0; 0 1];
            y = 2*X(:, 1) + X(:, 2);
            expected = [1.6/0.4, 0.4/1.6];

            for unitScale = [1 1e-6]
                scaled = unitScale*X;
                model = fit(patworks.regression.PLS(NumComponents=1), scaled, y);
                fitted = fit(patworks.featureSelection.SRSelector(model), scaled);
                testCase.verifyEqual(fitted.FeatureScores, expected, RelTol=1e-9);
            end
        end

        function boostingImportanceCountsOnlyTheKeptTrees(testCase)
            % Pairs (+1, -1) at ten x levels: with five rows held out, the
            % first tree fits the level means of the fitting rows and makes
            % the held-out partners worse, so validation loss rises at stage
            % 2 and one tree is kept, whichever rows are held out. Its total
            % gain is the between-level sum of squares of the fitting rows;
            % the discarded second tree used to add a quarter of that.
            x = repelem((1:10).', 2);
            y = repmat([1; -1], 10, 1);
            template = patworks.regression.GradientBoosting(NumTrees=10, LearningRate=0.5, ...
                MaxDepth=32, ValidationFraction=0.25, NumIterationsNoChange=1, Seed=7);

            fitted = fit(template, x, y);

            testCase.assertEqual(fitted.NumTreesFitted, 1);
            testCase.assertNumElements(fitted.Trees, 1);
            testCase.verifyNumElements(fitted.TrainLoss, 2);
            keep = ~fitted.ValidationRows;
            xFit = x(keep);
            yFit = y(keep);
            levelMean = accumarray(xFit, yFit, [10 1], @mean);
            between = sum((levelMean(xFit) - mean(yFit)).^2);
            testCase.verifyGreaterThan(between, 0);
            testCase.verifyEqual(fitted.ImpurityImportance, between, AbsTol=1e-10);
            tree = fitted.Trees{1};
            testCase.verifyEqual(fitted.ImpurityImportance, ...
                sum(tree.Gain(tree.Variable > 0)), AbsTol=1e-12);
        end

        %% Regression
        function bayesianCLSUnconstrainedPosteriorMatchesTheConjugateForm(testCase)
            % Conjugate linear model: C | x is multivariate t with
            % dof = P - K + 2 and scale rss/(P - K) * inv(G), so
            % SD = sqrt(rss/(P-K) * dof/(dof-2) * diag(inv(G))). The noise
            % variance used to enter twice (SD too small by sqrt(rss/(P-K))).
            P = 40;
            K = 3;
            position = linspace(0, 1, P);
            channel = 1:P;
            S = [exp(-((position - 0.25)/0.12).^2); exp(-((position - 0.5)/0.15).^2); ...
                exp(-((position - 0.75)/0.1).^2)];
            X = [[0.2 0.5 0.3]*S + 0.02*sin(37*channel.^2*0.01 + 1); ...
                [0.6 0.1 0.3]*S + 0.05*cos(11.3*channel)];

            result = patworks.regression.bayesianCLS(X, S, Constraint="unconstrained", ...
                NumDraws=4000, NumChains=4, Seed=5, NJobs=1);

            G = S*S.';
            C = (X*S.')/G;
            rss = sum((X - C*S).^2, 2);
            dof = P - K + 2;
            expectedSD = sqrt(rss/(P - K)*dof/(dof - 2)) .* sqrt(diag(G\eye(K))).';
            % E[sigma] with sigma^2 = rss*dof/(P-K)/chi2(dof)
            expectedSigma = sqrt(rss*dof/(P - K)) * gamma((dof - 1)/2)/(sqrt(2)*gamma(dof/2));
            testCase.verifyEqual(result.MAP, C, AbsTol=1e-8);
            testCase.verifyEqual(result.PosteriorSD, expectedSD, RelTol=0.05);
            testCase.verifyEqual(result.NoiseSigmaMean, expectedSigma, RelTol=0.02);
        end

        function bayesianCLSShrinkagePriorAddsItsDimensions(testCase)
            % C | sigma ~ N(0, sigma^2/lambda): after sigma^2 is integrated
            % out, C | x is t with dof = P + 2 (not P - K + 2), centre
            % h/(g + lambda) and scale^2 = (2*s0^2 + rss_lambda)/dof/(g + lambda).
            % Up to 0.20 the SD was too large by about sqrt(8/7) here.
            P = 8;
            lambda = 10;
            position = linspace(0, 1, P);
            S = exp(-((position - 0.5)/0.3).^2);
            x = 0.4*S + 0.05*sin(3.1*(1:P));
            result = patworks.regression.bayesianCLS(x, S, Constraint="unconstrained", ...
                PriorPrecision=lambda, NumDraws=20000, NumChains=4, Seed=7, NJobs=1);

            g = S*S.';
            h = S*x.';
            cHat = h/(g + lambda);
            rssData = sum((x - cHat*S).^2);
            s0Sq = rssData/(P - 1);
            rssLambda = rssData + lambda*cHat^2;
            dof = P + 2;
            scale = sqrt((2*s0Sq + rssLambda)/dof/(g + lambda));
            testCase.verifyEqual(result.MAP, cHat, RelTol=1e-6);
            testCase.verifyEqual(result.PosteriorSD, scale*sqrt(dof/(dof - 2)), RelTol=0.02);
        end

        function bayesianCLSSimplexKeepsItsPriorExponent(testCase)
            % On the simplex the noise-scaled conjugate argument does not
            % hold, so PriorPrecision keeps the 0.20 posterior: exponent
            % (P + 2)/2 and prior noise scale from the penalised residual
            % at the start point. Its SD is computed on a grid along the
            % simplex; adding K (as for "unconstrained") would make it
            % about 20% smaller here.
            P = 6;
            K = 2;
            lambda = 20;
            position = linspace(0, 1, P);
            S = [exp(-((position - 0.3)/0.3).^2); exp(-((position - 0.7)/0.3).^2)];
            x = 0.8*S(1, :) + 0.2*S(2, :) + 0.1*sin(3.1*(1:P));
            result = patworks.regression.bayesianCLS(x, S, Constraint="simplex", ...
                PriorPrecision=lambda, NumDraws=20000, NumWarmup=1000, NumChains=4, ...
                Seed=13, NJobs=1);

            G = S*S.' + lambda*eye(K);
            h = S*x.';
            start = (G + 1e-10*trace(G)/K*eye(K)) \ h;     % the sampler's start
            sorted = sort(start, 'descend');
            shifted = cumsum(sorted) - 1;
            rho = find(sorted - shifted./(1:K).' > 0, 1, 'last');
            start = max(start - shifted(rho)/rho, 0);
            start = start/sum(start);
            s0Sq = (sum(x.^2) - 2*h.'*start + start.'*G*start)/(P - K);
            c1 = linspace(0, 1, 20001);
            C = [c1; 1 - c1];
            rss = sum(x.^2) - 2*h.'*C + sum(C.*(G*C), 1);
            logDensity = -0.5*(P + 2)*log(2*s0Sq + max(rss, 0));
            weight = exp(logDensity - max(logDensity));
            meanC1 = sum(weight.*c1)/sum(weight);
            sdC1 = sqrt(sum(weight.*c1.^2)/sum(weight) - meanC1^2);

            testCase.verifyEqual(result.PosteriorMean(1), meanC1, AbsTol=0.02);
            testCase.verifyEqual(result.PosteriorSD(1), sdC1, RelTol=0.06);
        end

        function bayesianCLSNonnegativeMatchesTheTruncatedPosterior(testCase)
            % Two overlapping pure spectra (posterior correlation about
            % -0.92) and a mixture with no first component: the posterior
            % is the t posterior truncated to C >= 0. Its mean is computed
            % on a grid, independently of the sampler. Up to 0.20 the
            % reflected (abs) proposal was accepted as if symmetric and the
            % posterior means came out about 30% high.
            P = 30;
            position = linspace(0, 1, P);
            channel = 1:P;
            S = [exp(-((position - 0.47)/0.15).^2); exp(-((position - 0.53)/0.15).^2)];
            x = 0.05*sin(37*channel) + 0.03*cos(11*channel);
            result = patworks.regression.bayesianCLS(x, S, Constraint="nonnegative", ...
                NumDraws=20000, NumWarmup=1000, NumChains=4, Seed=11, NJobs=1);

            G = S*S.';
            h = S*x.';
            start = max(G\h, 1e-6);        % the sampler's start and prior scale
            s0Sq = sum((x - start.'*S).^2)/(P - 2);
            grid = linspace(0, 0.4, 1601);
            [c1, c2] = ndgrid(grid, grid);
            rss = sum(x.^2) - 2*(h(1)*c1 + h(2)*c2) + G(1,1)*c1.^2 + ...
                2*G(1,2)*c1.*c2 + G(2,2)*c2.^2;
            logDensity = -0.5*(P + 2)*log(2*s0Sq + max(rss, 0));
            weight = exp(logDensity - max(logDensity, [], 'all'));
            expected = [sum(weight.*c1, 'all'), sum(weight.*c2, 'all')]/sum(weight, 'all');

            testCase.verifyEqual(result.PosteriorMean, expected, RelTol=0.1);
            testCase.verifyGreaterThanOrEqual(min(result.CredibleLower), 0);
        end

        function plsIsEquivariantToTheDataUnits(testCase)
            % The component stopping rule was an absolute eps: with p = 2,
            % q = 3 and data around 1e-5, lambda_max(S*S') ~ 1e-18 < eps and
            % PLS returned zero components (and Coef = 0).
            sample = (1:10).';
            X = [sin(sample), cos(1.7*sample)] + 0.1*sample;
            Y = [X*[1; 2], X*[-1; 0.5] + 0.05*sin(3*sample), 0.3*X(:, 1).^2];
            unit = 1e-5;
            for algorithm = {1, 2, "simpls", "dspls"}
                template = patworks.regression.PLS(NumComponents=2, Algorithm=algorithm{1});
                reference = fit(template, X, Y);
                small = fit(template, unit*X, unit*Y);
                testCase.verifyEqual(small.MaxStableComponents, reference.MaxStableComponents);
                testCase.verifyEqual(small.Coef, reference.Coef, ...
                    AbsTol=1e-10*max(abs(reference.Coef), [], 'all'));
                y = Y(:, 1);
                tinyFit = fit(patworks.regression.PLS(NumComponents=2, Algorithm=algorithm{1}), ...
                    1e-9*X, 1e-9*y);
                testCase.verifyEqual(tinyFit.Coef, fit(patworks.regression.PLS( ...
                    NumComponents=2, Algorithm=algorithm{1}), X, y).Coef, RelTol=1e-8);
            end
        end

        function constantReferenceGetsABiasOnlyCorrection(testCase)
            % mean([98.6 98.6 98.6]) differs from 98.6 by one ulp, which made
            % a constant reference look non-constant and fitted a slope to it.
            base = fit(patworks.regression.MLR(NJobs=1), (-5:5).', (-5:5).');
            reference = 98.6*ones(3, 1);
            measured = [99.1; 98.9; 99.3];

            corrected = fit(patworks.regression.BiasCorrectedRegressor(base), ...
                measured, reference, Input="predictions");

            testCase.verifyFalse(corrected.Statistics.UsedSlope);
            testCase.verifyEqual(corrected.Slope, 1);
            testCase.verifyEqual(corrected.Intercept, 0.5, AbsTol=1e-12);
            testCase.verifyEqual(predict(corrected, 7), 6.5, AbsTol=1e-10);
        end

        function scoreAcceptsARowOfResponses(testCase)
            % fit takes a row of n responses, so score must too (it raised
            % patworks:metrics:PredictionSize). R-squared by hand: the line
            % through (1..4, [0 2 4 10]) explains 51.2 of 56; one stump
            % predicts [2 2 2 10], leaving 8 of 56.
            x = (1:4).';
            y = [0; 2; 4; 10];
            mlr = fit(patworks.regression.MLR(NJobs=1), x, y);
            testCase.verifyEqual(score(mlr, x, y.'), 32/35, AbsTol=1e-12);
            testCase.verifyEqual(score(mlr, x, y), 32/35, AbsTol=1e-12);

            stump = fit(patworks.regression.GradientBoosting(NumTrees=1, LearningRate=1, ...
                MaxDepth=1), x, y);
            testCase.verifyEqual(score(stump, x, y.'), 6/7, AbsTol=1e-12);
            testCase.verifyEqual(score(stump, x, y), 6/7, AbsTol=1e-12);

            % RobustPLS with Alpha=1 and all components is least squares.
            a = (0:63).'*2*pi/64;
            Xr = [2*cos(a), sin(a)] + [3 -5];
            Yr = 4 + Xr*[2; -3] + 0.2*cos(2*a);
            robust = fit(patworks.regression.RobustPLS(NumComponents=2, Alpha=1), Xr, Yr);
            design = [Xr, ones(64, 1)];
            residual = Yr - design*(design\Yr);
            expected = 1 - sum(residual.^2)/sum((Yr - mean(Yr)).^2);
            testCase.verifyEqual(score(robust, Xr, Yr.'), expected, AbsTol=1e-9);
        end

        function kernelModelsScoreARowOfResponses(testCase)
            % The same for LSSVM, GaussianProcess and SVR: R-squared of the
            % model's own predictions, computed here from its definition.
            x = linspace(-1, 1, 12).';
            X = [x, x.^2];
            y = 1 + 2*x - x.^2 + 0.1*sin(9*x);
            lssvm = fit(patworks.regression.LSSVM(Kernel="linear", Gamma=50), X, y);
            testCase.verifyEqual(score(lssvm, X, y.'), ...
                rSquared(y, predict(lssvm, X)), AbsTol=1e-10);

            xg = linspace(0, 1, 8).';
            yg = sin(2*pi*xg) + 0.3*cos(7*xg);
            gp = fit(patworks.regression.GaussianProcess(Optimize=false, Scale=false, ...
                LengthScale=0.3, SignalSD=1, NoiseSD=0.2), xg, yg);
            testCase.verifyEqual(score(gp, xg, yg.'), ...
                rSquared(yg, predict(gp, xg)), AbsTol=1e-10);

            xs = linspace(-1, 1, 30).';
            ys = 2*xs + 1;
            svr = fit(patworks.regression.SVR(Kernel="linear", Scale=false, BoxConstraint=100, ...
                Epsilon=0.01, Tolerance=1e-7, NJobs=1), xs, ys);
            testCase.verifyEqual(score(svr, xs, ys.'), ...
                rSquared(ys, predict(svr, xs)), AbsTol=1e-10);
        end

        %% Adaptation, augmentation and import
        function registrationKeepsRoundedEdgePositionsInsideTheAxis(testCase)
            % Axis 0.1:2:118.1 and MaxShift 4: the first supported channel is
            % 0.1 + 4, and (0.1 + 4) - 4 < 0.1, so the search at -MaxShift
            % asked interp1 for a point one ulp outside the axis (NaN, then
            % patworks:adaptation:NoSpectralStructure).
            axisValues = 0.1 + 2*(0:59);
            band = @(a) exp(-((a - 50.1)/12).^2) + 0.6*exp(-((a - 84.1)/15).^2);
            metadata = struct('XAxis', axisValues, 'XAxisUnits', "nm");
            reference = band(axisValues);
            template = patworks.adaptation.SpectralRegistration(MaxShift=4, Reference=reference);
            model = fit(template, reference, Metadata=metadata);

            [aligned, details] = register(model, band(axisValues - 1.3), Metadata=metadata);

            kept = axisValues(3:58);
            testCase.verifyEqual(details.OutputAxis, kept);
            testCase.verifyEqual(details.Shifts, 1.3, AbsTol=0.05);
            testCase.verifyFalse(details.AtBoundary);
            testCase.verifyEqual(aligned, band(kept), AbsTol=0.02);
        end

        function ccaHandlesUnequalComponentCounts(testCase)
            % The secondary standards have one component and the primary two,
            % so the cross-product of the scores is 1-by-2: diag() of its
            % singular-value matrix built a matrix. The secondary variate t
            % lies in the primary score space (correlation 1) and maps to
            % the part of the primary standards that follows t.
            t = (-2:2).';
            secondary = 5 + t*[1 2 0 -1 3 1];
            primary = 3 + t*[2 1 1 0 -1 2] + (t.^2 - 2)*[0 1 -1 2 0 1];
            template = patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=2);

            fitted = testCase.verifyWarning( ...
                @() fit(template, secondary, Metadata=struct('XSource', primary)), ...
                'patworks:adaptation:RankDeficientStandards');

            testCase.assertSize(fitted.CanonicalCorrelations, [1 1]);
            testCase.verifyEqual(fitted.CanonicalCorrelations, 1, AbsTol=1e-10);
            testCase.verifySize(fitted.Weights, [6 1]);
            testCase.verifySize(fitted.Loadings, [1 6]);
            testCase.verifyEqual(transform(fitted, secondary), 3 + t*[2 1 1 0 -1 2], AbsTol=1e-10);
        end

        function linearPaddingKeepsAShiftedLineStraight(testCase)
            % A straight line shifted by a fraction of a variable stays the
            % same line: the padded ends continue it at k - shift.
            ramp = 1:9;

            forward = patworks.augmentation.internal.fractionalShiftRow(ramp, 1.5, "linear", 0);
            backward = patworks.augmentation.internal.fractionalShiftRow(ramp, -2.25, "linear", 0);

            testCase.verifyEqual(forward, ramp - 1.5, AbsTol=1e-12);
            testCase.verifyEqual(backward, ramp + 2.25, AbsTol=1e-12);
        end

        function readTableReadsDecimalCommaHeaders(testCase)
            % "1100,5" is 1100.5, not 11005. A header where every name could
            % be a thousands group ("1,100") keeps that reading.
            ids = table(["s1"; "s2"], VariableNames={'SampleID'});
            T = [ids, array2table([1 2 3; 4 5 6], VariableNames={'1100,5', '1101,0', '1101,5'})];

            data = patworks.io.readTable(T);

            testCase.verifyEqual(data.Axis, [1100.5 1101 1101.5]);
            testCase.verifyEqual(data.X, [1 2 3; 4 5 6]);
            testCase.verifyEqual(data.Info.SpectraColumns, ["1100,5" "1101,0" "1101,5"]);

            grouped = [ids, array2table([1 2 3; 4 5 6], VariableNames={'1,100', '1,200', '1,300'})];
            data = patworks.io.readTable(grouped);
            testCase.verifyEqual(data.Axis, [1100 1200 1300]);
        end
    end
end

function X = wavePredictors(n)
    % Three smooth, well-conditioned, linearly independent columns.
    t = (1:n).';
    X = [sin(0.9*t), cos(1.7*t), sin(2.3*t + 1)];
end

function [prediction, truth] = olsHeldOut(X, Y, splits)
    % Least squares with an intercept on each training split; the held-out
    % predictions and references stacked split after split.
    prediction = zeros(0, size(Y, 2));
    truth = zeros(0, size(Y, 2));
    for k = 1:numel(splits)
        trainRows = splits(k).TrainIndices;
        testRows = splits(k).TestIndices;
        coefficients = [ones(numel(trainRows), 1), X(trainRows, :)] \ Y(trainRows, :);
        prediction = [prediction; [ones(numel(testRows), 1), X(testRows, :)]*coefficients]; %#ok<AGROW>
        truth = [truth; Y(testRows, :)]; %#ok<AGROW>
    end
end

function splits = foldSplits(folds)
    % One split per fold number, in increasing order.
    levels = unique(folds);
    splits = repmat(struct('TrainIndices', [], 'TestIndices', []), 1, numel(levels));
    for k = 1:numel(levels)
        splits(k).TrainIndices = find(folds ~= levels(k));
        splits(k).TestIndices = find(folds == levels(k));
    end
end

function value = rSquared(truth, prediction)
    value = 1 - sum((truth - prediction).^2)/sum((truth - mean(truth)).^2);
end
