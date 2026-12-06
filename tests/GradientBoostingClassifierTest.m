classdef GradientBoostingClassifierTest < matlab.unittest.TestCase
    %GradientBoostingClassifierTest - Multinomial deviance tree boosting (classification)
    %   Expectations are closed forms (one stage on separable classes) or
    %   numbers from an independent numpy implementation of Friedman's
    %   (2001) K-class TreeBoost with an exhaustive sum-of-squares tree
    %   search (integer predictors, so every split is exact and no split is
    %   within 0.8 % of the runner-up). Tolerance of the pinned numbers:
    %   1e-10. tools/reference_gradient_boosting_classifier.py is that
    %   implementation and prints them.
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function binaryStumpMatchesClosedForm(testCase)
            % Four rows of "a" then two of "b" on one variable. Every row
            % starts at p(b) = b/n; the stump separates the classes; the
            % Newton leaf values sum(r)/sum(p(1-p)) are -n/a and n/b.
            a = 4;
            b = 2;
            n = a + b;
            nu = 0.5;
            X = (1:n).';
            labels = [repmat("a", a, 1); repmat("b", b, 1)];
            model = fit(patworks.classification.GradientBoosting(NumTrees=1, LearningRate=nu, ...
                MaxDepth=1), X, labels);
            logOddsLeft = log(b / a) - nu * n / a;
            logOddsRight = log(b / a) + nu * n / b;
            logistic = @(z) 1 ./ (1 + exp(-z));
            expected = [repmat([1 - logistic(logOddsLeft), logistic(logOddsLeft)], a, 1); ...
                repmat([1 - logistic(logOddsRight), logistic(logOddsRight)], b, 1)];
            testCase.verifyEqual(model.Classes, ["a"; "b"]);
            testCase.verifyEqual(model.InitialScores, [-log(b / a) / 2, log(b / a) / 2], AbsTol=1e-14);
            testCase.verifyEqual(model.predictProba(X), expected, AbsTol=1e-12);
            testCase.verifyEqual(model.decisionFunction(X), ...
                [repmat([-logOddsLeft, logOddsLeft] / 2, a, 1); ...
                repmat([-logOddsRight, logOddsRight] / 2, b, 1)], AbsTol=1e-12);
            testCase.verifyEqual(model.TrainLoss, ...
                -(a * log(1 - logistic(logOddsLeft)) + b * log(logistic(logOddsRight))) / n, AbsTol=1e-12);
            testCase.verifySize(model.Trees, [1 1]);                % one tree for two classes
            tree = model.Trees{1};
            testCase.verifyEqual(tree.Variable, [1; 0; 0]);
            testCase.verifyEqual(tree.Threshold(1), 4.5);
            testCase.verifyEqual(tree.Value(2:3), nu * [-n / a; n / b], AbsTol=1e-12);
            testCase.verifyEqual(model.predict([0; 10]), ["a"; "b"]);
            testCase.verifyEqual(model.NumTreesFitted, 1);
            testCase.verifyEmpty(model.ValidationLoss);
            testCase.verifyFalse(any(model.ValidationRows));
        end

        function threeSeparableClassesMatchClosedForm(testCase)
            % Classes of 3, 4 and 5 rows in order on one variable; trees of
            % depth 2 isolate every class. In the tree of class k the rows
            % of class k have r = 1 - prior_k and the others r = -prior_k,
            % so the leaf values ((K-1)/K)*sum(r)/sum(|r|(1-|r|)) are
            % (2/3)/prior_k and -(2/3)/(1 - prior_k).
            sizes = [3 4 5];
            nu = 0.5;
            X = (1:12).';
            classIndex = repelem((1:3).', sizes.');
            labels = 10 * classIndex;                               % numeric labels 10, 20, 30
            model = fit(patworks.classification.GradientBoosting(NumTrees=1, LearningRate=nu, ...
                MaxDepth=2), X, labels);
            prior = sizes / sum(sizes);
            initial = log(prior) - mean(log(prior));
            scores = zeros(3, 3);                                   % class of the row by class score
            for own = 1:3
                for k = 1:3
                    if own == k
                        leafValue = (2 / 3) / prior(k);
                    else
                        leafValue = -(2 / 3) / (1 - prior(k));
                    end
                    scores(own, k) = initial(k) + nu * leafValue;
                end
            end
            expected = exp(scores) ./ sum(exp(scores), 2);
            testCase.verifyEqual(model.Classes, [10; 20; 30]);
            testCase.verifyEqual(model.InitialScores, initial, AbsTol=1e-14);
            testCase.verifyEqual(sum(model.InitialScores), 0, AbsTol=1e-14);
            testCase.verifyEqual(model.predictProba(X), expected(classIndex, :), AbsTol=1e-12);
            testCase.verifyEqual(model.decisionFunction(X), scores(classIndex, :), AbsTol=1e-12);
            testCase.verifySize(model.Trees, [1 3]);                % one tree per class
            testCase.verifyEqual(model.predict(X), labels);
            testCase.verifyClass(model.predict(X), 'double');
        end

        function pinnedThreeClassCaseMatchesIndependentPort(testCase)
            [X, labels, Xnew] = threeClassCase();
            model = fit(patworks.classification.GradientBoosting(NumTrees=3, LearningRate=0.5, ...
                MaxDepth=2), X, labels);
            expectedInitial = [-0.2661692320725906, 0.24465639169340014, 0.021512840379190212];
            expected = [0.12804427621673056, 0.8373012439732578, 0.03465447981001157; ...
                0.4155468241462299, 0.41922765688767305, 0.16522551896609713; ...
                0.8848225663226352, 0.0804687355342715, 0.03470869814309326; ...
                0.039772405473277914, 0.05901671516814143, 0.9012108793585806; ...
                0.13893709147694555, 0.7322241922784593, 0.1288387162445953; ...
                0.039772405473277914, 0.05901671516814143, 0.9012108793585806; ...
                0.039772405473277914, 0.05901671516814143, 0.9012108793585806; ...
                0.10052709580577894, 0.35825550526351957, 0.5412173989307014; ...
                0.053534804489381936, 0.758565194614488, 0.1879000008961299; ...
                0.7204931065261834, 0.20049000480459056, 0.07901688866922613; ...
                0.03902388926619993, 0.901429768519378, 0.059546342214422156; ...
                0.4155468241462299, 0.41922765688767305, 0.16522551896609713];
            expectedNew = [0.5770483117223387, 0.3596664718181033, 0.06328521645955805; ...
                0.1447723243798191, 0.34063285465961657, 0.5145948209605643; ...
                0.039772405473277914, 0.05901671516814143, 0.9012108793585806; ...
                0.39541534079076507, 0.58055641294106, 0.024028246268174982; ...
                0.062013130637083295, 0.8786994359847312, 0.059287433378185345; ...
                0.22751243538001642, 0.5396985811912142, 0.2327889834287695];
            expectedScores = [1.2744636555544608, 0.8017147982388689, -0.9358105819720244; ...
                -0.8603506910514908, -0.004707798059011559, 0.40786681283106724; ...
                -1.2755269305804313, -0.880879560873209, 1.8450390079759023; ...
                1.4802309318116809, 1.8642812000040674, -1.3204757101759796; ...
                -1.2755269305804313, 1.3755698229554825, -1.3204757101759796; ...
                -1.2755269305804313, -0.411721027751666, -1.2525994357924475];
            expectedLoss = [0.6020278038432574, 0.4222721604268842, 0.33275087783498075];
            expectedImportance = [3.6738045932500696, 3.6300374149868904];

            P = model.predictProba(X);
            testCase.verifyEqual(model.Classes, ["a"; "b"; "c"]);
            testCase.verifyEqual(model.InitialScores, expectedInitial, AbsTol=1e-10);
            testCase.verifyEqual(P, expected, AbsTol=1e-10);
            testCase.verifyEqual(model.predictProba(Xnew), expectedNew, AbsTol=1e-10);
            testCase.verifyEqual(model.decisionFunction(Xnew), expectedScores, AbsTol=1e-10);
            testCase.verifyEqual(model.ImpurityImportance, expectedImportance, AbsTol=1e-10);
            testCase.verifySize(model.Trees, [3 3]);
            testCase.verifyEqual(model.NumTreesFitted, 3);

            % Probabilities are proper.
            testCase.verifyGreaterThan(P, 0);
            testCase.verifyLessThan(P, 1);
            testCase.verifyEqual(sum(P, 2), ones(12, 1), AbsTol=1e-12);
            [~, top] = max(expected, [], 2);
            testCase.verifyEqual(model.predict(X), model.Classes(top));

            % The loss per stage. A decrease at every stage is not a theorem
            % (each leaf takes one Newton step, not a line search), so the
            % independently computed values are pinned; they do decrease here.
            testCase.verifyEqual(model.TrainLoss, expectedLoss, AbsTol=1e-10);
            testCase.verifyLessThan(diff(model.TrainLoss), 0);

            % Staged probabilities reproduce the losses and end at predictProba.
            stages = model.predictStages(X);
            testCase.verifySize(stages, [12 3 3]);
            testCase.verifyEqual(stages(:, :, end), P, AbsTol=1e-12);
            [~, codes] = ismember(labels, model.Classes);
            for stage = 1:3
                testCase.verifyEqual(meanLogLoss(stages(:, :, stage), codes), ...
                    expectedLoss(stage), AbsTol=1e-10);
            end
        end

        function pinnedTwoClassCaseUsesOneTreePerStage(testCase)
            [X, codes, Xnew] = twoClassCase();
            names = ["no"; "yes"];
            labels = categorical(names(codes));
            model = fit(patworks.classification.GradientBoosting(NumTrees=3, LearningRate=0.6, ...
                MaxDepth=2), X, labels);
            expected = [0.6621693151056959, 0.33783068489430423; ...
                0.6621693151056959, 0.33783068489430423; ...
                0.6621693151056959, 0.33783068489430423; ...
                0.523617653390253, 0.4763823466097469; ...
                0.22342688901099228, 0.7765731109890077; ...
                0.9317848803778266, 0.0682151196221734; ...
                0.9317848803778266, 0.0682151196221734; ...
                0.8891574974292313, 0.11084250257076868; ...
                0.9289481213144909, 0.07105187868550922; ...
                0.523617653390253, 0.4763823466097469];
            expectedNew = [0.9598242812432322, 0.040175718756767904; ...
                0.9317848803778266, 0.0682151196221734; ...
                0.6621693151056959, 0.33783068489430423; ...
                0.6621693151056959, 0.33783068489430423; ...
                0.523617653390253, 0.4763823466097469; ...
                0.6621693151056959, 0.33783068489430423];
            expectedLoss = [0.48841864180445704, 0.44441570272732084, 0.3883560835143923];
            expectedImportance = [0.4620400342498787, 0.5979310419826285];

            P = model.predictProba(X);
            testCase.verifySize(model.Trees, [3 1]);                % not two mirrored trees
            testCase.verifyEqual(model.InitialScores, ...
                [0.42364893019360184, -0.42364893019360184], AbsTol=1e-10);
            testCase.verifyEqual(P, expected, AbsTol=1e-10);
            testCase.verifyEqual(model.predictProba(Xnew), expectedNew, AbsTol=1e-10);
            testCase.verifyEqual(model.TrainLoss, expectedLoss, AbsTol=1e-10);
            testCase.verifyEqual(model.ImpurityImportance, expectedImportance, AbsTol=1e-10);
            testCase.verifyEqual(sum(P, 2), ones(10, 1), AbsTol=1e-12);
            testCase.verifyGreaterThan(P, 0);
            testCase.verifyLessThan(P, 1);
            scores = model.decisionFunction(X);
            testCase.verifySize(scores, [10 2]);
            testCase.verifyEqual(sum(scores, 2), zeros(10, 1), AbsTol=1e-12);
            testCase.verifyEqual(scores(:, 2) - scores(:, 1), log(expected(:, 2) ./ expected(:, 1)), ...
                AbsTol=1e-9);
            [~, top] = max(expected, [], 2);
            predicted = model.predict(X);
            testCase.verifyClass(predicted, 'categorical');
            testCase.verifyEqual(predicted, model.Classes(top));
            testCase.verifyEqual(model.score(X, labels), mean(top == codes), AbsTol=1e-12);
        end

        function labelTypesRoundTrip(testCase)
            [X, codes] = twoClassCase();
            template = patworks.classification.GradientBoosting(NumTrees=3, LearningRate=0.6, MaxDepth=2);
            names = ["no"; "yes"];
            reference = template.fit(X, names(codes));
            P = reference.predictProba(X);
            [~, top] = max(P, [], 2);
            testCase.verifyClass(reference.predict(X), 'string');
            testCase.verifyEqual(reference.predict(X), names(top));

            numbers = [-1; 4];
            numeric = template.fit(X, numbers(codes));
            testCase.verifyEqual(numeric.Classes, numbers);
            testCase.verifyEqual(numeric.predict(X), numbers(top));
            testCase.verifyEqual(numeric.predictProba(X), P);

            asCell = template.fit(X, cellstr(names(codes)));
            testCase.verifyTrue(iscellstr(asCell.predict(X)));
            testCase.verifyEqual(asCell.predict(X), cellstr(names(top)));
            testCase.verifyEqual(asCell.predictProba(X), P);

            flags = [false; true];
            logicals = template.fit(X, flags(codes));
            testCase.verifyClass(logicals.predict(X), 'logical');
            testCase.verifyEqual(logicals.predict(X), flags(top));

            % Labels as a row vector: same model.
            rowLabels = template.fit(X, reshape(names(codes), 1, []));
            testCase.verifyEqual(rowLabels.predictProba(X), P);
        end

        function sameSeedGivesSameModelAndGlobalStreamIsUntouched(testCase)
            [X, labels] = overlappingClasses(60);
            newModel = @(seed) patworks.classification.GradientBoosting(NumTrees=15, LearningRate=0.3, ...
                MaxDepth=2, Subsample=0.6, NumPredictorsToSample=2, Seed=seed);
            first = fit(newModel(4), X, labels);
            second = fit(newModel(4), X, labels);
            other = fit(newModel(5), X, labels);
            testCase.verifyEqual(second.predictProba(X), first.predictProba(X));
            testCase.verifyEqual(second.TrainLoss, first.TrainLoss);
            testCase.verifyEqual(second.ImpurityImportance, first.ImpurityImportance);
            testCase.verifyNotEqual(other.predictProba(X), first.predictProba(X));
            P = first.predictProba(X);
            testCase.verifyTrue(all(isfinite(P), 'all'));
            testCase.verifyEqual(sum(P, 2), ones(60, 1), AbsTol=1e-12);
            testCase.verifySize(first.Trees, [15 3]);
            testCase.verifyEqual(numel(first.TrainLoss), 15);
            % The global stream is neither used nor changed.
            state = rng;
            model = fit(newModel(4), X, labels);
            model.predict(X);
            after = rng;
            testCase.verifyEqual(after.State, state.State);
            testCase.verifyEqual(after.Seed, state.Seed);
        end

        function classMissingFromSubsamplesIsHandled(testCase)
            % Class "c" has two rows; half-size subsamples often miss it.
            [X, ~, codes] = overlappingClasses(30);
            codes(codes == 3) = 2;
            codes([5 18]) = 3;
            names = ["a"; "b"; "c"];
            labels = names(codes);
            model = fit(patworks.classification.GradientBoosting(NumTrees=30, LearningRate=0.5, ...
                MaxDepth=2, Subsample=0.5, Seed=11), X, labels);
            P = model.predictProba(X);
            testCase.verifyTrue(all(isfinite(P), 'all'));
            testCase.verifyGreaterThanOrEqual(P, 0);
            testCase.verifyLessThanOrEqual(P, 1);
            testCase.verifyEqual(sum(P, 2), ones(30, 1), AbsTol=1e-12);
            testCase.verifyTrue(all(isfinite(model.TrainLoss)));
            testCase.verifyEqual(model.Classes, names);
            testCase.verifyTrue(all(ismember(model.predict(X), names)));
            testCase.verifyEqual(exp(model.InitialScores) / sum(exp(model.InitialScores)), ...
                [10 18 2] / 30, AbsTol=1e-12);
        end

        function earlyStoppingKeepsTheBestStageAndItsTreesOnly(testCase)
            [X, labels, codes] = overlappingClasses(60);
            patience = 5;
            newModel = @(numTrees) patworks.classification.GradientBoosting(NumTrees=numTrees, ...
                LearningRate=0.5, MaxDepth=2, ValidationFraction=0.3, ...
                NumIterationsNoChange=patience, Seed=21);
            model = fit(newModel(200), X, labels);
            kept = model.NumTreesFitted;
            testCase.verifyLessThan(kept, 200 - patience);
            [~, best] = min(model.ValidationLoss);
            testCase.verifyEqual(kept, best);
            testCase.verifyEqual(numel(model.ValidationLoss), kept + patience);
            testCase.verifyEqual(numel(model.TrainLoss), kept + patience);
            testCase.verifySize(model.Trees, [kept 3]);
            % Stratified hold-out: round(0.3 * 20) rows of every class.
            held = model.ValidationRows;
            testCase.verifyEqual(accumarray(codes(held), 1, [3 1]), [6; 6; 6]);

            % The recorded losses are those of the staged probabilities.
            stagesHeld = model.predictStages(X(held, :));
            stagesFit = model.predictStages(X(~held, :));
            for stage = 1:kept
                testCase.verifyEqual(meanLogLoss(stagesHeld(:, :, stage), codes(held)), ...
                    model.ValidationLoss(stage), AbsTol=1e-12);
                testCase.verifyEqual(meanLogLoss(stagesFit(:, :, stage), codes(~held)), ...
                    model.TrainLoss(stage), AbsTol=1e-12);
            end
            testCase.verifyEqual(stagesHeld(:, :, end), model.predictProba(X(held, :)), AbsTol=1e-12);

            % Importance counts the kept trees only: it is the sum of their
            % split gains, and equals the importance of a model that was
            % never given the discarded stages.
            importance = zeros(1, size(X, 2));
            for t = 1:numel(model.Trees)
                tree = model.Trees{t};
                for node = find(tree.Variable > 0).'
                    importance(tree.Variable(node)) = importance(tree.Variable(node)) + tree.Gain(node);
                end
            end
            testCase.verifyEqual(model.ImpurityImportance, importance, AbsTol=1e-12);
            testCase.verifyGreaterThan(sum(importance), 0);
            short = fit(newModel(kept), X, labels);
            testCase.verifyEqual(short.NumTreesFitted, kept);
            testCase.verifyEqual(short.ValidationRows, held);
            testCase.verifyEqual(short.ImpurityImportance, model.ImpurityImportance, AbsTol=1e-12);
            testCase.verifyEqual(short.predictProba(X), model.predictProba(X), AbsTol=1e-12);
        end

        function errorsHaveIdentifiers(testCase)
            [X, labels] = overlappingClasses(30);
            template = patworks.classification.GradientBoosting(NumTrees=3);
            testCase.verifyError(@() template.fit(X, repmat("a", 30, 1)), ...
                'patworks:classification:TooFewClasses');
            testCase.verifyError(@() template.fit(X, labels(1:29)), ...
                'patworks:classification:InvalidLabels');
            testCase.verifyError(@() template.predict(X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() template.predictProba(X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() template.decisionFunction(X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() template.predictStages(X), 'patworks:estimator:NotFitted');
            model = template.fit(X, labels);
            testCase.verifyError(@() model.predict(X(:, 1:2)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() model.predictStages(X(:, 1:2)), 'patworks:estimator:FeatureMismatch');
            % Two rows per class: round(0.1 * 2) = 0 rows can be held out.
            tiny = patworks.classification.GradientBoosting(NumTrees=3, ValidationFraction=0.1);
            testCase.verifyError(@() tiny.fit(X(1:6, :), labels(1:6)), ...
                'patworks:classification:ValidationFraction');
            testCase.verifyError(@() patworks.classification.GradientBoosting(NumPredictorsToSample="half"), ...
                'patworks:classification:NumPredictorsToSample');
            testCase.verifyError(@() patworks.classification.GradientBoosting(MaxDepth=1.5), ...
                'patworks:classification:NotInteger');
        end

        function valueSemanticsAndSpectralData(testCase)
            [X, labels] = overlappingClasses(30);
            data = patworks.SpectralData(X, Samples=table(labels, 'VariableNames', {'Class'}));
            template = patworks.classification.GradientBoosting(NumTrees=5, MaxDepth=2);
            fromData = template.fit(data);
            fromMatrix = template.fit(X, labels);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fromMatrix.IsFitted);
            testCase.verifyEqual(fromMatrix.NumFeaturesIn, 3);
            testCase.verifyEqual(fromMatrix.NumFeaturesOut, 3);
            testCase.verifyEqual(fromData.predictProba(data), fromMatrix.predictProba(X));
            testCase.verifyEqual(fromData.predict(data), fromMatrix.predict(X));
            testCase.verifyEqual(fromData.score(data), fromMatrix.score(X, labels));
            testCase.verifyEqual(fromMatrix.score(X, labels), mean(fromMatrix.predict(X) == labels), ...
                AbsTol=1e-12);
            % Options are stored as given; "all" variables and integer counts.
            configured = patworks.classification.GradientBoosting(NumTrees=4, ...
                NumPredictorsToSample=2, NumBins=Inf, MaxNumSplits=3, MinLeafSize=2);
            testCase.verifyEqual(configured.NumPredictorsToSample, 2);
            testCase.verifyEqual(template.NumPredictorsToSample, "all");
            limited = configured.fit(X, labels);
            for t = 1:numel(limited.Trees)
                tree = limited.Trees{t};
                testCase.verifyLessThanOrEqual(nnz(tree.Variable), 3);
                testCase.verifyGreaterThanOrEqual(min(tree.NumSamples), 2);
            end
        end

        function worksInPipelineAndCrossValidate(testCase)
            [X, y] = separableClasses();
            pipeline = patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.classification.GradientBoosting(NumTrees=5)});
            fitted = fit(pipeline, X, y);
            testCase.verifyEqual(fitted.predict(X), y);
            testCase.verifyEqual(fitted.score(X, y), 1, AbsTol=1e-14);
            result = patworks.modelSelection.crossValidate(pipeline, X, y, ...
                FoldIDs=repmat((1:3).', 12, 1), NJobs=1);
            testCase.verifyEqual(string(result.Scoring), "accuracy");
            testCase.verifyEqual(result.OutOfFoldPredictions, y);
            testCase.verifyEqual(result.MeanScore, 1, AbsTol=1e-14);
        end
    end
end

function [X, labels, Xnew] = threeClassCase()
    % Twelve rows, two integer variables, three overlapping classes (two
    % rows share x = [3 1] with different classes).
    X = [6 1; 3 1; 7 6; 4 5; 1 2; 5 6; 5 6; 3 3; 4 3; 2 1; 6 4; 3 1];
    codes = [2 2 1 3 2 3 3 3 2 1 2 1].';
    names = ["a"; "b"; "c"];
    labels = names(codes);
    Xnew = [0 0; 2.4 3.6; 3.7 5.2; 8 1; 4.6 2.2; 6.3 7];
end

function [X, codes, Xnew] = twoClassCase()
    % Ten rows, two integer variables, classes 7 : 3, not separable.
    X = [4 5; 4 5; 4 5; 7 2; 4 4; 3 2; 1 3; 6 1; 3 7; 7 2];
    codes = [1 2 1 1 2 1 1 1 1 2].';
    Xnew = [0 0; 3.2 2.7; 4.4 4.6; 8 6; 6.6 1.7; 3.8 9];
end

function [X, labels, codes] = overlappingClasses(n)
    % Three interleaved classes with overlap; no random numbers.
    t = (1:n).';
    codes = mod(t - 1, 3) + 1;
    X = [(codes - 1) + 0.9 * sin(7 * t), cos(3 * t) + 0.5 * (codes == 3), sin(11 * t + 1)];
    names = ["a"; "b"; "c"];
    labels = names(codes);
end

function [X, y] = separableClasses()
    % Three tight clusters of twelve rows, numeric labels.
    t = linspace(-0.25, 0.25, 12).';
    X = [[-3 + t, 0.1 * t]; [3 + t, -0.1 * t]; [t, 3 + 0.1 * t]];
    y = [repmat(-3, 12, 1); repmat(7, 12, 1); repmat(21, 12, 1)];
end

function value = meanLogLoss(P, codes)
    % Mean of -log(probability of the true class), clipped at eps as documented.
    n = numel(codes);
    value = -mean(log(max(P(sub2ind(size(P), (1:n).', codes)), eps)));
end
