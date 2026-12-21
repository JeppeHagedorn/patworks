classdef RPDTest < matlab.unittest.TestCase
    %RPDTest - RPD (SD/RMSE by default, SD/SEP as an option) on the metrics kernel
    %   Closed forms (std/rmse, weighted effective-count SD), extreme scales,
    %   a large common offset, undefined cases, pooled CV scoring and one
    %   implementation shared by evaluate, regressionStatistics and
    %   predictionMetrics.
    methods (TestClassSetup)
        function checkout(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test, TestTags={'Unit','Native','Metrics'})
        function ordinaryDataEqualsStdOverRmse(testCase)
            % RPD = std(y)/RMSE (default) and std(y)/std(p - y) for SEP, to
            % a few units in the last place on well-conditioned data.
            i = (1:40)';
            y = 3+sin(i/3)+0.1*i;
            p = y+0.05*cos(7*i)+0.01;
            [value,d] = patworks.metrics.rpd(y,p);
            testCase.verifyEqual(value,std(y)/sqrt(mean((p-y).^2)),RelTol=1e-15);
            testCase.verifyEqual(d.ReferenceSD,std(y),RelTol=1e-15);
            testCase.verifyEqual(d.PredictionError,sqrt(mean((p-y).^2)),RelTol=1e-15);
            testCase.verifyEqual(patworks.metrics.rpd(y,p,Denominator="sep"), ...
                std(y)/std(p-y),RelTol=1e-15);
        end

        function oneImplementationAcrossEntryPoints(testCase)
            % evaluate, regressionStatistics and predictionMetrics share
            % the kernel moments, so they agree to rounding.
            i = (1:25)';
            y = [5+sin(i/4),100*cos(i/6)];
            p = y+[0.1*cos(3*i),2*sin(5*i)];
            [~,d] = patworks.metrics.evaluate(y,p,Metric="rpd");
            s = patworks.metrics.regressionStatistics(y,p).Summary;
            m = patworks.regression.internal.predictionMetrics(y,p);
            testCase.verifyEqual(s.RPD.',d.PerOutput,RelTol=4*eps);
            testCase.verifyEqual(s.ReferenceSD.',d.ReferenceSD,RelTol=4*eps);
            testCase.verifyEqual(m.RPD,d.PerOutput,RelTol=4*eps);
            testCase.verifyEqual(m.ReferenceSD,d.ReferenceSD,RelTol=4*eps);
            testCase.verifySubstring(string(s.Properties.VariableDescriptions{ ...
                strcmp(s.Properties.VariableNames,'RPD')}),"SD/RMSE");
        end

        function largeCommonOffsetDoesNotCancel(testCase)
            % The kernel's local origin keeps the spread of y about 2^30.
            % Multiples of 2^-10 make y + 2^30 exact, so only the metric
            % can lose digits.
            i = (1:30)';
            y = round(1024*sin(i/5))/1024;
            p = y+round(10*cos(i))/1024;
            base = patworks.metrics.rpd(y,p);
            testCase.verifyEqual(patworks.metrics.rpd(y+2^30,p+2^30),base,RelTol=1e-14);
            testCase.verifyEqual(patworks.metrics.rpd(y*2^-600,p*2^-600),base,RelTol=1e-14);
        end

        function spreadAndBiasAreDistinguishable(testCase)
            y = [1 2 3];
            p = [2 3 4];
            [r,d] = patworks.metrics.rpd(y,p);
            testCase.verifyEqual(r,1,AbsTol=1e-14);
            testCase.verifyEqual(d.ReferenceSD,1,AbsTol=1e-14);
            testCase.verifyEqual(d.PredictionError,1,AbsTol=1e-14);
            testCase.verifyEqual(d.Direction,"maximize");
            testCase.verifyEqual(d.Denominator,"rmse");
            testCase.verifyEqual(patworks.metrics.rpd(y,p,Denominator="sep"),Inf);
        end

        function weightsAndOutputsHaveIndependentUnits(testCase)
            y = [1;2;4;8];
            p = y+[1;0;-1;2];
            w = [1;2;0;3];
            mu = (1+2*2+3*8)/6;
            sd = sqrt(((1-mu)^2+2*(2-mu)^2+3*(8-mu)^2)/(6-14/6));
            goal = sd/sqrt(13/6);
            [r,d] = patworks.metrics.rpd([y,10*y],[p,10*y+20*(p-y)],SampleWeights=w);
            testCase.verifyEqual(d.PerOutput,[goal,goal/2],RelTol=1e-13);
            testCase.verifyEqual(r,0.75*goal,RelTol=1e-13);
            testCase.verifyEqual(d.PositiveWeightCount,3);
            testCase.verifyEqual(patworks.metrics.evaluate(y,p,Metric="rpdsep"), ...
                std(y)/std(p-y),RelTol=1e-13);
        end

        function rescalingByLargeAndSmallFactorsPreservesRPD(testCase)
            y = [1;2;3]*[1e200 1e-200];
            p = [2;3;4]*[1e200 1e-200];
            [~,d] = patworks.metrics.rpd(y,p);
            testCase.verifyEqual(d.PerOutput,[1 1],AbsTol=1e-14);
        end

        function zeroAndUndefinedCasesAreExplicit(testCase)
            testCase.verifyTrue(isnan(patworks.metrics.rpd(2,2)));
            testCase.verifyTrue(isnan(patworks.metrics.rpd([2;2],[2;2])));
            testCase.verifyEqual(patworks.metrics.rpd([1;2],[1;2]),Inf);
            testCase.verifyEqual(patworks.metrics.rpd([2;2],[1;3]),0);
            testCase.verifyTrue(isnan(patworks.metrics.rpd([1;2],[2;3],SampleWeights=[1;0])));
            testCase.verifyError(@() patworks.metrics.rpd([1;NaN],[2;3]), ...
                'patworks:metrics:InvalidResponses');
        end

        function pooledScoreUsesAllPredictedRows(testCase)
            i = (1:42)';
            X = [sin(i/3),cos(i/4),sin(i/7)];
            y = 1+X*[1;2;3]+0.01*cos(i);
            folds = patworks.modelSelection.makeSplits(42,Method="kfold",NumFolds=4,Seed=123);
            cv = patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=2),X,y,Splits=folds,Scoring="rpd",NJobs=1);
            ref = std(cv.PooledTruth)/sqrt(mean((cv.PooledPredictions-cv.PooledTruth).^2));
            testCase.verifyEqual(cv.PooledScore,ref,RelTol=1e-12);
        end
    end
end
