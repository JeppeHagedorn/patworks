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
        fractionalBoundary = struct('linear',struct('mode',"linear"), ...
            'zeros',struct('mode',"zeros"), ...
            'constant',struct('mode',"constant"), ...
            'extend',struct('mode',"extend"), ...
            'mirror',struct('mode',"mirror"));
    end

    methods (Test)
        function seededAugmentersAreReproducibleAndShapePreserving(testCase,augmenter)
            X = 5+sin((1:40)/4)+(1:6)'/10;
            options = [augmenter{2},{'Seed',2300}];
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
            shifted = fitTransform(patworks.augmentation.BaselineShift(Scale=0.5,Seed=3),X);
            offsets = shifted-X;
            testCase.verifyEqual(max(offsets,[],2)-min(offsets,[],2),zeros(400,1),AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(min(offsets(:,1)),0);
            testCase.verifyLessThan(max(offsets(:,1)),0.5);
            scaled = fitTransform(patworks.augmentation.SpectrumScale(Scale=0.1,Seed=3),X);
            ratios = scaled(:,1)./X(:,1);
            testCase.verifyGreaterThanOrEqual(min(ratios),0.9);
            testCase.verifyLessThan(max(ratios),1.1);
        end

        function gaussianNoiseHasTheRequestedSpread(testCase)
            X = zeros(200,500);
            noisy = fitTransform(patworks.augmentation.AddNoise(Scale=0.3,Seed=8),X);
            testCase.verifyEqual(mean(noisy,'all'),0,AbsTol=5*0.3/sqrt(numel(X)));
            testCase.verifyEqual(std(noisy,0,'all'),0.3,RelTol=0.01);
        end

        function poissonNoiseIsZeroMeanShotNoise(testCase)
            % Scale*(N - X) with N ~ Poisson(X): mean 0, SD Scale*sqrt(X).
            % Up to 0.20 the noise was Scale*N, so the mean rose to
            % (1 + Scale)*X.
            X = 4*ones(200,500);
            noise = fitTransform(patworks.augmentation.AddNoise(Distribution="poisson", ...
                Scale=0.05,Seed=8),X) - X;
            testCase.verifyEqual(mean(noise,'all'),0,AbsTol=5*0.1/sqrt(numel(X)));
            testCase.verifyEqual(std(noise,0,'all'),0.05*2,RelTol=0.02);
            testCase.verifyGreaterThanOrEqual(min(noise,[],'all'),-0.05*4 - 1e-12);
        end

        function fittingDoesNotDrawRandomValues(testCase)
            template = patworks.augmentation.AddNoise(Scale=0.2,Seed=2300);
            initial = patworks.augmentation.internal.RandomState(2300);
            fitted = fit(template,ones(2,5));
            testCase.verifyEqual(fitted.getRandomState(),initial.getState());
        end

        function integerSeedRefittingRestartsTheStream(testCase)
            template = patworks.augmentation.AddNoise(Scale=0.2,Seed=2300);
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
            template = patworks.augmentation.BaselineShift(Scale=1,Seed=shared);
            fitted = fit(template,ones(2,5));
            testCase.verifyEqual(fitted.getRandomState(),before);
            fitted.transform(ones(2,5));
            testCase.verifyEqual(fitted.getRandomState(),shared.getState());
        end

        function fittedValueCopiesShareTheAdvancingStream(testCase)
            template = patworks.augmentation.BaselineShift(Scale=1,Seed=1);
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

        function zeroFractionalShiftIsIdentity(testCase,fractionalBoundary)
            % A zero shift pads nothing, whatever the padding mode.
            template = patworks.augmentation.FractionalShift( ...
                PaddingMode=fractionalBoundary.mode,PadValue=30,Seed=1);
            actual = fitTransform(template,1:9);
            testCase.verifyEqual(actual,1:9,AbsTol=1e-12);
        end

        function indexConstantModeKeepsGenuineZeros(testCase)
            % Shift=0: nothing is vacated, so zeros inside the spectrum stay.
            template = patworks.augmentation.IndexShift( ...
                PaddingMode="constant",PadValue=7,Seed=1);
            actual = fitTransform(template,[0,1,1e-12,-1e-12,2,0]);
            testCase.verifyEqual(actual,[0,1,1e-12,-1e-12,2,0]);
        end

        function indexMirrorZeroShiftIsIdentity(testCase)
            template = patworks.augmentation.IndexShift(PaddingMode="mirror",Seed=42);
            actual = fitTransform(template,[1 2 3 4 5;6 7 8 9 10]);
            testCase.verifyEqual(actual,[1 2 3 4 5;6 7 8 9 10]);
        end

        function indexMirrorMatchesFractionalShift(testCase)
            % Reflection about the end variable at both ends, for any shift.
            % Up to 1.2.0 a positive shift repeated the first value and a
            % negative shift as long as the spectrum was an error.
            spectrum = [1 3 2 5 4 6 2 1 3];
            shiftRow = @(row,shift) patworks.augmentation.internal.indexShiftRow( ...
                row,shift,"mirror",0);
            testCase.verifyEqual(shiftRow(spectrum,2),[2 3 1 3 2 5 4 6 2]);
            testCase.verifyEqual(shiftRow(spectrum,-2),[2 5 4 6 2 1 3 1 2]);
            testCase.verifyEqual(shiftRow(spectrum,-9),[1 2 6 4 5 2 3 1 3]);
            for shift = -12:12
                fractional = patworks.augmentation.internal.fractionalShiftRow( ...
                    spectrum,shift,"mirror",0);
                testCase.verifyEqual(shiftRow(spectrum,shift),fractional, ...
                    sprintf('shift %d',shift),AbsTol=1e-12);
            end
            % Period 2*(p-1) = 16.
            testCase.verifyEqual(shiftRow(spectrum,16),spectrum);
            % Two variables alternate; one variable has nothing to reflect.
            testCase.verifyEqual(shiftRow([4 7],1),[7 4]);
            testCase.verifyEqual(shiftRow(5,3),5);
            testCase.verifyEqual(shiftRow(5,-3),5);
        end

        function indexMirrorAcceptsShiftsLongerThanTheSpectrum(testCase)
            % Shift=20 on 3 variables: every row is one of the 4 phases of
            % the reflected sequence 1 2 4 2 1 2 4 2 ...
            template = patworks.augmentation.IndexShift(Shift=20,PaddingMode="mirror",Seed=42);
            actual = fitTransform(template,repmat([1 2 4],60,1));
            phases = [1 2 4;2 1 2;4 2 1;2 4 2];
            testCase.verifyTrue(all(ismember(actual,phases,'rows')));
        end

        function zeroGaussianWidthIsIdentity(testCase)
            template = patworks.augmentation.GaussianBroadening(Sigma=0,Seed=42);
            fitted = fit(template,ones(2,5));
            expected = patworks.augmentation.internal.RandomState(42);
            expected.uniform(0,0);
            expected.uniform(0,0);
            actual = fitted.transform([1 3 2 5 4;2 2 7 1 0]);
            testCase.verifyEqual(actual,[1 3 2 5 4;2 2 7 1 0]);
            testCase.verifyEqual(fitted.getRandomState(),expected.getState());
        end

        function zeroGaussianTruncationIsIdentityWithAdvancingDraws(testCase)
            template = patworks.augmentation.GaussianBroadening(Truncate=0,Seed=42);
            actual = fitTransform(template,[1 3 2 5;4 6 2 1]);
            testCase.verifyEqual(actual,[1 3 2 5;4 6 2 1],AbsTol=1e-14);
        end

        function poissonRejectsNegativeInputBeforeDrawing(testCase)
            fitted = fit(patworks.augmentation.AddNoise( ...
                Distribution="poisson",Seed=42),ones(1,3));
            before = fitted.getRandomState();
            testCase.verifyError(@() fitted.transform([1 -1 3]), ...
                'MATLAB:validators:mustBeNonnegative');
            testCase.verifyEqual(fitted.getRandomState(),before);
        end

        function pipelineDrawsEachTrainingAugmentationOnce(testCase)
            first = patworks.augmentation.BaselineShift(Scale=0.2,Seed=1);
            second = patworks.augmentation.SpectrumScale(Scale=0.1,Seed=2);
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
            testCase.verifyError(@() patworks.augmentation.AddNoise(Seed="seed"), ...
                'patworks:augmentation:InvalidRandomState');
        end
    end
end

