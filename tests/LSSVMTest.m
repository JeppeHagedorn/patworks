classdef LSSVMTest < matlab.unittest.TestCase
    %LSSVMTest - Native least-squares SVM regression
    %   The fit equals kernel ridge regression with an unpenalised bias
    %   solved as one bordered system, the closed-form leave-one-out
    %   residuals equal explicit refits, and the estimator contract holds.

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function equalsKernelRidgeWithBias(testCase)
            [X, y] = sampleData(25);
            regularisation = 5; s = 0.8;
            model = patworks.regression.LSSVM(Gamma=regularisation, KernelScale=s, Scale=false).fit(X, y);
            K = gaussian(X, X, s);
            n = numel(y);
            H = [0, ones(1, n); ones(n, 1), K + eye(n) / regularisation];
            solution = H \ [0; y];
            testCase.verifyEqual(model.Solver, "cholesky");
            testCase.verifyEqual(model.Bias, solution(1), AbsTol=1e-10);
            testCase.verifyEqual(model.Alpha, solution(2:end), AbsTol=1e-10);
            query = [0.3 -0.2; -0.9 0.4];
            testCase.verifyEqual(model.predict(query), gaussian(query, X, s) * solution(2:end) + solution(1), ...
                AbsTol=1e-10);
            testCase.verifyEqual(sum(model.Alpha), 0, AbsTol=1e-10);
        end

        function closedFormLeaveOneOutEqualsExplicitRefits(testCase)
            [X, y] = sampleData(18);
            Y = [y, X(:, 1) - 2 * X(:, 2).^2];
            for kernel = ["rbf", "polynomial", "linear"]
                template = patworks.regression.LSSVM(Gamma=3, Kernel=kernel, KernelScale=1.1, ...
                    Degree=2, Scale=false);
                model = template.fit(X, Y);
                explicit = zeros(size(Y));
                for i = 1:size(X, 1)
                    keep = true(size(X, 1), 1);
                    keep(i) = false;
                    refit = template.fit(X(keep, :), Y(keep, :));
                    explicit(i, :) = Y(i, :) - refit.predict(X(i, :));
                end
                testCase.verifyEqual(model.LOOResiduals, explicit, AbsTol=1e-9, kernel);
                testCase.verifyEqual(model.LOOPredictions, Y - explicit, AbsTol=1e-9, kernel);
                testCase.verifyEqual(model.RMSELOO, sqrt(mean(explicit.^2, 1)), AbsTol=1e-9, kernel);
            end
        end

        function linearKernelGivesOriginalUnitCoefficients(testCase)
            [X, y] = sampleData(20);
            X = [X, X(:, 1) .* X(:, 2)] * 10 + 3;
            model = patworks.regression.LSSVM(Kernel="linear", Gamma=50).fit(X, y);
            testCase.verifyEqual(model.predict(X), X * model.Coef.' + model.Intercept, AbsTol=1e-10);
            testCase.verifySize(model.Coef, [1 3]);
        end

        function indefiniteKernelFallsBackToTheBorderedSystem(testCase)
            [X, y] = sampleData(15);
            model = patworks.regression.LSSVM(Kernel="sigmoid", Coef0=-2, KernelScale=0.3, ...
                Gamma=1e3, Scale=false).fit(X, y);
            K = tanh(X * X.' / 0.3^2 - 2);
            n = numel(y);
            H = [0, ones(1, n); ones(n, 1), (K + K.') / 2 + eye(n) / 1e3];
            solution = H \ [0; y];
            testCase.verifyEqual([model.Bias; model.Alpha], solution, AbsTol=1e-7 * max(1, norm(solution, Inf)));
            testCase.verifyTrue(ismember(model.Solver, ["cholesky", "lu"]));
        end

        function spectralDataValueSemanticsAndSearch(testCase)
            d = spectra();
            template = patworks.regression.LSSVM();
            fromData = template.fit(d);
            fromMatrix = template.fit(d.X, d.Y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(d.X), AbsTol=1e-12);
            testCase.verifyEqual(fromData.score(d), fromMatrix.score(d.X, d.Y), AbsTol=1e-12);
            data = fromData.diagnostics(d);
            testCase.verifyEqual(data.LOOResiduals, fromData.LOOResiduals);
            testCase.verifySize(data.Residuals, [d.NumSamples, 1]);
            grid = patworks.modelSelection.parameterGrid(struct('Gamma', [1 10 100], 'KernelScale', [1 3]));
            result = patworks.modelSelection.gridSearch( ...
                @(p) patworks.regression.LSSVM(Gamma=p.Gamma, KernelScale=p.KernelScale), grid, d, ...
                FoldIDs=repmat((1:4).', 5, 1), Scoring="rmse", NJobs=1, ErrorAction="error");
            testCase.verifyEqual(height(result.Results), 6);
            testCase.verifyTrue(all(isfinite(result.Results.SelectionScore)));
        end

        function errorsHaveIdentifiers(testCase)
            d = spectra();
            template = patworks.regression.LSSVM();
            testCase.verifyError(@() template.predict(d.X), 'patworks:estimator:NotFitted');
            fitted = template.fit(d);
            testCase.verifyError(@() fitted.predict(d.X(:, 1:3)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() patworks.regression.LSSVM(KernelScale=0), 'patworks:regression:KernelScale');
            testCase.verifyError(@() template.fit(d.X), 'patworks:estimator:MissingResponses');
            testCase.verifyError(@() template.fit(d.X(1, :), 1), 'patworks:regression:TooFewSamples');
        end
    end
end

function K = gaussian(A, B, s)
    distance = zeros(size(A, 1), size(B, 1));
    for k = 1:size(A, 2)
        distance = distance + (A(:, k) - B(:, k).').^2;
    end
    K = exp(-distance / (2 * s^2));
end

function [X, y] = sampleData(n)
    stream = RandStream('mrg32k3a', 'Seed', 31);
    X = 2 * rand(stream, n, 2) - 1;
    y = sin(3 * X(:, 1)) + X(:, 2) + 0.05 * randn(stream, n, 1);
end

function d = spectra()
    n = 20; p = 8;
    t = (1:n).'; v = 1:p;
    X = sin(0.37 * t * v / p + 0.2 * v) + 0.3 * cos(0.9 * t + 0.5 * v) + 0.05 * t / n;
    y = X * linspace(1, -0.5, p).' + 0.02 * sin(2.3 * t);
    d = patworks.SpectralData(X, Axis=1100 + 25 * (0:p-1), AxisName="Wavelength", ...
        AxisUnits="nm", Y=y, ResponseNames="API");
end
