classdef AugmentationTest < matlab.unittest.TestCase
    %AugmentationTest - Verify seeded augmentation behaviour and stream semantics

    properties (TestParameter)
        augmenter = struct( ...
            'addNoise',{{@patworks.augmentation.AddNoise,{'Scale',0.3}}}, ...
            'poissonNoise',{{@patworks.augmentation.AddNoise,{'Distribution',"poisson",'Scale',0.1}}}, ...
            'baseline',{{@patworks.augmentation.BaselineShift,{'Scale',0.5}}}, ...
            'scale',{{@patworks.augmentation.SpectrumScale,{'Scale',0.1}}}, ...
            'scatter',{{@patworks.augmentation.ScatterShift,{'MultiplicativeScale',0.1,'AdditiveScale',0.2}}}, ...
            'indexShift',{{@patworks.augmentation.IndexShift,{'Shift',2}}}, ...
            'fractionalShift',{{@patworks.augmentation.FractionalShift,{'Shift',1.5}}}, ...
            'broadening',{{@patworks.augmentation.GaussianBroadening,{'Sigma',2}}})
        fractionalBoundary = struct('linear',struct('mode',"linear",'last',10), ...
            'zeros',struct('mode',"zeros",'last',0), ...
            'constant',struct('mode',"constant",'last',30), ...
            'extend',struct('mode',"extend",'last',9), ...
            'mirror',struct('mode',"mirror",'last',8));
    end

    methods (Test)
        function seededAugmentersAreReproducibleAndShapePreserving(testCase,augmenter)
            X = 5+sin((1:40)/4)+(1:6)'/10;
            options = [augmenter{2},{'RandomState',2300}];
            first = fitTransform(augmenter{1}(options{:}),X);
            second = fitTransform(augmenter{1}(options{:}),X);
            other = fitTransform(augmenter{1}(options{1:end-1},2301),X);
            testCase.verifySize(first,size(X));
            testCase.verifyTrue(all(isfinite(first),'all'));
            testCase.verifyEqual(second,first);
            testCase.verifyNotEqual(other,first);
        end

        function baselineAndScaleDrawWithinTheirDocumentedRanges(testCase)
            X = repmat(1:50,400,1);
            shifted = fitTransform(patworks.augmentation.BaselineShift(Scale=0.5,RandomState=3),X);
            offsets = shifted-X;
            testCase.verifyEqual(max(offsets,[],2)-min(offsets,[],2),zeros(400,1),AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(min(offsets(:,1)),0);
            testCase.verifyLessThan(max(offsets(:,1)),0.5);
            scaled = fitTransform(patworks.augmentation.SpectrumScale(Scale=0.1,RandomState=3),X);
            ratios = scaled(:,1)./X(:,1);
            testCase.verifyGreaterThanOrEqual(min(ratios),0.9);
            testCase.verifyLessThan(max(ratios),1.1);
        end

        function gaussianNoiseHasTheRequestedSpread(testCase)
            X = zeros(200,500);
            noisy = fitTransform(patworks.augmentation.AddNoise(Scale=0.3,RandomState=8),X);
            testCase.verifyEqual(mean(noisy,'all'),0,AbsTol=5*0.3/sqrt(numel(X)));
            testCase.verifyEqual(std(noisy,0,'all'),0.3,RelTol=0.01);
        end

        function fittingDoesNotDrawRandomValues(testCase)
            template = patworks.augmentation.AddNoise(Scale=0.2,RandomState=2300);
            initial = patworks.augmentation.internal.RandomState(2300);
            fitted = fit(template,ones(2,5));
            testCase.verifyEqual(fitted.getRandomState(),initial.getState());
        end

        function integerSeedRefittingRestartsTheStream(testCase)
            template = patworks.augmentation.AddNoise(Scale=0.2,RandomState=2300);
            [first,fitted] = fitTransform(template,ones(2,5));
            fitted.transform(ones(3,5));
            refitted = fit(fitted,ones(2,5));
            repeated = refitted.transform(ones(2,5));
            testCase.verifyEqual(repeated,first,AbsTol=1e-14);
        end

        function suppliedHandleIsReusedWithoutResetting(testCase)
            shared = patworks.augmentation.internal.RandomState(1);
            shared.normal(0,1,[1 3]);
            before = shared.getState();
            template = patworks.augmentation.BaselineShift(Scale=1,RandomState=shared);
            fitted = fit(template,ones(2,5));
            testCase.verifyEqual(fitted.getRandomState(),before);
            fitted.transform(ones(2,5));
            testCase.verifyEqual(fitted.getRandomState(),shared.getState());
        end

        function fittedValueCopiesShareTheAdvancingStream(testCase)
            template = patworks.augmentation.BaselineShift(Scale=1,RandomState=1);
            fitted = fit(template,ones(2,5));
            copied = fitted;
            copied.transform(ones(2,5));
            expected = patworks.augmentation.internal.RandomState(1);
            expected.uniform(0,1,[2 1]);
            testCase.verifyEqual(fitted.getRandomState(),expected.getState());
        end

        function globalReseedingResetsExistingFittedHandlesInPlace(testCase)
            previousMatlabState = rng;
            patworks.augmentation.seedGlobalRandomState(42);
            fitted = fit(patworks.augmentation.BaselineShift(Scale=1),ones(2,5));
            first = fitted.transform(ones(2,5));
            patworks.augmentation.seedGlobalRandomState(42);
            repeated = fitted.transform(ones(2,5));
            testCase.verifyEqual(repeated,first,AbsTol=1e-14);
            testCase.verifyEqual(rng,previousMatlabState);
        end

        function emptyRandomStatesShareOneGlobalSequence(testCase)
            patworks.augmentation.seedGlobalRandomState(1);
            first = fit(patworks.augmentation.BaselineShift(Scale=1),zeros(1,3));
            second = fit(patworks.augmentation.BaselineShift(Scale=1),zeros(1,3));
            firstResult = first.transform(zeros(1,3));
            secondResult = second.transform(zeros(1,3));
            expected = patworks.augmentation.internal.RandomState(1);
            draws = expected.uniform(0,1,[2 1]);
            testCase.verifyEqual(firstResult,draws(1)*ones(1,3),AbsTol=1e-14);
            testCase.verifyEqual(secondResult,draws(2)*ones(1,3),AbsTol=1e-14);
            testCase.verifyEqual(first.getRandomState(),second.getRandomState());
        end

        function zeroFractionalShiftPreservesSourceEndpointRule(testCase,fractionalBoundary)
            template = patworks.augmentation.FractionalShift( ...
                PaddingMode=fractionalBoundary.mode,PadValue=30,RandomState=1);
            actual = fitTransform(template,1:9);
            testCase.verifyEqual(actual,[1:8,fractionalBoundary.last],AbsTol=1e-12);
        end

        function indexConstantModeReplacesOriginalNearZeros(testCase)
            template = patworks.augmentation.IndexShift( ...
                PaddingMode="constant",PadValue=7,RandomState=1);
            actual = fitTransform(template,[0,1,1e-12,-1e-12,2,0]);
            testCase.verifyEqual(actual,[7 1 7 7 2 7],AbsTol=1e-14);
        end

        function indexMirrorZeroRaisesTheSourceAssignmentError(testCase)
            template = patworks.augmentation.IndexShift(PaddingMode="mirror",RandomState=42);
            fitted = fit(template,ones(2,5));
            before = fitted.getRandomState();
            testCase.verifyError(@() fitted.transform(ones(2,5)), ...
                'patworks:augmentation:InvalidMirrorShift');
            testCase.verifyEqual(fitted.getRandomState(),before);
        end

        function zeroGaussianWidthRaisesAfterOneDraw(testCase)
            template = patworks.augmentation.GaussianBroadening(Sigma=0,RandomState=42);
            fitted = fit(template,ones(2,5));
            expected = patworks.augmentation.internal.RandomState(42);
            expected.uniform(0,0);
            testCase.verifyError(@() fitted.transform(ones(2,5)), ...
                'patworks:augmentation:ZeroGaussianWidth');
            testCase.verifyEqual(fitted.getRandomState(),expected.getState());
        end

        function zeroGaussianTruncationIsIdentityWithAdvancingDraws(testCase)
            template = patworks.augmentation.GaussianBroadening(Truncate=0,RandomState=42);
            actual = fitTransform(template,[1 3 2 5;4 6 2 1]);
            testCase.verifyEqual(actual,[1 3 2 5;4 6 2 1],AbsTol=1e-14);
        end

        function poissonRejectsNegativeInputBeforeDrawing(testCase)
            fitted = fit(patworks.augmentation.AddNoise( ...
                Distribution="poisson",RandomState=42),ones(1,3));
            before = fitted.getRandomState();
            testCase.verifyError(@() fitted.transform([1 -1 3]), ...
                'MATLAB:validators:mustBeNonnegative');
            testCase.verifyEqual(fitted.getRandomState(),before);
        end

        function pipelineDrawsEachTrainingAugmentationOnce(testCase)
            first = patworks.augmentation.BaselineShift(Scale=0.2,RandomState=1);
            second = patworks.augmentation.SpectrumScale(Scale=0.1,RandomState=2);
            pipeline = patworks.Pipeline({first,second});
            Xtrain = reshape(1:12,3,4);
            Xtest = reshape(1:8,2,4);
            [middle,fittedFirst] = first.fitTransform(Xtrain);
            [expectedTrain,fittedSecond] = second.fitTransform(middle);
            expectedTest = fittedSecond.transform(fittedFirst.transform(Xtest));
            [actualTrain,fittedPipeline] = pipeline.fitTransform(Xtrain);
            actualTest = fittedPipeline.transform(Xtest);
            testCase.verifyEqual(actualTrain,expectedTrain,AbsTol=1e-14);
            testCase.verifyEqual(actualTest,expectedTest,AbsTol=1e-14);
        end

        function rejectsAnUnrecognizedRandomStreamType(testCase)
            testCase.verifyError(@() patworks.augmentation.AddNoise(RandomState="seed"), ...
                'patworks:augmentation:InvalidRandomState');
        end
    end
end

