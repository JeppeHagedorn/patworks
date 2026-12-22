classdef KNNAndDiscriminantTest < matlab.unittest.TestCase
    %KNNAndDiscriminantTest - k-NN classification/regression and LDA/QDA/RDA
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function oneNeighbourReproducesTrainingLabels(testCase)
            [X, labels] = classData();
            for distance = ["euclidean", "cosine", "mahalanobis"]
                model = fit(patworks.classification.KNN(NumNeighbors=1, Distance=distance), X, labels);
                testCase.verifyEqual(model.predict(X), labels, "Distance " + distance);
            end
            regression = fit(patworks.regression.KNN(NumNeighbors=1), X, (1:size(X, 1)).');
            testCase.verifyEqual(regression.predict(X), (1:size(X, 1)).');
        end

        function votesWeightsAndTies(testCase)
            X = [0; 1; 2; 10; 11];
            labels = ["a"; "a"; "b"; "b"; "b"];
            equal = fit(patworks.classification.KNN(NumNeighbors=3), X, labels);
            testCase.verifyEqual(equal.predict(0.9), "a");
            testCase.verifyEqual(equal.predictProba(0.9), [2 1] / 3, AbsTol=1e-12);
            % Two neighbours, one per class: the nearer one decides.
            tie = fit(patworks.classification.KNN(NumNeighbors=2), X, labels);
            testCase.verifyEqual(tie.predict(1.6), "b");
            testCase.verifyEqual(tie.predict(1.4), "a");
            inverse = fit(patworks.classification.KNN(NumNeighbors=3, DistanceWeight="inverse"), X, labels);
            testCase.verifyEqual(inverse.predictProba(1.9), ...
                [1/1.9 + 1/0.9, 1/0.1] / (1/1.9 + 1/0.9 + 1/0.1), AbsTol=1e-12);
            testCase.verifyEqual(inverse.predictProba(2), [0 1]);
            [index, distance] = inverse.findNeighbors(0.9);
            testCase.verifyEqual(index, [2 1 3]);
            testCase.verifyEqual(distance, [0.1 0.9 1.1], AbsTol=1e-12);
            y = [1; 2; 3; 4; 5];
            regression = fit(patworks.regression.KNN(NumNeighbors=2, DistanceWeight="squaredinverse"), X, y);
            testCase.verifyEqual(regression.predict(0.5), 1.5, AbsTol=1e-12);
            testCase.verifyEqual(regression.predict(10), 4);
            many = fit(patworks.regression.KNN(NumNeighbors=50), X, y);
            testCase.verifyEqual(many.predict(0), 3, AbsTol=1e-12);
        end

        function identicalAndCloseRowsKeepTheirDistances(testCase)
            % A stored row is at distance exactly 0 from itself, so with
            % distance weights it decides alone.
            t = (1:60).';
            X = sin(t*(1:9)*0.37) + cos(t*(1:9)*0.11);
            model = fit(patworks.regression.KNN(NumNeighbors=3, DistanceWeight="inverse"), X, t);
            [index, distance] = model.findNeighbors(X);
            testCase.verifyEqual(index(:, 1), t);
            testCase.verifyEqual(distance(:, 1), zeros(60, 1));
            testCase.verifyEqual(model.predict(X), t);
            % One remote row must not merge the neighbours of the others.
            x = [0; 1; 2; 3; 4; 1e10];
            [index, distance] = patworks.internal.neighborSearch([3.8; 1.25], x, 2, "euclidean");
            testCase.verifyEqual(index, [5 4; 2 3]);
            testCase.verifyEqual(distance, [0.2 0.8; 0.25 0.75], AbsTol=1e-14);
        end

        function ldaIsFisherDiscriminant(testCase)
            [X, labels] = twoClassData();
            model = fit(patworks.classification.DiscriminantAnalysis(), X, labels);
            first = X(labels == 1, :);
            second = X(labels == 2, :);
            m1 = mean(first, 1);
            m2 = mean(second, 1);
            Sw = ((first - m1).' * (first - m1) + (second - m2).' * (second - m2)) / (size(X, 1) - 2);
            fisher = Sw \ (m1 - m2).';
            direction = model.Coefficients(:, 1) - model.Coefficients(:, 2);
            testCase.verifyEqual(direction, fisher, RelTol=1e-10);
            testCase.verifyEqual(model.AppliedRegularization, [0 0]);
            % The decision rule is the closed form one, with the prior log-ratio.
            constant = -0.5 * (m1 * (Sw \ m1.') - m2 * (Sw \ m2.')) + log(model.Priors(1) / model.Priors(2));
            closedForm = X * fisher + constant > 0;
            testCase.verifyEqual(model.predict(X) == 1, closedForm);
            scores = model.decisionFunction(X);
            linear = X * model.Coefficients + model.Constants;
            testCase.verifyEqual(scores(:, 1) - scores(:, 2), linear(:, 1) - linear(:, 2), AbsTol=1e-9);
        end

        function qdaPosteriorsAndPooling(testCase)
            [X, labels] = classData();
            qda = fit(patworks.classification.DiscriminantAnalysis(Type="quadratic"), X, labels);
            P = qda.predictProba(X);
            testCase.verifyEqual(sum(P, 2), ones(size(X, 1), 1), AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(min(P, [], "all"), 0);
            testCase.verifyGreaterThanOrEqual(mean(qda.predict(X) == labels), 0.95);
            % Direct Gaussian densities give the same posteriors.
            densities = zeros(size(P));
            for k = 1:3
                rows = X(labels == qda.Classes(k), :);
                S = cov(rows);
                centred = X - mean(rows, 1);
                densities(:, k) = qda.Priors(k) * exp(-0.5 * sum((centred / S) .* centred, 2)) / sqrt(det(S));
            end
            testCase.verifyEqual(P, densities ./ sum(densities, 2), AbsTol=1e-9);
            pooled = fit(patworks.classification.DiscriminantAnalysis(Type="quadratic", Pooling=1), X, labels);
            lda = fit(patworks.classification.DiscriminantAnalysis(Type="linear"), X, labels);
            testCase.verifyEqual(pooled.predictProba(X), lda.predictProba(X), AbsTol=1e-10);
            uniform = fit(patworks.classification.DiscriminantAnalysis(Priors="uniform"), X, labels);
            testCase.verifyEqual(uniform.Priors, ones(1, 3) / 3, AbsTol=1e-15);
            data = qda.diagnostics(X);
            testCase.verifyEqual(data.Posteriors, P, AbsTol=1e-12);
        end

        function singularCovarianceIsShrunk(testCase)
            stream = RandStream("mt19937ar", "Seed", 5);
            X = [randn(stream, 6, 20); randn(stream, 6, 20) + 1];
            labels = [ones(6, 1); 2 * ones(6, 1)];
            lda = fit(patworks.classification.DiscriminantAnalysis(), X, labels);
            testCase.verifyGreaterThan(lda.AppliedRegularization(1), 0);
            testCase.verifyTrue(all(isfinite(lda.predictProba(X)), "all"));
            qda = fit(patworks.classification.DiscriminantAnalysis(Type="quadratic", Regularization=0.5), X, labels);
            testCase.verifyEqual(qda.AppliedRegularization, [0.5 0.5]);
            testCase.verifyGreaterThanOrEqual(mean(qda.predict(X) == labels), 0.75);
            knn = fit(patworks.classification.KNN(Distance="mahalanobis", NumNeighbors=1), X, labels);
            testCase.verifyGreaterThan(knn.AppliedRegularization, 0);
            testCase.verifyError(@() fit(patworks.classification.DiscriminantAnalysis(Priors=[1 2 3]), X, labels), ...
                'patworks:classification:Priors');
            testCase.verifyError(@() patworks.classification.DiscriminantAnalysis(Priors="flat"), ...
                'patworks:classification:Priors');
        end

        function valueSemanticsAndSpectralData(testCase)
            [X, labels] = classData();
            d = patworks.SpectralData(X, Samples=table(labels, 'VariableNames', {'Class'}));
            templates = {patworks.classification.KNN(NumNeighbors=3, Scale=true), ...
                patworks.classification.DiscriminantAnalysis(Type="quadratic")};
            for k = 1:numel(templates)
                fromData = templates{k}.fit(d);
                fromMatrix = templates{k}.fit(X, labels);
                testCase.verifyFalse(templates{k}.IsFitted);
                testCase.verifyEqual(fromData.predictProba(d), fromMatrix.predictProba(X));
                testCase.verifyEqual(fromData.score(d), fromMatrix.score(X, labels));
                testCase.verifyError(@() templates{k}.predict(X), 'patworks:estimator:NotFitted');
            end
            y = X(:, 1) + X(:, 2).^2;
            dr = patworks.SpectralData(X, Y=y);
            template = patworks.regression.KNN(NumNeighbors=4, DistanceWeight="inverse");
            fromData = template.fit(dr);
            fromMatrix = template.fit(X, y);
            testCase.verifyEqual(fromData.predict(dr), fromMatrix.predict(X));
            testCase.verifyEqual(fromData.score(dr), fromMatrix.score(X, y), AbsTol=1e-12);
            pipe = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.classification.DiscriminantAnalysis()}), d);
            testCase.verifyEqual(pipe.score(d), mean(pipe.predict(d) == labels), AbsTol=1e-12);
        end
    end
end

function [X, labels] = classData()
    stream = RandStream("mt19937ar", "Seed", 9);
    X = [randn(stream, 25, 3) * diag([1 0.5 0.3]); ...
        [4 0 0] + randn(stream, 25, 3) * diag([0.3 1 0.5]); ...
        [0 4 2] + randn(stream, 25, 3) * diag([0.6 0.6 1])];
    labels = [repmat("x", 25, 1); repmat("y", 25, 1); repmat("z", 25, 1)];
end

function [X, labels] = twoClassData()
    stream = RandStream("mt19937ar", "Seed", 10);
    mixing = [1 0.4 0; 0.2 1 0.3; 0 0.5 1];
    X = [randn(stream, 30, 3) * mixing; [1.5 -0.5 1] + randn(stream, 20, 3) * mixing];
    labels = [ones(30, 1); 2 * ones(20, 1)];
end
