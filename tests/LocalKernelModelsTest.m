classdef LocalKernelModelsTest < matlab.unittest.TestCase
    %LocalKernelModelsTest - LocallyWeightedPLS, KernelPLS and KernelPCA contracts
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function lwplsWithEqualWeightsIsGlobalPLS(testCase)
            [X, y, Xnew] = linearData();
            pls = fit(patworks.regression.PLS(NumComponents=3), X, y);
            reference = pls.predict(Xnew);
            local = fit(patworks.regression.LocallyWeightedPLS(NumComponents=3, ...
                Localization=Inf, DistanceSpace="x", NJobs=1), X, y);
            testCase.verifyEqual(local.predict(Xnew), reference, AbsTol=1e-8);
            wide = fit(patworks.regression.LocallyWeightedPLS(NumComponents=3, ...
                Localization=1e12, NJobs=1), X, y);
            testCase.verifyEqual(wide.predict(Xnew), reference, AbsTol=1e-8);
            scaledPLS = fit(patworks.regression.PLS(NumComponents=2, Scale=true), X, y);
            scaled = scaledPLS.predict(Xnew);
            local = fit(patworks.regression.LocallyWeightedPLS(NumComponents=2, ...
                Localization=Inf, Scale=true, Distance="mahalanobis", NJobs=1), X, y);
            testCase.verifyEqual(local.predict(Xnew), scaled, AbsTol=1e-8);
        end

        function lwplsNeighboursAndWeights(testCase)
            [X, y, Xnew] = linearData();
            model = fit(patworks.regression.LocallyWeightedPLS(NumComponents=2, ...
                NumNeighbors=10, Localization=0.5, NJobs=1), X, y);
            [prediction, details] = model.predict(Xnew);
            testCase.verifySize(prediction, [size(Xnew, 1) 1]);
            testCase.verifySize(details.NeighborIndices, [size(Xnew, 1) 10]);
            testCase.verifyEqual(max(details.Weights, [], 2), ones(size(Xnew, 1), 1));
            testCase.verifyLessThanOrEqual(details.EffectiveNumNeighbors, 10 + 1e-12);
            testCase.verifyEqual(details.NumComponentsUsed, 2 * ones(size(Xnew, 1), 1));
            % Distances in the global score space: nearest neighbour first.
            scores = model.GlobalModel.transform(X);
            query = model.GlobalModel.transform(Xnew(1, :));
            [~, nearest] = min(sum((scores - query).^2, 2));
            testCase.verifyEqual(details.NeighborIndices(1, 1), nearest);
        end

        function lwplsFollowsCurvedResponse(testCase)
            t = linspace(-1, 1, 60).';
            X = [t, t.^2 * 0, sin(3 * t)] + 0.01 * cos(17 * t) * [1 1 1];
            y = t.^3 + t;
            globalModel = fit(patworks.regression.PLS(NumComponents=1), X, y);
            local = fit(patworks.regression.LocallyWeightedPLS(NumComponents=1, ...
                NumNeighbors=12, DistanceSpace="x", NJobs=1), X, y);
            testCase.verifyLessThan(norm(local.predict(X) - y), norm(globalModel.predict(X) - y));
        end

        function kernelPLSWithLinearKernelIsPLS(testCase)
            [X, y, Xnew] = linearData();
            for count = 1:4
                reference = fit(patworks.regression.PLS(NumComponents=count), X, y);
                kernel = fit(patworks.regression.KernelPLS(NumComponents=count, Kernel="linear"), X, y);
                testCase.verifyEqual(kernel.predict(Xnew), reference.predict(Xnew), AbsTol=1e-8);
                testCase.verifyEqual(kernel.predict(X), reference.predict(X), AbsTol=1e-8);
            end
            scaled = fit(patworks.regression.PLS(NumComponents=2, Scale=true), X, y);
            kernel = fit(patworks.regression.KernelPLS(NumComponents=2, Kernel="linear", Scale=true), X, y);
            testCase.verifyEqual(kernel.predict(Xnew), scaled.predict(Xnew), AbsTol=1e-8);
        end

        function kernelPLSTakesTheLeadingModeOfSeveralResponses(testCase)
            % One component of a linear kernel. u and v are orthogonal, and
            % X = [u 2v], Y = [1.25u v] give the squared covariances
            % 4^2*1.25^2 = 25 along u and 4^2*2^2 = 64 along v, so v wins
            % although the first response has the larger variance.
            u = [1; -1; 1; -1];
            v = [1; 1; -1; -1];
            template = patworks.regression.KernelPLS(NumComponents=1, Kernel="linear");
            model = fit(template, [u, 2*v], [1.25*u, v]);
            testCase.verifyEqual(model.predict([u, 2*v]), [zeros(4, 1), v], AbsTol=1e-13);
            % The response with the most variance is orthogonal to X.
            model = fit(template, v, [1.25*u, v]);
            testCase.verifyEqual(model.predict(v), [zeros(4, 1), v], AbsTol=1e-13);
            % Two modes 0.1 percent apart: Y*Y' is twice the projector on
            % both directions, so the X direction with more variance wins.
            Q = [u, v]/2;
            X = Q*diag([sqrt(1.001), 1]);
            model = fit(template, X, Q*[1 1; 1 -1]);
            testCase.verifyEqual(model.predict(X), Q(:, 1)*[1 1], AbsTol=1e-11);
            testCase.verifyGreaterThan(model.XScores.'*Q(:, 1), 0);
        end

        function kernelPLSScoresAreOrthonormalAndTransformMatches(testCase)
            [X, y] = linearData();
            model = fit(patworks.regression.KernelPLS(NumComponents=3, Kernel="rbf"), X, y);
            T = model.XScores;
            testCase.verifyEqual(T.' * T, eye(3), AbsTol=1e-10);
            testCase.verifyEqual(model.transform(X), T, AbsTol=1e-8);
            testCase.verifyGreaterThan(model.FittedKernelScale, 0);
        end

        function kernelPLSFitsNonlinearResponse(testCase)
            stream = RandStream("mt19937ar", "Seed", 3);
            X = rand(stream, 60, 3) * 2 - 1;
            y = sum(X.^2, 2);
            linear = fit(patworks.regression.KernelPLS(NumComponents=3, Kernel="linear"), X, y);
            rbf = fit(patworks.regression.KernelPLS(NumComponents=6, Kernel="rbf"), X, y);
            poly = fit(patworks.regression.KernelPLS(NumComponents=6, Kernel="polynomial", Degree=2), X, y);
            testCase.verifyGreaterThan(rbf.score(X, y), linear.score(X, y) + 0.3);
            testCase.verifyGreaterThan(poly.score(X, y), 0.99);
        end

        function kernelPCAWithLinearKernelIsPCA(testCase)
            [X, ~, Xnew] = linearData();
            pcaModel = fit(patworks.decomposition.PCA(NumComponents=3), X);
            kpca = fit(patworks.decomposition.KernelPCA(NumComponents=3, Kernel="linear"), X);
            expected = pcaModel.transform(Xnew);
            actual = kpca.transform(Xnew);
            signs = sign(sum(expected .* actual, 1));
            testCase.verifyEqual(actual .* signs, expected, AbsTol=1e-8);
            testCase.verifyEqual(abs(kpca.XScores), abs(pcaModel.XScores), AbsTol=1e-8);
            testCase.verifyEqual(reshape(kpca.Eigenvalues / (size(X, 1) - 1), [], 1),  ...
                reshape(pcaModel.ExplainedVariance, [], 1), RelTol=1e-10);
        end

        function kernelPCATransformOfCalibrationGivesScores(testCase)
            [X, ~] = linearData();
            model = fit(patworks.decomposition.KernelPCA(NumComponents=2, Kernel="rbf"), X);
            testCase.verifyEqual(model.transform(X), model.XScores, AbsTol=1e-8);
            testCase.verifyEqual(model.NumFeaturesOut, 2);
            testCase.verifyTrue(all(diff(model.Eigenvalues) <= 0));
        end

        function valueSemanticsAndErrors(testCase)
            [X, y] = linearData();
            template = patworks.regression.KernelPLS(NumComponents=2);
            fitted = template.fit(X, y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyError(@() template.predict(X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() fitted.predict(X(:, 1:3)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() patworks.regression.KernelPLS(KernelScale=-1), ...
                'patworks:regression:KernelScale');
            testCase.verifyError(@() fit(patworks.regression.LocallyWeightedPLS( ...
                NumComponents=50), X, y), 'patworks:regression:TooManyComponents');
            testCase.verifyError(@() patworks.regression.LocallyWeightedPLS(NumNeighbors=2.5), ...
                'patworks:regression:NumNeighbors');
            testCase.verifyError(@() fit(patworks.decomposition.KernelPCA( ...
                NumComponents=50, Kernel="linear"), X), 'patworks:decomposition:TooManyComponents');
            local = patworks.regression.LocallyWeightedPLS(NJobs=1);
            fittedLocal = local.fit(X, y);
            testCase.verifyFalse(local.IsFitted);
            testCase.verifyTrue(fittedLocal.IsFitted);
        end

        function spectralDataMatchesMatrix(testCase)
            [X, y, Xnew] = linearData();
            d = patworks.SpectralData(X, Y=y);
            dnew = patworks.SpectralData(Xnew);
            models = {patworks.regression.LocallyWeightedPLS(NumNeighbors=15, NJobs=1), ...
                patworks.regression.KernelPLS(NumComponents=3)};
            for k = 1:numel(models)
                fromData = models{k}.fit(d);
                fromMatrix = models{k}.fit(X, y);
                testCase.verifyEqual(fromData.predict(dnew), fromMatrix.predict(Xnew), AbsTol=1e-12);
                testCase.verifyEqual(fromData.score(d), fromMatrix.score(X, y), AbsTol=1e-12);
            end
            [scores, kpca] = fitTransform(patworks.decomposition.KernelPCA(NumComponents=2), d);
            testCase.verifyTrue(isnumeric(scores));
            testCase.verifyEqual(scores, kpca.transform(X), AbsTol=1e-12);
            pipe = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.KernelPLS(NumComponents=2)}), d);
            testCase.verifySize(pipe.predict(dnew), [size(Xnew, 1) 1]);
        end
    end
end

function [X, y, Xnew] = linearData()
    n = 30; p = 12;
    t = (1:n).'; v = 1:p;
    X = sin(0.37 * t * v / p + 0.2 * v) + 0.3 * cos(0.9 * t + 0.5 * v) + 0.05 * t / n;
    y = X * linspace(1, -0.5, p).' + 0.02 * sin(2.3 * t);
    s = (1:6).' + 0.5;
    Xnew = sin(0.37 * s * v / p + 0.2 * v) + 0.3 * cos(0.9 * s + 0.5 * v) + 0.05 * s / n;
end
