classdef RemainingFiltersTest < matlab.unittest.TestCase
    %RemainingFiltersTest - Verify remaining smoothing and gap derivatives

    properties (TestParameter)
        meanBoundary = struct( ...
            'nearest',struct('mode',"nearest",'expected',[4 10 13 16 14]/3), ...
            'reflect',struct('mode',"reflect",'expected',[4 10 13 16 14]/3), ...
            'mirror',struct('mode',"mirror",'expected',[5 10 13 16 13]/3), ...
            'constant',struct('mode',"constant",'expected',[3 10 13 16 9]/3), ...
            'wrap',struct('mode',"wrap",'expected',[8 10 13 16 10]/3));
        medianBoundary = struct( ...
            'nearest',struct('mode',"nearest",'expected',[1 2 4 5 5]), ...
            'reflect',struct('mode',"reflect",'expected',[1 2 4 5 5]), ...
            'mirror',struct('mode',"mirror",'expected',[2 2 4 5 4]), ...
            'constant',struct('mode',"constant",'expected',[1 2 4 5 4]), ...
            'wrap',struct('mode',"wrap",'expected',[2 2 4 5 4]), ...
            'gridConstant',struct('mode',"grid-constant",'expected',[1 2 4 5 4]), ...
            'gridMirror',struct('mode',"grid-mirror",'expected',[1 2 4 5 5]), ...
            'gridWrap',struct('mode',"grid-wrap",'expected',[2 2 4 5 4]));
        sincOrder = struct('two',2,'four',4,'six',6,'eight',8,'ten',10,'twelve',12);
    end

    methods (Test)
        function padRowsRejectsAnUnknownMode(testCase)
            % The shared padding kernel had no otherwise branch: an unknown
            % mode left its output unassigned.
            testCase.verifyEqual(patworks.preprocessing.internal.padRows([1 2 3],1,1,"nearest"), ...
                [1 1 2 3 3]);
            testCase.verifyError(@() patworks.preprocessing.internal.padRows([1 2 3],1,1,"bogus"), ...
                'patworks:preprocessing:PaddingMode');
        end

        function meanMatchesBoundaryConvention(testCase,meanBoundary)
            transformer = patworks.preprocessing.MeanFilter(PaddingMode=meanBoundary.mode);
            actual = fitTransform(transformer,[1 2 7 4 5]);
            testCase.verifyEqual(actual,meanBoundary.expected,AbsTol=1e-12);
        end

        function evenMeanWindowIncludesExtraPointOnLeft(testCase)
            transformer = patworks.preprocessing.MeanFilter(Window=4);
            actual = fitTransform(transformer,[1 2 7 4 5]);
            testCase.verifyEqual(actual,[1.25 2.75 3.5 4.5 5.25],AbsTol=1e-12);
        end

        function onePointMeanIsIdentity(testCase)
            transformer = patworks.preprocessing.MeanFilter(Window=1);
            actual = fitTransform(transformer,[1 2 7 4 5]);
            testCase.verifyEqual(actual,[1 2 7 4 5],AbsTol=1e-12);
        end

        function oversizedMirrorMeanKeepsSingleton(testCase)
            transformer = patworks.preprocessing.MeanFilter(Window=21,PaddingMode="mirror");
            actual = fitTransform(transformer,[2;5]);
            testCase.verifyEqual(actual,[2;5],AbsTol=1e-12);
        end

        function medianMatchesBoundaryConvention(testCase,medianBoundary)
            transformer = patworks.preprocessing.MedianFilter(PaddingMode=medianBoundary.mode);
            actual = fitTransform(transformer,[1 2 7 4 5]);
            testCase.verifyEqual(actual,medianBoundary.expected,AbsTol=1e-12);
        end

        function medianRemovesIsolatedSpike(testCase)
            transformer = patworks.preprocessing.MedianFilter(Window=5);
            actual = fitTransform(transformer,[3 3 3 100 3 3 3]);
            testCase.verifyEqual(actual,3*ones(1,7),AbsTol=1e-12);
        end

        function oversizedMedianKeepsSingleton(testCase)
            transformer = patworks.preprocessing.MedianFilter(Window=21,PaddingMode="mirror");
            actual = fitTransform(transformer,[2;5]);
            testCase.verifyEqual(actual,[2;5],AbsTol=1e-12);
        end

        function medianRejectsEvenWindow(testCase)
            testCase.verifyError(@() patworks.preprocessing.MedianFilter(Window=4), ...
                'patworks:preprocessing:InvalidWindowLength');
        end

        function modifiedSincKernelIsSymmetricAndNormalized(testCase,sincOrder)
            transformer = patworks.preprocessing.ModifiedSincFilter(N=sincOrder);
            fitted = fit(transformer,ones(2,30));
            testCase.verifyEqual(fitted.Kernel,fliplr(fitted.Kernel),AbsTol=1e-14);
            testCase.verifyEqual(sum(fitted.Kernel),1,AbsTol=1e-14);
            testCase.verifySize(fitted.Kernel,[1,21]);
        end

        function modifiedSincInterpolationPreservesLinearSignal(testCase)
            transformer = patworks.preprocessing.ModifiedSincFilter();
            spectrum = 2+3*(0:30);
            actual = fitTransform(transformer,spectrum);
            testCase.verifyEqual(actual,spectrum,AbsTol=1e-11);
        end

        function modifiedSincHandlesSignalShorterThanWindow(testCase)
            transformer = patworks.preprocessing.ModifiedSincFilter();
            actual = fitTransform(transformer,[1 3]);
            testCase.verifyEqual(actual,[1 3],AbsTol=1e-12);
        end

        function modifiedSincCorrectionsAffectEligibleKernel(testCase)
            corrected = fit(patworks.preprocessing.ModifiedSincFilter(),ones(1,30));
            plain = fit(patworks.preprocessing.ModifiedSincFilter(UseCorrections=false), ...
                ones(1,30));
            testCase.verifyGreaterThan(norm(corrected.Kernel-plain.Kernel),1e-8);
        end

        function modifiedSincSkipsCorrectionsWithoutTable(testCase)
            corrected = fit(patworks.preprocessing.ModifiedSincFilter(N=4),ones(1,30));
            plain = fit(patworks.preprocessing.ModifiedSincFilter(N=4,UseCorrections=false), ...
                ones(1,30));
            testCase.verifyEqual(corrected.Kernel,plain.Kernel,AbsTol=1e-14);
        end

        function modifiedSincCanSmoothSampleDimension(testCase)
            transformer = patworks.preprocessing.ModifiedSincFilter(Dimension=1);
            X = (1:7).'+[0 10 20];
            actual = fitTransform(transformer,X);
            testCase.verifyEqual(actual,X,AbsTol=1e-12);
        end

        function modifiedSincRejectsOddSincOrder(testCase)
            testCase.verifyError(@() patworks.preprocessing.ModifiedSincFilter(N=5), ...
                'patworks:preprocessing:InvalidSincOrder');
        end

        function modifiedSincRejectsEvenWindow(testCase)
            testCase.verifyError(@() patworks.preprocessing.ModifiedSincFilter(Window=8), ...
                'patworks:preprocessing:InvalidWindowLength');
        end

        function savitzkyGolayCanSmoothSampleDimension(testCase)
            transformer = patworks.preprocessing.SavGol(Dimension=1);
            X = [1;2;7;4;5]+[0 10];
            actual = fitTransform(transformer,X);
            testCase.verifyEqual(actual,[4;10;13;16;14]/3+[0 10],AbsTol=1e-12);
        end

        function savitzkyGolaySampleInterpolationPreservesPolynomial(testCase)
            transformer = patworks.preprocessing.SavGol( ...
                Window=5,PolyOrder=2,Dimension=1,PaddingMode="interp");
            X = (0:6)'.^2+[0 3];
            actual = fitTransform(transformer,X);
            testCase.verifyEqual(actual,X,AbsTol=1e-11);
        end

        function sampleAxisAllowsDifferentPredictionBatchSize(testCase)
            transformer = patworks.preprocessing.SavGol( ...
                Window=5,Dimension=1,PaddingMode="interp");
            fitted = fit(transformer,[1;2;3;4]+[0 10]);
            actual = transform(fitted,[1;3]+[0 10]);
            testCase.verifyEqual(actual,[1.8;2.2]+[0 10],AbsTol=1e-12);
        end

        function norrisWilliamsLinearDerivativeHasUpstreamScaling(testCase)
            transformer = patworks.preprocessing.NorrisWilliamsDerivative();
            actual = fitTransform(transformer,0:20);
            testCase.verifyEqual(actual(4:end-3),(2/3)*ones(1,15),AbsTol=1e-12);
        end

        function norrisWilliamsSecondDerivativeHasUpstreamScaling(testCase)
            transformer = patworks.preprocessing.NorrisWilliamsDerivative( ...
                Window=3,GapSize=5,Derivative=2);
            actual = fitTransform(transformer,(0:20).^2);
            testCase.verifyEqual(actual(4:end-3),(8/5)*ones(1,15),AbsTol=1e-11);
        end

        function norrisWilliamsPreservesGapOneOverwriteConvention(testCase)
            transformer = patworks.preprocessing.NorrisWilliamsDerivative(Window=3,GapSize=1);
            actual = fitTransform(transformer,[1 2 7 4 5]);
            testCase.verifyEqual(actual,-[4 10 13 16 14]/3,AbsTol=1e-12);
        end

        function norrisWilliamsAcceptsEvenKernelComponents(testCase)
            transformer = patworks.preprocessing.NorrisWilliamsDerivative(Window=4,GapSize=2);
            actual = fitTransform(transformer,0:20);
            testCase.verifyEqual(actual(4:end-3),0.5*ones(1,15),AbsTol=1e-12);
        end

        function newFiltersKeepValueSemantics(testCase)
            template = patworks.preprocessing.ModifiedSincFilter();
            [~,fitted] = fitTransform(template,ones(2,17));
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyEmpty(template.Kernel);
        end
    end
end
