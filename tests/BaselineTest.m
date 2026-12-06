classdef BaselineTest < matlab.unittest.TestCase
    methods (Test)
        function endpointLineIsRemoved(testCase)
            Y = fitTransform(patworks.preprocessing.LinearBaseline(), [1 4 3;2 6 4]);
            testCase.verifyEqual(Y, [0 2 0;0 3 0], AbsTol=1e-13);
        end

        function constantIntervalIncludesBothEndpoints(testCase)
            Y = fitTransform(patworks.preprocessing.ConstantBaseline(), [1 3 8]);
            testCase.verifyEqual(Y, [-1 1 6], AbsTol=1e-13);
        end

        function resolvesDescendingSpectralCoordinates(testCase)
            step = patworks.preprocessing.ConstantBaseline( ...
                Start=4000, End=3000, XAxis=[4000 3000 2000]);
            testCase.verifyEqual(step.fitTransform([1 3 8]), [-1 1 6], AbsTol=1e-13);
        end

        function polynomialRemovesQuadraticBaseline(testCase)
            x = 0:6;
            X = [2 + 3*x + x.^2;5 - 2*x + 3*x.^2];
            Y = fitTransform(patworks.preprocessing.PolynomialBaseline(Order=2), X);
            testCase.verifyEqual(Y, zeros(size(X)), AbsTol=1e-11);
        end

        function polynomialUsesSelectedBaselinePositions(testCase)
            step = patworks.preprocessing.PolynomialBaseline(Indices=[1 5]);
            testCase.verifyEqual(step.fitTransform([1 3 7 5 5]), [0 1 4 1 0], AbsTol=1e-12);
        end

        function rejectsUnderdeterminedPolynomial(testCase)
            step = patworks.preprocessing.PolynomialBaseline(Order=2, Indices=[1 2]);
            testCase.verifyError(@() step.fit([1 2 3]), 'patworks:preprocessing:InvalidIndices');
        end

        function rejectsReversedInterval(testCase)
            step = patworks.preprocessing.ConstantBaseline(Start=3, End=1);
            testCase.verifyError(@() step.fit([1 2 3]), 'patworks:preprocessing:InvalidInterval');
        end
    end
end
