classdef MetricScaleStabilityTest < matlab.unittest.TestCase
    %MetricScaleStabilityTest - Regression metrics do not depend on the units or a common offset
    %   Seven-row fixture: reference -3:3 and errors [1 -1 0 2 0 -1 1]. Its
    %   exact statistics are RMSE sqrt(8/7), MSE 8/7, MAE 6/7, bias 2/7,
    %   SEP sqrt(26/21), R2 5/7, slope 1, intercept 2/7 and Syx sqrt(52/35).
    %   A unit multiplier s scales RMSE, MAE, bias, SEP, Syx and the
    %   intercept by s and MSE by s^2, and leaves R2 and the slope unchanged.
    %   Before the binary rescale, squares underflowed or overflowed at
    %   s = 1e-170 and 1e160 (RMSE 0 or Inf, R2, slope and Syx NaN in the
    %   report), and a common offset of 1e15 moved Syx from 1.21889880044 to
    %   1.21963109177.

    properties (TestParameter)
        multiplier = struct('one',1,'micro',1e-12,'tera',1e12,'tiny',1e-170,'huge',1e160)
        offset = struct('e8',1e8,'e12',1e12,'e15',1e15)
        metric = {'rmse','mse','mae','r2','sep','slope','syx'}
    end

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Static)
        function [x,p] = fixture()
            x = (-3:3)';
            p = x+[1;-1;0;2;0;-1;1];
        end

        function v = exact(s)
            % Closed-form statistics of the fixture at unit multiplier s.
            v = struct('rmse',s*sqrt(8/7),'mse',(s^2)*(8/7),'mae',s*6/7,'bias',s*2/7, ...
                'sep',s*sqrt(26/21),'r2',5/7,'slope',1,'intercept',s*2/7,'syx',s*sqrt(52/35));
        end

        function v = exactWeighted(s)
            % Closed form with SampleWeights [2 1 0 3 1 1 2]: effective
            % count 5, weighted means of the errors and of the reference.
            v = struct('rmse',s*sqrt(9/5),'mse',(s^2)*(9/5),'mae',s*6/5, ...
                'sep',s*sqrt(29/20),'r2',269/449,'slope',441/449,'syx',s*sqrt(867/449));
        end
    end

    methods (Access = private)
        function verifyMetric(testCase,actual,expected,name,label)
            % Scale-free statistics get an absolute tolerance; the others a
            % relative one. An MSE beyond the double range is compared exactly
            % (0 or Inf is then the correctly rounded value).
            if any(name==["r2","slope"])
                testCase.verifyEqual(actual,expected,label,AbsTol=1e-13);
            elseif expected==0 || isinf(expected)
                testCase.verifyEqual(actual,expected,label);
            else
                testCase.verifyEqual(actual,expected,label,RelTol=1e-13);
            end
        end
    end

    methods (Test,TestTags={'Unit','Native'})
        function scalarMetricsFollowTheUnits(testCase,multiplier,metric)
            [x,p] = MetricScaleStabilityTest.fixture();
            want = MetricScaleStabilityTest.exact(multiplier).(metric);
            y = multiplier*x;
            q = multiplier*p;
            name = string(metric);
            testCase.verifyMetric(patworks.metrics.evaluate(y,q,Metric=metric),want,name, ...
                sprintf('%s at multiplier %g',metric,multiplier));
            testCase.verifyMetric(patworks.metrics.evaluate(y,q,Metric=metric, ...
                SampleWeights=3*ones(7,1)),want,name, ...
                sprintf('%s, equal weights, at multiplier %g',metric,multiplier));
            f = str2func("patworks.metrics."+metric);
            testCase.verifyMetric(f(y,q),want,name,sprintf('%s() at multiplier %g',metric,multiplier));
        end

        function weightedMetricsFollowTheUnits(testCase,multiplier,metric)
            [x,p] = MetricScaleStabilityTest.fixture();
            w = [2;1;0;3;1;1;2];
            want = MetricScaleStabilityTest.exactWeighted(multiplier).(metric);
            actual = patworks.metrics.evaluate(multiplier*x,multiplier*p,Metric=metric,SampleWeights=w);
            testCase.verifyMetric(actual,want,string(metric), ...
                sprintf('weighted %s at multiplier %g',metric,multiplier));
        end

        function reportStatisticsFollowTheUnits(testCase,multiplier)
            [x,p] = MetricScaleStabilityTest.fixture();
            want = MetricScaleStabilityTest.exact(multiplier);
            s = patworks.metrics.regressionStatistics(multiplier*x,multiplier*p).Summary;
            testCase.verifyEqual([s.RMSE s.MAE s.Bias s.SEP s.Syx s.Intercept], ...
                [want.rmse want.mae want.bias want.sep want.syx want.intercept],RelTol=1e-13);
            testCase.verifyEqual([s.R2 s.Slope],[want.r2 want.slope],AbsTol=1e-13);
        end

        function modelReportStatisticsFollowTheUnits(testCase,multiplier)
            % The per-response statistics stored with fitted models and shown
            % on the predicted-vs-reference card.
            [x,p] = MetricScaleStabilityTest.fixture();
            want = MetricScaleStabilityTest.exact(multiplier);
            s = patworks.regression.internal.predictionMetrics(multiplier*x,multiplier*p);
            testCase.verifyEqual([s.RMSE s.MAE s.Bias s.SEP s.Syx s.Intercept], ...
                [want.rmse want.mae want.bias want.sep want.syx want.intercept],RelTol=1e-13);
            testCase.verifyEqual([s.R2 s.Slope],[want.r2 want.slope],AbsTol=1e-13);
        end

        function pathScorerAgreesWithEvaluateAtExtremeUnits(testCase,multiplier,metric)
            % Component-path searches score through the same kernel.
            [x,p] = MetricScaleStabilityTest.fixture();
            y = multiplier*x;
            path = cat(1,reshape(multiplier*p,1,7,1),reshape(multiplier*(2*p-x),1,7,1));
            for w = {[],[2;1;0;3;1;1;2]}
                fast = patworks.metrics.internal.scoreRegressionPath(string(metric),y,path,[1 2],w{1});
                slow = [patworks.metrics.evaluate(y,multiplier*p,Metric=metric,SampleWeights=w{1}); ...
                    patworks.metrics.evaluate(y,multiplier*(2*p-x),Metric=metric,SampleWeights=w{1})];
                testCase.verifyEqual(fast,slow,sprintf('%s at multiplier %g',metric,multiplier),RelTol=1e-14);
            end
        end

        function commonOffsetDoesNotCancel(testCase,offset)
            [x,p] = MetricScaleStabilityTest.fixture();
            y = x+offset;   % integers below 2^53: exactly representable
            q = p+offset;
            want = MetricScaleStabilityTest.exact(1);
            for name = ["rmse","mae","sep","syx"]
                testCase.verifyEqual(patworks.metrics.evaluate(y,q,Metric=name),want.(name), ...
                    sprintf('%s at offset %g',name,offset),RelTol=1e-13);
            end
            for name = ["r2","slope"]
                testCase.verifyEqual(patworks.metrics.evaluate(y,q,Metric=name),want.(name), ...
                    sprintf('%s at offset %g',name,offset),AbsTol=1e-13);
            end
            s = patworks.metrics.regressionStatistics(y,q).Summary;
            testCase.verifyEqual([s.RMSE s.MAE s.Bias s.SEP s.Syx], ...
                [want.rmse want.mae want.bias want.sep want.syx],RelTol=1e-13);
            testCase.verifyEqual([s.R2 s.Slope],[want.r2 want.slope],AbsTol=1e-13);
            % The intercept is ill-conditioned at an offset (its derivative
            % with respect to the slope is -mean(y)), so it is not checked.
        end

        function responsesOfDifferentScalesKeepTheirOwnExponent(testCase)
            [x,p] = MetricScaleStabilityTest.fixture();
            scales = [1e-170 1e160 1 1e-12];
            y = [x*scales(1), x*scales(2), x+1e15, x*scales(4)];
            q = [p*scales(1), p*scales(2), p+1e15, p*scales(4)];
            unit = [scales(1:2) 1 scales(4)];
            want = MetricScaleStabilityTest.exact(1);
            for name = ["rmse","mae","sep","syx"]
                [~,d] = patworks.metrics.evaluate(y,q,Metric=name);
                testCase.verifyEqual(d.PerOutput./unit,repmat(want.(name),1,4),char(name),RelTol=1e-13);
            end
            for name = ["r2","slope"]
                [~,d] = patworks.metrics.evaluate(y,q,Metric=name);
                testCase.verifyEqual(d.PerOutput,repmat(want.(name),1,4),char(name),AbsTol=1e-13);
            end
            s = patworks.metrics.regressionStatistics(y,q).Summary;
            testCase.verifyEqual(s.Syx./unit',repmat(want.syx,4,1),RelTol=1e-13);
            testCase.verifyEqual(s.R2,repmat(want.r2,4,1),AbsTol=1e-13);
        end

        function missingPairsUseSeparateMasksPerResponse(testCase)
            % Response 1 misses its second reference, response 2 its fifth
            % prediction; response 3 is complete. Closed forms of the six-row
            % fixtures: without row 2 RMSE sqrt(7/6), SEP sqrt(11/10),
            % R2 7/10, slope 61/70, intercept 19/35, Syx sqrt(179/140); without
            % row 5 RMSE sqrt(4/3), SEP sqrt(22/15), R2 113/161, slope 163/161,
            % intercept 54/161, Syx sqrt(295/161).
            [x,p] = MetricScaleStabilityTest.fixture();
            unit = [1e-170 1e160 1e-12];
            y = x*unit;
            q = p*unit;
            y(2,1) = NaN;
            q(5,2) = NaN;
            s = patworks.metrics.regressionStatistics(y,q).Summary;
            testCase.verifyEqual(s.N,[6;6;7]);
            testCase.verifyEqual(s.MissingPairs,[1;1;0]);
            full = MetricScaleStabilityTest.exact(1);
            rmse = [sqrt(7/6); sqrt(4/3); full.rmse];
            mae = [5/6; 1; full.mae];
            bias = [1/2; 1/3; full.bias];
            sep = [sqrt(11/10); sqrt(22/15); full.sep];
            syx = [sqrt(179/140); sqrt(295/161); full.syx];
            intercept = [19/35; 54/161; full.intercept];
            testCase.verifyEqual([s.RMSE s.MAE s.Bias s.SEP s.Syx s.Intercept]./unit', ...
                [rmse mae bias sep syx intercept],RelTol=1e-13);
            testCase.verifyEqual(s.R2,[7/10; 113/161; full.r2],AbsTol=1e-13);
            testCase.verifyEqual(s.Slope,[61/70; 163/161; full.slope],AbsTol=1e-13);
        end

        function repeatabilityPoolsWithoutOverflow(testCase)
            % Two specimens, two scans each; deviations +-1/8 and +-1/4 give a
            % pooled SD of sqrt(5/64) on 2 degrees of freedom.
            y = [1;1;2;2];
            p = [1.125;0.875;2.25;1.75];
            id = [1;1;2;2];
            for s = [1 1e-170 1e160]
                r = patworks.metrics.regressionStatistics(s*y,s*p,SpecimenIDs=id).Repeatability;
                testCase.verifyEqual(r.DegreesOfFreedom,2);
                testCase.verifyEqual(r.PooledSD,s*sqrt(5/64),sprintf('multiplier %g',s),RelTol=1e-13);
            end
            % Values exactly representable at 1e15 (spacing 1/8).
            r = patworks.metrics.regressionStatistics(y+1e15,p+1e15,SpecimenIDs=id).Repeatability;
            testCase.verifyEqual(r.WithinSumSquares,5/32,RelTol=1e-13);
            testCase.verifyEqual(r.PooledSD,sqrt(5/64),RelTol=1e-13);
        end

        function conventionsSurviveTheRescale(testCase)
            % Constant references, perfect predictions and small samples keep
            % their documented values at extreme units.
            for s = [1 1e-170 1e160]
                testCase.verifyEqual(patworks.metrics.r2(s*[5;5;5],s*[5;5;5]),1);
                testCase.verifyEqual(patworks.metrics.r2(s*[5;5;5],s*[4;5;6]),0);
                testCase.verifyTrue(isnan(patworks.metrics.slope(s*[5;5;5],s*[4;5;6])));
                testCase.verifyTrue(isnan(patworks.metrics.syx(s*[1;2],s*[1;3])));
                testCase.verifyTrue(isnan(patworks.metrics.sep(s,2*s)));
                testCase.verifyEqual(patworks.metrics.sep(s*[1;2;3],s*[2;3;4]),0,AbsTol=1e-14*s);
                testCase.verifyEqual(patworks.metrics.syx(s*[1;2;3],s*[3;5;7]),0,AbsTol=1e-14*s);
                testCase.verifyEqual(patworks.metrics.slope(s*[1;2;3],s*[3;5;7]),2,AbsTol=1e-15);
                t = patworks.metrics.regressionStatistics(s*[5;5;5],s*[4;5;6]).Summary;
                testCase.verifyTrue(isnan(t.R2) && isnan(t.Slope) && isnan(t.Intercept) && isnan(t.Syx));
                testCase.verifyEqual(t.Bias,0,AbsTol=1e-14*s);
            end
        end
    end
end
