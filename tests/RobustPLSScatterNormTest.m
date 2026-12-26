classdef RobustPLSScatterNormTest < matlab.unittest.TestCase
    %RobustPLSScatterNormTest - Scatter norms in patworks.internal.robust.rsimpls
    %   rsimpls compares its cross-covariance and score variances with
    %   2-norms of the robust (or classical) scatter of [X Y]. These norms
    %   only set stopping thresholds, so taking them once per fit changes
    %   neither the fit nor when it stops.
    methods (TestClassSetup)
        function project(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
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
