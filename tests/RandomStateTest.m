classdef RandomStateTest < matlab.unittest.TestCase
    %RandomStateTest - Statistical and state contracts of the augmentation stream

    methods (Test)
        function sameSeedReproducesAndDifferentSeedsDiffer(testCase)
            first = patworks.augmentation.internal.RandomState(42);
            second = patworks.augmentation.internal.RandomState(42);
            other = patworks.augmentation.internal.RandomState(43);
            a = [first.uniform(0,1,[1 5]), first.normal(0,1,[1 5])];
            b = [second.uniform(0,1,[1 5]), second.normal(0,1,[1 5])];
            c = [other.uniform(0,1,[1 5]), other.normal(0,1,[1 5])];
            testCase.verifyEqual(a,b);
            testCase.verifyNotEqual(a,c);
        end

        function drawsLeaveTheGlobalStreamUntouched(testCase)
            previous = rng;
            testCase.addTeardown(@rng,previous);
            rng(11,'twister');
            expected = rand(1,3);
            rng(11,'twister');
            generator = patworks.augmentation.internal.RandomState(5);
            generator.normal(0,1,[10 10]);
            generator.poisson(25*ones(4,4));
            testCase.verifyEqual(rand(1,3),expected);
        end

        function shapesFollowTheScalarAndMatrixConvention(testCase)
            generator = patworks.augmentation.internal.RandomState(1);
            testCase.verifySize(generator.uniform(0,1),[1 1]);
            testCase.verifySize(generator.uniform(0,1,4),[1 4]);
            testCase.verifySize(generator.normal(0,1,[3 2]),[3 2]);
            testCase.verifySize(generator.randint(0,9,[2 5]),[2 5]);
            testCase.verifySize(generator.exponential(1,[0 3]),[0 3]);
        end

        function uniformStaysInTheHalfOpenInterval(testCase)
            generator = patworks.augmentation.internal.RandomState(3);
            values = generator.uniform(-2,5,[1 1e5]);
            testCase.verifyGreaterThanOrEqual(min(values),-2);
            testCase.verifyLessThan(max(values),5);
            testCase.verifyEqual(mean(values),1.5,AbsTol=0.05);
        end

        function continuousMomentsMatchTheirDistributions(testCase)
            generator = patworks.augmentation.internal.RandomState(7);
            n = 2e5;
            normal = generator.normal(3,2,[1 n]);
            testCase.verifyEqual(mean(normal),3,AbsTol=5*2/sqrt(n));
            testCase.verifyEqual(std(normal),2,RelTol=0.01);
            exponential = generator.exponential(1.5,[1 n]);
            testCase.verifyGreaterThan(min(exponential),0);
            testCase.verifyEqual(mean(exponential),1.5,AbsTol=5*1.5/sqrt(n));
        end

        function poissonMomentsHoldOnBothSamplerBranches(testCase)
            generator = patworks.augmentation.internal.RandomState(9);
            n = 4e4;
            for rate = [0.7 4 10 37.5 400]
                counts = generator.poisson(rate*ones(1,n));
                testCase.verifyEqual(counts,round(counts));
                testCase.verifyGreaterThanOrEqual(min(counts),0);
                testCase.verifyEqual(mean(counts),rate,AbsTol=5*sqrt(rate/n));
                testCase.verifyEqual(var(counts),rate,RelTol=0.05);
            end
        end

        function poissonKeepsTheRateMatrixShape(testCase)
            generator = patworks.augmentation.internal.RandomState(2);
            rates = [0 .2 2;10 50 1000];
            counts = generator.poisson(rates);
            testCase.verifySize(counts,size(rates));
            testCase.verifyEqual(counts(1,1),0);
        end

        function integersCoverTheInclusiveRange(testCase)
            generator = patworks.augmentation.internal.RandomState(4);
            values = generator.randint(-3,4,[1 5000]);
            testCase.verifyEqual(unique(values),-3:3);
            picks = generator.choice([-1 1],[1 2000]);
            testCase.verifyEqual(unique(picks),[-1 1]);
        end

        function singletonIntegerRangeConsumesNoDraws(testCase)
            generator = patworks.augmentation.internal.RandomState(1);
            before = generator.getState();
            actual = generator.randint(5,6,[2 3]);
            testCase.verifyEqual(actual,5*ones(2,3));
            testCase.verifyEqual(generator.getState(),before);
        end

        function zeroPoissonRatesConsumeNoDraws(testCase)
            generator = patworks.augmentation.internal.RandomState(1);
            before = generator.getState();
            testCase.verifyEqual(generator.poisson(zeros(2,3)),zeros(2,3));
            testCase.verifyEqual(generator.getState(),before);
        end

        function stateRoundtripRestoresTheContinuation(testCase)
            generator = patworks.augmentation.internal.RandomState(17);
            generator.normal(0,1,[1 3]);
            checkpoint = generator.getState();
            expected = [generator.uniform(-1,3,[2 3]); generator.normal(0,1,[2 3])];
            generator.setState(checkpoint);
            actual = [generator.uniform(-1,3,[2 3]); generator.normal(0,1,[2 3])];
            testCase.verifyEqual(actual,expected);
            testCase.verifyEqual(checkpoint.Generator,"mt19937ar");
        end

        function exportedStateIsAnIndependentValue(testCase)
            generator = patworks.augmentation.internal.RandomState(1);
            before = generator.getState();
            generator.uniform(0,1,[1 2]);
            after = generator.getState();
            testCase.verifyNotEqual(after.State,before.State);
        end

        function rejectsInvalidInputsWithoutAdvancing(testCase)
            generator = patworks.augmentation.internal.RandomState(1);
            before = generator.getState();
            testCase.verifyError(@() generator.normal(0,-1,[1 1]), ...
                'MATLAB:validators:mustBeNonnegative');
            testCase.verifyError(@() generator.uniform(2,1), ...
                'patworks:augmentation:InvalidRandomBounds');
            testCase.verifyError(@() generator.randint(3,3), ...
                'patworks:augmentation:InvalidRandomBounds');
            testCase.verifyError(@() generator.setState(struct('Generator',"twister")), ...
                'patworks:augmentation:InvalidRandomState');
            testCase.verifyEqual(generator.getState(),before);
        end

        function savedStreamContinuesExactMixedDraws(testCase)
            folder = fullfile(fileparts(fileparts(mfilename('fullpath'))),'artifacts');
            [~,~] = mkdir(folder);
            filename = [tempname(folder) '.mat'];
            testCase.addTeardown(@() delete(filename));
            generator = patworks.augmentation.internal.RandomState(2300);
            generator.normal(0,1,[1 3]);
            save(filename,'generator');
            rates = [0 .2 2 10 50;1000 5 9.9 0 10];
            expectedPoisson = generator.poisson(rates);
            expectedIntegers = generator.randint(-5,8,[2 5]);
            restored = load(filename,'generator');
            testCase.verifyEqual(restored.generator.poisson(rates),expectedPoisson);
            testCase.verifyEqual(restored.generator.randint(-5,8,[2 5]),expectedIntegers);
            testCase.verifyEqual(restored.generator.getState(),generator.getState());
        end
    end
end
