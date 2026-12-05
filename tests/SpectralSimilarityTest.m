classdef SpectralSimilarityTest < matlab.unittest.TestCase
    %SpectralSimilarityTest - Check signed cosines and clutter conventions

    methods (Test)
        function samReturnsSignedSampleByTargetCosines(testCase)
            X = [1 0; -1 0; 3 4; 0 0];
            targets = [1 0; 0 1; 0 0];
            [actual,details] = patworks.detection.spectralSimilarity(X,targets);
            testCase.verifyEqual(actual,[1 0 NaN;-1 0 NaN;.6 .8 NaN;NaN NaN NaN], ...
                AbsTol=1e-14);
            testCase.verifyEqual(details.UndefinedSamples,[false; false; false; true]);
            testCase.verifyEqual(details.UndefinedTargets,[false; false; true]);
        end

        function gsamUsesClutterCovarianceThroughOrigin(testCase)
            clutter = [4 8; 0 8; 2 9; 2 7];
            [score,details] = patworks.detection.spectralSimilarity( ...
                [1 1],[1 0],Method="gsam",Clutter=clutter,Regularization=0);
            testCase.verifyEqual(score,1/sqrt(5),AbsTol=1e-14);
            testCase.verifyEqual(details.Center,[0 0]);
        end

        function aceCentersBothSpectraAndReportsMeanAsUndefined(testCase)
            clutter = [6 8; 2 8; 4 9; 4 7];
            [scores,details] = patworks.detection.spectralSimilarity( ...
                [5 9; 3 7; 4 8],[5 8; 4 8], ...
                Method="ace",Clutter=clutter,Regularization=0);
            testCase.verifyEqual(scores,[1/sqrt(5) NaN; -1/sqrt(5) NaN; NaN NaN], ...
                AbsTol=1e-13);
            testCase.verifyEqual(details.Center,[4 8],AbsTol=1e-14);
            testCase.verifyEqual(details.UndefinedSamples,[false; false; true]);
            testCase.verifyEqual(details.UndefinedTargets,[false; true]);
        end

        function regularizationRetainsUnobservedDirections(testCase)
            clutter = [-2 0 0; 2 0 0];
            X = [1 0 0; 0 1 0; -1 -1 0];
            score = patworks.detection.spectralSimilarity(X,[1 1 0], ...
                Method="gsam",Clutter=clutter,Regularization=.25);
            testCase.verifyEqual(score,[sqrt(1/6);sqrt(5/6);-1],AbsTol=1e-14);
        end

        function regularizedConstantClutterGivesOrdinaryCenteredCosine(testCase)
            score = patworks.detection.spectralSimilarity([4 5],[3 5], ...
                Method="ace",Clutter=repmat([3 4],3,1));
            testCase.verifyEqual(score,1/sqrt(2),AbsTol=1e-14);
        end

        function largeAndSmallAmplitudesHaveTheSameDirection(testCase)
            score = patworks.detection.spectralSimilarity( ...
                [realmax -realmax; realmin -realmin],[1 -1]);
            testCase.verifyEqual(score,[1;1],AbsTol=1e-14);
        end

        function singularUnregularizedCovarianceIsRejected(testCase)
            call = @() patworks.detection.spectralSimilarity([1 1],[1 -1], ...
                Method="gsam",Clutter=[0 0; 2 2],Regularization=0);
            testCase.verifyError(call,'patworks:detection:SingularClutter');
        end

        function weightedComparisonRequiresIndependentClutterInput(testCase)
            call = @() patworks.detection.spectralSimilarity([1 2],[2 1],Method="ace");
            testCase.verifyError(call,'patworks:detection:SimilarityClutter');
        end

        function mismatchedSpectralWidthIsRejected(testCase)
            call = @() patworks.detection.spectralSimilarity([1 2],[2 1 2]);
            testCase.verifyError(call,'patworks:detection:SimilarityWidth');
        end
    end
end
