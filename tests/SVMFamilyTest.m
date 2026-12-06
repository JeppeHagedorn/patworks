classdef SVMFamilyTest < matlab.unittest.TestCase
    %SVMFamilyTest - Native SVM family: SVMDA (C/nu, kernels, Platt), SVR, OneClassSVM
    %   Checks the general SMO solver through each formulation: KKT
    %   conditions at the returned solution, the nu-property, epsilon-tube
    %   residuals, Platt probabilities, and that the default SVMDA path is
    %   still the Platt SMO of earlier releases.

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        % ---------------------------------------------------------- SVMDA
        function defaultSvmdaIsThePlattSolverOfEarlierReleases(testCase)
            [X, y] = twoBlobs(30);
            for kernel = ["linear", "rbf"]
                fitted = patworks.classification.SVMDA(Kernel=kernel, NJobs=1).fit(X, y);
                explicit = patworks.classification.SVMDA(Kernel=kernel, Solver="platt", NJobs=1).fit(X, y);
                testCase.verifyEqual(fitted.decisionFunction(X), explicit.decisionFunction(X));
                % The binary machine is exactly svmBinaryFit on the standardized pair.
                Z = (X - mean(X, 1)) ./ std(X, 0, 1);
                labels = ones(numel(y), 1);
                labels(y == "b") = -1;
                scale = [];
                if kernel == "rbf"
                    scale = fitted.FittedKernelScale;
                end
                settings = struct('Kernel', kernel, 'KernelScale', scale, 'Degree', 3, ...
                    'Coef0', 1, 'Tolerance', 1e-3, 'MaxIterations', 100000, 'CacheSizeMB', 128 / 3);
                direct = patworks.classification.internal.svmBinaryFit(Z, labels, ones(numel(y), 1), settings);
                testCase.verifyEqual(fitted.BinaryModels{1}.Alpha, direct.Alpha);
                testCase.verifyEqual(fitted.BinaryModels{1}.Bias, direct.Bias);
                testCase.verifyEqual(fitted.BinaryModels{1}.SupportIndices, direct.SupportIndices);
            end
        end

        function wss2CsvcSatisfiesKktConditions(testCase)
            [X, y] = twoBlobs(40);
            C = 2;
            model = patworks.classification.SVMDA(Kernel="rbf", KernelScale=1, BoxConstraint=C, ...
                Scale=false, Solver="wss2", Tolerance=1e-7, NJobs=1).fit(X, y);
            testCase.verifyTrue(model.Converged);
            alpha = zeros(numel(y), 1);
            alpha(model.BinaryModels{1}.SupportIndices) = model.BinaryModels{1}.Alpha;
            labels = 1 - 2 * (y == "b");
            margin = labels .* model.diagnostics(X).PairwiseMargins;
            tol = 1e-5;
            testCase.verifyGreaterThanOrEqual(alpha, 0);
            testCase.verifyLessThanOrEqual(alpha, C + 1e-12);
            testCase.verifyEqual(labels.' * alpha, 0, AbsTol=1e-10);
            testCase.verifyGreaterThanOrEqual(margin(alpha == 0), 1 - tol);
            testCase.verifyLessThanOrEqual(margin(alpha >= C), 1 + tol);
            free = alpha > 0 & alpha < C;
            testCase.verifyEqual(margin(free), ones(nnz(free), 1), AbsTol=tol);
            % Same QP as the Platt solver: same dual objective.
            platt = patworks.classification.SVMDA(Kernel="rbf", KernelScale=1, BoxConstraint=C, ...
                Scale=false, Solver="platt", Tolerance=1e-7, NJobs=1).fit(X, y);
            testCase.verifyEqual(model.Convergence{1}.DualObjective, ...
                platt.Convergence{1}.DualObjective, RelTol=1e-5);
        end

        function nuSvcHasTheNuProperty(testCase)
            [X, y] = twoBlobs(40, 0.8);
            n = numel(y);
            labels = 1 - 2 * (y == "b");
            for nu = [0.2 0.4 0.6]
                model = patworks.classification.SVMDA(Type="nu", Nu=nu, Kernel="rbf", ...
                    Tolerance=1e-6, NJobs=1).fit(X, y);
                testCase.verifyTrue(model.Converged);
                margin = labels .* model.diagnostics(X).PairwiseMargins;
                supportFraction = numel(model.BinaryModels{1}.SupportIndices) / n;
                marginErrors = mean(margin < 1 - 1e-4);
                testCase.verifyGreaterThanOrEqual(supportFraction, nu - 1 / n, sprintf('nu = %g', nu));
                testCase.verifyLessThanOrEqual(marginErrors, nu + 1 / n, sprintf('nu = %g', nu));
                % KKT of the rescaled problem: free multipliers sit on the margin.
                alpha = model.BinaryModels{1}.Alpha;
                upperBound = model.BinaryModels{1}.UpperBound;
                support = model.BinaryModels{1}.SupportIndices;
                free = alpha < upperBound * (1 - 1e-9);
                testCase.verifyEqual(margin(support(free)), ones(nnz(free), 1), AbsTol=1e-3);
            end
        end

        function nuSvcRejectsInfeasibleNuAndCSettings(testCase)
            [X, y] = twoBlobs(10);
            y(1:15) = "a";   % 15 a, 5 b: nu at most 2*5/20 = 0.5
            testCase.verifyError(@() patworks.classification.SVMDA(Type="nu", Nu=0.6, NJobs=1).fit(X, y), ...
                'patworks:classification:InfeasibleNu');
            testCase.verifyError(@() patworks.classification.SVMDA(Type="nu", ClassWeights="balanced"), ...
                'patworks:classification:ClassWeights');
            testCase.verifyError(@() patworks.classification.SVMDA(Type="nu", Solver="platt"), ...
                'patworks:classification:Solver');
        end

        function plattProbabilitiesAreValidAndSeeded(testCase)
            [X, y] = threeBlobs(15);
            stream = RandStream.getGlobalStream();
            state = stream.State;
            model = patworks.classification.SVMDA(Kernel="rbf", Probability=true, NJobs=1).fit(X, y);
            testCase.verifyEqual(stream.State, state);
            P = model.predictProba(X);
            testCase.verifySize(P, [numel(y), 3]);
            testCase.verifyGreaterThanOrEqual(P, 0);
            testCase.verifyLessThanOrEqual(P, 1);
            testCase.verifyEqual(sum(P, 2), ones(numel(y), 1), AbsTol=1e-10);
            [~, best] = max(P, [], 2);
            testCase.verifyGreaterThan(mean(model.Classes(best) == y), 0.9);
            again = patworks.classification.SVMDA(Kernel="rbf", Probability=true, NJobs=1).fit(X, y);
            testCase.verifyEqual(again.ProbabilityA, model.ProbabilityA);
            testCase.verifyEqual(again.ProbabilityB, model.ProbabilityB);
            % Binary: the probability of the first class follows the margin.
            [Xb, yb] = twoBlobs(20);
            binary = patworks.classification.SVMDA(Probability=true, NJobs=1).fit(Xb, yb);
            Pb = binary.predictProba(Xb);
            margins = binary.diagnostics(Xb).PairwiseMargins;
            testCase.verifyEqual(sum(Pb, 2), ones(numel(yb), 1), AbsTol=1e-12);
            [~, order] = sort(margins);
            testCase.verifyTrue(all(diff(Pb(order, 1)) >= -1e-12));
        end

        function predictProbaNeedsAProbabilityModel(testCase)
            [X, y] = twoBlobs(10);
            model = patworks.classification.SVMDA(NJobs=1).fit(X, y);
            testCase.verifyError(@() model.predictProba(X), 'patworks:classification:NoProbabilityModel');
            testCase.verifyError(@() patworks.classification.SVMDA(Probability=true).predictProba(X), ...
                'patworks:estimator:NotFitted');
        end

        function pairwiseCouplingRecoversConsistentProbabilities(testCase)
            p = [0.5 0.3 0.2; 0.1 0.6 0.3];
            pairs = nchoosek(1:3, 2);
            R = p(:, pairs(:, 1)) ./ (p(:, pairs(:, 1)) + p(:, pairs(:, 2)));
            P = patworks.classification.internal.pairwiseCoupling(R, pairs, 3);
            testCase.verifyEqual(P, p, AbsTol=5e-3);
        end

        function polynomialAndSigmoidKernelsMatchTheirFormulas(testCase)
            A = [1 2; -1 0.5; 0 3];
            B = [0.5 -1; 2 2];
            s = 1.7;
            K = patworks.internal.kernel.kernelMatrix(A, B, "polynomial", s, 2, 0.5);
            testCase.verifyEqual(K, (A * B.' / s^2 + 0.5).^2, AbsTol=1e-14);
            K = patworks.internal.kernel.kernelMatrix(A, B, "sigmoid", s, 3, -0.2);
            testCase.verifyEqual(K, tanh(A * B.' / s^2 - 0.2), AbsTol=1e-14);
            K = patworks.internal.kernel.kernelMatrix(A, B, "rbf", s, 3, 1);
            distance = (A(:, 1) - B(:, 1).').^2 + (A(:, 2) - B(:, 2).').^2;
            testCase.verifyEqual(K, exp(-distance / (2 * s^2)), AbsTol=1e-14);
            [X, y] = twoBlobs(20);
            coef0 = [1 0];   % homogeneous even polynomials cannot separate x from -x
            kernels = ["polynomial", "sigmoid"];
            for k = 1:2
                kernel = kernels(k);
                model = patworks.classification.SVMDA(Kernel=kernel, Degree=2, Coef0=coef0(k), NJobs=1).fit(X, y);
                testCase.verifyGreaterThan(model.score(X, y), 0.85, kernel);
                testCase.verifyNotEmpty(model.FittedKernelScale);
            end
        end

        function svmdaNewOptionsTuneInGridSearch(testCase)
            [X, y] = twoBlobs(15);
            grid = patworks.modelSelection.parameterGrid(struct('Nu', [0.2 0.5], 'KernelScale', [0.5 2]));
            factory = @(p) patworks.classification.SVMDA(Type="nu", Nu=p.Nu, Kernel="rbf", ...
                KernelScale=p.KernelScale, NJobs=1);
            result = patworks.modelSelection.gridSearch(factory, grid, X, y, ...
                FoldIDs=repmat((1:3).', 10, 1), Scoring="accuracy", NJobs=1, ErrorAction="error");
            testCase.verifyEqual(height(result.Results), 4);
            testCase.verifyTrue(isfield(result.BestParameters, 'Nu'));
        end

        % ------------------------------------------------------------ SVR
        function epsilonSvrRecoversALinearSlopeInsideTheTube(testCase)
            x = linspace(-1, 1, 30).';
            y = 2 * x + 1;
            model = patworks.regression.SVR(Kernel="linear", Scale=false, BoxConstraint=100, ...
                Epsilon=0.01, Tolerance=1e-7).fit(x, y);
            testCase.verifyTrue(model.Converged);
            epsilon = model.FittedEpsilon;
            testCase.verifyEqual(epsilon, 0.01 * std(y), RelTol=1e-12);
            residual = y - model.predict(x);
            testCase.verifyLessThanOrEqual(abs(residual), epsilon + 1e-6);
            % The flattest function inside the tube: slope within epsilon of 2.
            testCase.verifyEqual(model.Coef, 2, AbsTol=2 * epsilon);
            testCase.verifyEqual(model.Intercept, 1, AbsTol=2 * epsilon);
            testCase.verifyEqual(model.predict(x), x * model.Coef.' + model.Intercept, AbsTol=1e-10);
        end

        function epsilonSvrSatisfiesKktConditions(testCase)
            [x, y] = noisySine(40);
            C = 5;
            model = patworks.regression.SVR(BoxConstraint=C, Epsilon=0.2, KernelScale=0.5, ...
                Scale=false, Tolerance=1e-7).fit(x, y);
            unit = model.Models{1};
            z = (y - model.YMean) / model.YScale;
            f = (model.predict(x) - model.YMean) / model.YScale;
            r = z - f;
            a = unit.Alpha;
            b = unit.AlphaStar;
            tol = 1e-4;
            testCase.verifyEqual(a .* b, zeros(size(a)), AbsTol=1e-12);
            testCase.verifyEqual(sum(a - b), 0, AbsTol=1e-10);
            inside = a == 0 & b == 0;
            testCase.verifyLessThanOrEqual(abs(r(inside)), 0.2 + tol);
            freeUpper = a > 0 & a < C;
            testCase.verifyEqual(r(freeUpper), 0.2 * ones(nnz(freeUpper), 1), AbsTol=tol);
            freeLower = b > 0 & b < C;
            testCase.verifyEqual(r(freeLower), -0.2 * ones(nnz(freeLower), 1), AbsTol=tol);
            testCase.verifyGreaterThanOrEqual(r(a >= C), 0.2 - tol);
            testCase.verifyLessThanOrEqual(r(b >= C), -0.2 + tol);
        end

        function nuSvrHasTheNuProperty(testCase)
            [x, y] = noisySine(50);
            n = numel(y);
            for nu = [0.2 0.5]
                model = patworks.regression.SVR(Type="nu", Nu=nu, KernelScale=0.5, ...
                    Scale=false, Tolerance=1e-6).fit(x, y);
                testCase.verifyTrue(model.Converged);
                outside = abs(y - model.predict(x)) > model.FittedEpsilon * (1 + 1e-3);
                testCase.verifyLessThanOrEqual(mean(outside), nu + 1 / n);
                testCase.verifyGreaterThanOrEqual(numel(model.Models{1}.SupportIndices) / n, nu - 1 / n);
                testCase.verifyGreaterThan(model.FittedEpsilon, 0);
            end
        end

        function svrFitsOneModelPerResponse(testCase)
            [x, y] = noisySine(30);
            Y = [y, 3 * x.^2 - 1];
            both = patworks.regression.SVR(NJobs=1).fit(x, Y);
            first = patworks.regression.SVR(NJobs=1).fit(x, Y(:, 1));
            second = patworks.regression.SVR(NJobs=1).fit(x, Y(:, 2));
            testCase.verifyEqual(both.predict(x), [first.predict(x), second.predict(x)], AbsTol=1e-12);
            data = both.diagnostics(x, Y);
            testCase.verifySize(data.Residuals, size(Y));
            testCase.verifySize(data.SupportVectorCounts, [1 2]);
            testCase.verifyEqual(both.score(x, Y), ...
                patworks.metrics.r2(Y, both.predict(x), VectorAsSamples=false), AbsTol=1e-14);
        end

        function svrSpectralDataMatchesMatrixAndKeepsValueSemantics(testCase)
            d = spectra();
            template = patworks.regression.SVR(NJobs=1);
            fromData = template.fit(d);
            fromMatrix = template.fit(d.X, d.Y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(d.X), AbsTol=1e-12);
            testCase.verifyEqual(fromData.score(d), fromMatrix.score(d.X, d.Y), AbsTol=1e-12);
            testCase.verifyError(@() template.predict(d.X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() fromData.predict(d.X(:, 1:3)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() patworks.regression.SVR(KernelScale=-1), 'patworks:regression:KernelScale');
        end

        function svrWorksInPipelineAndGridSearch(testCase)
            d = spectra();
            grid = patworks.modelSelection.parameterGrid(struct('BoxConstraint', [1 10], 'Epsilon', [0.05 0.2]));
            factory = @(p) patworks.Pipeline({patworks.decomposition.PCA(NumComponents=3), ...
                patworks.regression.SVR(BoxConstraint=p.BoxConstraint, Epsilon=p.Epsilon, NJobs=1)});
            result = patworks.modelSelection.gridSearch(factory, grid, d, ...
                FoldIDs=repmat((1:4).', 5, 1), Scoring="rmse", NJobs=1, ErrorAction="error");
            testCase.verifyEqual(height(result.Results), 4);
            testCase.verifyTrue(all(isfinite(result.Results.SelectionScore)));
            testCase.verifySize(result.BestEstimator.predict(d), [d.NumSamples, 1]);
        end

        % ---------------------------------------------------- OneClassSVM
        function oneClassSvmFlagsAboutNuOfTheCalibration(testCase)
            X = gaussianCloud(200, 2, 4);
            n = size(X, 1);
            for nu = [0.05 0.1 0.2]
                detector = patworks.outliers.OneClassSVM(Nu=nu, Tolerance=1e-6).fit(X);
                testCase.verifyTrue(detector.Converged);
                alpha = detector.Coefficients;
                testCase.verifyEqual(sum(alpha), nu * n, RelTol=1e-10);
                testCase.verifyLessThanOrEqual(nnz(alpha >= 1) / n, nu);
                testCase.verifyGreaterThanOrEqual(numel(alpha) / n, nu - 1e-12);
                flagged = mean(detector.predict(X) == -1);
                testCase.verifyLessThanOrEqual(flagged, nu + 0.05, sprintf('nu = %g', nu));
                testCase.verifyGreaterThanOrEqual(flagged, nu / 3, sprintf('nu = %g', nu));
                % KKT: non-support samples lie inside, bounded ones outside.
                f = detector.decisionFunction(X);
                inside = true(n, 1);
                inside(detector.SupportIndices) = false;
                testCase.verifyGreaterThanOrEqual(f(inside), -1e-5);
                testCase.verifyLessThanOrEqual(f(detector.SupportIndices(alpha >= 1)), 1e-5);
            end
        end

        function oneClassSvmFlagsDistantSamples(testCase)
            X = gaussianCloud(100, 3, 7);
            detector = patworks.outliers.OneClassSVM(Nu=0.1).fit(X);
            far = [10 10 10; -8 0 9];
            testCase.verifyEqual(detector.predict(far), [-1; -1]);
            testCase.verifyGreaterThan(detector.scoreSamples(far), detector.CriticalValue);
            testCase.verifyEqual(detector.Limit, detector.CriticalValue);
            testCase.verifyEqual(detector.predict(zeros(1, 3)), 1);
            [labels, fitted] = patworks.outliers.OneClassSVM(Nu=0.1).fitPredict(X);
            testCase.verifyEqual(labels, fitted.predict(X));
            testCase.verifyEqual(fitted.predictResiduals(X), -fitted.decisionFunction(X) / fitted.Rho, ...
                AbsTol=1e-12);
        end

        function oneClassSvmSpectralDataAndErrors(testCase)
            d = spectra();
            template = patworks.outliers.OneClassSVM(Nu=0.2);
            fromData = template.fit(d);
            fromMatrix = template.fit(d.X);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fromData.scoreSamples(d), fromMatrix.scoreSamples(d.X), AbsTol=1e-12);
            testCase.verifyError(@() template.predict(d.X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() fromData.predict(d.X(:, 1:2)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() patworks.outliers.OneClassSVM(KernelScale="wide"), ...
                'patworks:outliers:KernelScale');
        end

        % --------------------------------------------------------- solver
        function solverMatchesAnIndependentDualSolutionForSmallProblems(testCase)
            % 1-D separable problem with a known C-SVC solution: w = 1, b = 0.
            X = [-2; -1; 1; 2];
            y = [-1; -1; 1; 1];
            settings = struct('Kernel', "linear", 'KernelScale', [], 'Degree', 3, 'Coef0', 1, ...
                'Tolerance', 1e-10, 'MaxIterations', 1000, 'CacheSizeMB', 1, 'Formulation', "standard");
            solution = patworks.internal.kernel.smoSolve(X, (1:4).', y, -ones(4, 1), 10 * ones(4, 1), ...
                zeros(4, 1), settings);
            w = X.' * (solution.Alpha .* y);
            testCase.verifyEqual(w, 1, AbsTol=1e-8);
            testCase.verifyEqual(-solution.Rho, 0, AbsTol=1e-8);
            testCase.verifyEqual(solution.Alpha, [0; 0.5; 0.5; 0], AbsTol=1e-8);
            % A tiny kernel cache gives the same solution as the full Gram matrix.
            [Xb, yb] = twoBlobs(30);
            labels = 1 - 2 * (yb == "b");
            settings = struct('Kernel', "rbf", 'KernelScale', 1, 'Degree', 3, 'Coef0', 1, ...
                'Tolerance', 1e-6, 'MaxIterations', 1e5, 'CacheSizeMB', 128, 'Formulation', "standard");
            complete = patworks.internal.kernel.smoSolve(Xb, (1:60).', labels, -ones(60, 1), ones(60, 1), ...
                zeros(60, 1), settings);
            settings.CacheSizeMB = 1e-3;
            cached = patworks.internal.kernel.smoSolve(Xb, (1:60).', labels, -ones(60, 1), ones(60, 1), ...
                zeros(60, 1), settings);
            testCase.verifyLessThan(cached.KernelCacheBytes, complete.KernelCacheBytes);
            % Column arithmetic may take another valid SMO path: compare the optimum.
            testCase.verifyTrue(cached.Converged && complete.Converged);
            testCase.verifyEqual(cached.Objective, complete.Objective, RelTol=1e-5);
        end
    end
end

function [X, y] = twoBlobs(perClass, spread)
    if nargin < 2
        spread = 0.6;
    end
    stream = RandStream('mrg32k3a', 'Seed', 11);
    X = [randn(stream, perClass, 2) * spread + [-1 -0.5]; randn(stream, perClass, 2) * spread + [1 0.5]];
    y = [repmat("a", perClass, 1); repmat("b", perClass, 1)];
end

function [X, y] = threeBlobs(perClass)
    stream = RandStream('mrg32k3a', 'Seed', 12);
    centres = [-2 0; 2 0; 0 2.5];
    X = zeros(0, 2);
    y = strings(0, 1);
    names = ["a" "b" "c"];
    for k = 1:3
        X = [X; randn(stream, perClass, 2) * 0.7 + centres(k, :)]; %#ok<AGROW>
        y = [y; repmat(names(k), perClass, 1)]; %#ok<AGROW>
    end
end

function [x, y] = noisySine(n)
    stream = RandStream('mrg32k3a', 'Seed', 13);
    x = linspace(-1, 1, n).';
    y = sin(3 * x) + 0.1 * randn(stream, n, 1);
end

function X = gaussianCloud(n, p, seed)
    stream = RandStream('mrg32k3a', 'Seed', seed);
    X = randn(stream, n, p);
end

function d = spectra()
    n = 20; p = 8;
    t = (1:n).'; v = 1:p;
    X = sin(0.37 * t * v / p + 0.2 * v) + 0.3 * cos(0.9 * t + 0.5 * v) + 0.05 * t / n;
    y = X * linspace(1, -0.5, p).' + 0.02 * sin(2.3 * t);
    d = patworks.SpectralData(X, Axis=1100 + 25 * (0:p-1), AxisName="Wavelength", ...
        AxisUnits="nm", Y=y, ResponseNames="API");
end
