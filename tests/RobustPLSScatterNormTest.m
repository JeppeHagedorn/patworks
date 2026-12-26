classdef RobustPLSScatterNormTest < matlab.unittest.TestCase
    %RobustPLSScatterNormTest - Scatter norms in patworks.internal.robust.rsimpls
    %   rsimpls compares its cross-covariance and score variances with
    %   2-norms of the robust (or classical) scatter of [X Y]. These norms
    %   only set stopping thresholds, so taking them once per fit, and from
    %   a factor of the scatter for wide data, changes neither the fit nor
    %   when it stops.
    methods (TestClassSetup)
        function project(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function fitMatchesRelease120(testCase)
            % Coefficients, centres, scores, distances, cutoffs, flags and
            % TerminationReason of a robust (Alpha = 0.75) and a classical
            % fit on 40 x 60 spectra, computed by the code of 1.2.0. A later
            % change that means to alter RobustPLS numbers retires this
            % method; the stored values are not regenerated.
            testSupport.verifySpeedupReference(testCase, "RobustPLS");
        end

        function exhaustedCovarianceStopsAWideFit(testCase)
            % X = U*Q' with five centred orthonormal sinusoids U and an
            % orthonormal Q, so Sxx is a multiple of the projector Q*Q'.
            % For Y = 2 + X*b the cross-covariance is that multiple of
            % Q*Q'*b and one component removes it. This holds for the
            % classical scatter only: on a subset of the rows (Alpha < 1)
            % the columns of U are not orthogonal.
            [X, Q] = projectorSpectra();
            Y = 2 + X * (Q * [1; -2; 0.5; 3; 1.5]);
            fitted = fit(patworks.regression.RobustPLS(NumComponents=3, Alpha=1), X, Y);
            testCase.verifyEqual(fitted.NumComponentsFitted, 1);
            testCase.verifyEqual(fitted.TerminationReason, "predictive-covariance-exhausted");
            testCase.verifySize(fitted.XRotations, [300 1]);
            testCase.verifyEqual(predict(fitted, X), Y, AbsTol=1e-10);
        end

        function responseOutsideTheSpectraIsRejected(testCase)
            % A sinusoid orthogonal to every column of U: the
            % cross-covariance is zero up to rounding (about 1e-16 of its
            % scale, against a threshold of 7e-13).
            X = projectorSpectra();
            Y = 3 * sin(5 * angles(40));
            testCase.verifyError(@() fit(patworks.regression.RobustPLS( ...
                NumComponents=2, Alpha=1), X, Y), 'patworks:robust:NoPredictiveCovariance');
        end

        function normsUsedEqualTheMatrixNorms(testCase)
            % The two norms the fit used against norm() of a scatter built
            % here: cov([X Y]) for Alpha = 1 and the scatter of the joint
            % ROBPCA, from a second stream at the same seed, otherwise.
            % Rows and variables cover the factor (fewer factor columns
            % than variables) and the matrix form, and both ROBPCA routes.
            numComponents = 3;
            k0 = 5;
            cutoff = 0.975;
            numTrials = 60;
            for sizes = [30 30 60; 12 60 8]
                n = sizes(1);
                p = sizes(2);
                [X, Y] = latentData(n, p);
                for alpha = [0.75 1]
                    label = sprintf('%d x %d, alpha %g', n, p, alpha);
                    [~, norms] = patworks.internal.robust.rsimpls(X, Y, numComponents, k0, ...
                        alpha, cutoff, numTrials, RandStream('mt19937ar', 'Seed', 7));
                    if alpha < 1
                        model = patworks.internal.robust.robpca([X, Y], k0, alpha, cutoff, ...
                            numTrials, true, RandStream('mt19937ar', 'Seed', 7));
                        S = model.Loadings * (model.Eigenvalues .* model.Loadings.');
                    else
                        S = cov([X, Y]);
                    end
                    S = (S + S.') / 2;
                    testCase.verifyEqual(norms.Sxx, norm(S(1:p, 1:p)), label, RelTol=1e-13);
                    testCase.verifyEqual(norms.Scatter, norm(S), label, RelTol=1e-13);
                    % The two differ, so neither can stand in for the other.
                    testCase.verifyGreaterThan(norms.Scatter, (1 + 1e-6) * norms.Sxx, label);
                end
            end
        end

        function factorNormEqualsTheMatrixNorm(testCase)
            F = randn(RandStream('mt19937ar', 'Seed', 11), 60, 5) .* [5 3 1 0.1 1e-6];
            testCase.verifyEqual(patworks.internal.robust.factorNormSquared(F), ...
                norm(F * F.'), RelTol=1e-13);
            testCase.verifyEqual(patworks.internal.robust.factorNormSquared(F.'), ...
                norm(F.' * F), RelTol=1e-13);
            testCase.verifyEqual(patworks.internal.robust.factorNormSquared(zeros(60, 0)), 0);
            testCase.verifyEqual(patworks.internal.robust.factorNormSquared(zeros(4, 2)), 0);
        end
    end
end

function a = angles(n)
    a = (0:n - 1)' * 2 * pi / n;
end

function V = sinusoids(n)
    % Five orthonormal columns with zero mean.
    a = angles(n);
    V = sqrt(2 / n) * [cos(a), sin(a), cos(2 * a), sin(2 * a), cos(3 * a)];
end

function [X, Q] = projectorSpectra()
    Q = sinusoids(300);
    X = sinusoids(40) * Q.';
end

function [X, Y] = latentData(n, p)
    % Four latent variables with noise: full centred rank, two responses.
    stream = RandStream('mt19937ar', 'Seed', 3100 + p);
    T = randn(stream, n, 4) .* [4 3 2 1];
    X = T * randn(stream, 4, p) + 0.1 * randn(stream, n, p);
    Y = T * randn(stream, 4, 2) + 0.1 * randn(stream, n, 2);
end
