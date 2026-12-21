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
        offset = struct('e12',1e12,'e15',1e15)
        shrink = struct('nano',1e-9,'pico',1e-12)
        gain = struct('compressed',0.8,'unit',1)
        shift = struct('none',0,'e12',1e12)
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

        function [X,y,splits] = screeningData()
            stream = RandStream('mt19937ar','Seed',2027);
            X = randn(stream,30,6);
            y = X*[1;-2;0.5;0;0;1]+0.3*randn(stream,30,1);
            splits = patworks.modelSelection.makeSplits(30,Method="venetian",NumFolds=5);
        end

        function v = textbook(y,q)
            % Plain formulas for well-conditioned (shifted) data.
            n = numel(y);
            dy = y-mean(y);
            dp = q-mean(q);
            b = sum(dy.*dp)/sum(dy.^2);
            v = struct('r2',1-sum((q-y).^2)/sum(dy.^2),'slope',b, ...
                'syx',sqrt(sum((dp-b*dy).^2)/(n-2)),'intercept',mean(q)-b*mean(y));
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
            % Irregular 0.01-scale data with a common offset. Subtracting
            % the offset is exact (Sterbenz), so the textbook formulas on
            % the shifted data are an independent, well-conditioned answer.
            % The old formulas centred about a rounded mean: in a NumPy
            % emulation they gave, at 1e12 and 1e15, R2 off by 2e-9 and 4e-2
            % (0.6316 instead of 0.6048), slope by 3e-8 and 1.5e-2 (1.1053
            % instead of 1.0887) and Syx by 2.5e-7 and 5.3e-3 relative.
            x = [-0.31;-0.17;-0.05;0.02;0.13;0.22;0.36];
            e = [0.11;-0.07;0.03;0.19;-0.02;-0.13;0.08];
            y = offset+x;
            q = offset+(x+e);
            want = MetricScaleStabilityTest.textbook(y-offset,q-offset);
            for name = ["r2","slope"]
                testCase.verifyEqual(patworks.metrics.evaluate(y,q,Metric=name),want.(name), ...
                    sprintf('%s at offset %g',name,offset),AbsTol=1e-13);
            end
            testCase.verifyEqual(patworks.metrics.syx(y,q),want.syx, ...
                sprintf('syx at offset %g',offset),RelTol=1e-12);
            s = patworks.metrics.regressionStatistics(y,q).Summary;
            testCase.verifyEqual([s.R2 s.Slope],[want.r2 want.slope],AbsTol=1e-13);
            testCase.verifyEqual(s.Syx,want.syx,RelTol=1e-12);
            m = patworks.regression.internal.predictionMetrics(y,q);
            testCase.verifyEqual([m.R2 m.Slope],[want.r2 want.slope],AbsTol=1e-13);
            testCase.verifyEqual(m.Syx,want.syx,RelTol=1e-12);
            % The errors carry no offset here, so RMSE, MAE, bias and SEP
            % were already exact; the next test offsets the errors.
        end

        function offsetErrorsKeepTheirSpread(testCase,offset,gain)
            % Predictions with a large bias: P = OFFSET + GAIN*x + e. The
            % errors P - Y are rounded at the scale of the bias, so the SD of
            % the errors (SEP) and a line fitted through them lose digits;
            % the line must come from P directly. Subtracting the offset
            % from P is exact (Sterbenz), so the textbook formulas on the
            % shifted data are the answer. Old values in a NumPy emulation:
            % SEP off by 3.7e-7 (1e12) and 3.8e-2 (1e15) relative; the
            % error-frame slope at gain 0.8 was 0.71250340539 instead of
            % 0.71257362496 (1e12) and 0.78712380609 instead of
            % 0.71521895837 (1e15), at gain 1 0.91234267031 instead of
            % 0.91241288989 and 1.1267120202 instead of 1.0548071725.
            x = [-0.31;-0.17;-0.05;0.02;0.13;0.22;0.36];
            e = [0.11;-0.07;0.03;0.19;-0.02;-0.13;0.08];
            q = offset+(gain*x+e);
            errors = q-x;                     % the stored errors
            want = std(errors-offset);        % exact shift, then textbook SD
            testCase.verifyEqual(patworks.metrics.sep(x,q),want,RelTol=1e-12);
            testCase.verifyEqual(patworks.metrics.regressionStatistics(x,q).Summary.SEP,want,RelTol=1e-12);
            testCase.verifyEqual(patworks.regression.internal.predictionMetrics(x,q).SEP,want,RelTol=1e-12);

            expected = MetricScaleStabilityTest.textbook(x,q-offset);
            % The intercept is about OFFSET, so it is known to its spacing.
            interceptTol = 4*eps(offset);
            testCase.verifyEqual(patworks.metrics.slope(x,q),expected.slope,RelTol=1e-12);
            testCase.verifyEqual(patworks.metrics.evaluate(x,q,Metric="slope"),expected.slope,RelTol=1e-12);
            testCase.verifyEqual(patworks.metrics.syx(x,q),expected.syx,RelTol=1e-12);
            s = patworks.metrics.regressionStatistics(x,q).Summary;
            testCase.verifyEqual([s.Slope s.Syx],[expected.slope expected.syx],RelTol=1e-12);
            testCase.verifyEqual(s.Intercept,offset+expected.intercept,AbsTol=interceptTol);
            m = patworks.regression.internal.predictionMetrics(x,q);
            testCase.verifyEqual([m.Slope m.Syx],[expected.slope expected.syx],RelTol=1e-12);
            testCase.verifyEqual(m.Intercept,offset+expected.intercept,AbsTol=interceptTol);
        end

        function shrunkPredictionsKeepTheirSlope(testCase,shrink,shift)
            % Predictions in much smaller units than the reference: slope b
            % = SHRINK. The error form 1 + (b - 1) would cancel to a relative
            % error of eps/b (2e-7 at b = 1e-9), so this regime fits P on Y
            % directly. Closed forms: slope b, Syx b*sqrt(52/35), intercept
            % b*2/7 - b*SHIFT.
            [x,p] = MetricScaleStabilityTest.fixture();
            y = x+shift;
            q = shrink*p;
            testCase.verifyEqual(patworks.metrics.slope(y,q),shrink,RelTol=1e-12);
            testCase.verifyEqual(patworks.metrics.syx(y,q),shrink*sqrt(52/35),RelTol=1e-12);
            s = patworks.metrics.regressionStatistics(y,q).Summary;
            testCase.verifyEqual([s.Slope s.Syx],[shrink shrink*sqrt(52/35)],RelTol=1e-12);
            testCase.verifyEqual(s.Intercept,shrink*2/7-shrink*shift,RelTol=1e-10);
            testCase.verifyEqual(patworks.metrics.r2(y,q),1-(sum((q-y).^2))/28,RelTol=1e-12);
        end

        function standardDeviationsAreNeverComplex(testCase)
            % Unequal weights with 1 < nEff < 2: the Syx divisor
            % (nEff - 2)/nEff is negative while the weighted residual sum of
            % squares about the line is positive, so the plain formula is
            % complex. The kernel gives NaN; ErrorSD keeps its positive
            % divisor (nEff - 1)/nEff (it cannot be negative, nEff >= 1).
            y = [1;2;4];
            p = [1.5;1;5];
            w = [10;1;1];                      % nEff = 144/102
            wn = w/sum(w);
            nEff = 1/sum(wn.^2);
            my = sum(wn.*y);
            mp = sum(wn.*p);
            b = sum(wn.*(y-my).*(p-mp))/sum(wn.*(y-my).^2);
            ss = sum(wn.*(p-mp-b*(y-my)).^2);
            testCase.assertLessThan(nEff,2);
            testCase.assertGreaterThan(ss,0);
            testCase.assertFalse(isreal(sqrt(ss/((nEff-2)/nEff))));
            m = patworks.metrics.internal.agreementMoments(y,p,w,["spread","line"]);
            testCase.verifyEqual(m.EffectiveCount,nEff,RelTol=1e-14);
            testCase.verifyTrue(isreal(m.LineSD) && isnan(m.LineSD));
            err = p-y;
            sd = sqrt(sum(wn.*(err-sum(wn.*err)).^2)*nEff/(nEff-1));
            testCase.verifyTrue(isreal(m.ErrorSD));
            testCase.verifyEqual(m.ErrorSD,sd,RelTol=1e-13);
            [value,details] = patworks.metrics.evaluate(y,p,Metric="syx",SampleWeights=[100;1;1]);
            testCase.verifyTrue(isreal(value) && isnan(value));
            testCase.verifyTrue(isreal(details.PerOutput) && all(isnan(details.PerOutput)));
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
            % Non-dyadic scans at an offset of 1e12: the old cell means were
            % rounded, which moved the pooled SD by 1.2e-7 relative in a
            % NumPy emulation. Subtracting the offset is exact, so the
            % textbook pooled SD of the shifted scans is the answer.
            c = 1e12;
            reference = c+[1;1;1;2;2;2];
            scans = c+[1.13;0.91;1.02;2.27;1.71;2.05];
            shifted = scans-c;
            groups = {shifted(1:3),shifted(4:6)};
            ss = sum((groups{1}-mean(groups{1})).^2)+sum((groups{2}-mean(groups{2})).^2);
            r = patworks.metrics.regressionStatistics(reference,scans,SpecimenIDs=[1;1;1;2;2;2]).Repeatability;
            testCase.verifyEqual(r.DegreesOfFreedom,4);
            testCase.verifyEqual(r.WithinSumSquares,ss,RelTol=1e-12);
            testCase.verifyEqual(r.PooledSD,sqrt(ss/4),RelTol=1e-12);
        end

        function screeningStatisticsFollowTheUnits(testCase)
            % screenPLS columns and its one-standard-error rule at units
            % 2^-565 (about 1e-170) and 2^531 (about 1e160). An exact power
            % of two scales the PLS predictions exactly, so every column must
            % scale with it. Before, RMSEC and RMSECV were 0 or Inf, R2,
            % slope and Syx NaN, and the fold-RMSE standard error 0 or NaN.
            [X,y,splits] = MetricScaleStabilityTest.screeningData();
            screen = @(response) patworks.modelSelection.screenPLS({{[]}},[1 3],X,response, ...
                Splits=splits,Refit=false,NJobs=1,RMSECVTolerance="1se");
            base = screen(y);
            testCase.assertTrue(all(base.Models.Status=="passed"));
            withUnits = ["RMSEC","RMSECV","BiasCV","SEPCV","SyxCV"];
            unitFree = ["Ratio","R2Cal","R2CV","SlopeCV"];
            for k = [-565 531]
                s = pow2(1,k);
                r = screen(s*y);
                label = sprintf('unit 2^%d',k);
                testCase.verifyTrue(all(r.Models.Status=="passed"),label);
                testCase.verifyEqual(r.Models{:,withUnits},s*base.Models{:,withUnits},label, ...
                    RelTol=1e-12,AbsTol=1e-12*s);
                testCase.verifyEqual(r.Models{:,unitFree},base.Models{:,unitFree},label,AbsTol=1e-12);
                testCase.verifyEqual(r.Thresholds.RMSECVStandardError, ...
                    s*base.Thresholds.RMSECVStandardError,label,RelTol=1e-12);
                testCase.verifyEqual(r.BestModelID,base.BestModelID,label);
            end
        end

        function screeningKeepsTheConstantReferenceConvention(testCase)
            % A constant reference has no R2, slope or Syx. mean(98.6*ones(n,1))
            % can differ from 98.6 in the last bit, which made the old screen
            % see a tiny nonzero spread and report finite values.
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                "patworks:regression:UnstableComponents"));
            [X,~,splits] = MetricScaleStabilityTest.screeningData();
            for s = [1 1e-170 1e160]
                r = patworks.modelSelection.screenPLS({{[]}},1,X,s*98.6*ones(30,1), ...
                    Splits=splits,Refit=false,NJobs=1);
                label = sprintf('multiplier %g',s);
                testCase.verifyTrue(all(r.Models.Status=="passed"),label);
                testCase.verifyTrue(all(isnan([r.Models.R2Cal r.Models.R2CV ...
                    r.Models.SlopeCV r.Models.SyxCV]),'all'),label);
                testCase.verifyTrue(all(isfinite([r.Models.RMSEC r.Models.RMSECV])),label);
            end
        end

        function methodAgreementFollowsTheUnits(testCase,multiplier)
            % assessMethodPerformance's agreement engine: errors +-1/4,
            % +-1/2, +-1/4 at three reference levels. Overall bias 0, RMSE
            % sqrt(1/8), level SDs sqrt(1/8), sqrt(1/2), sqrt(1/8), slope 1.
            % Before, RMSE and SD were 0 or Inf and the slope NaN at the
            % extremes.
            s = multiplier;
            reference = s*[1;1;2;2;3;3];
            result = reference+s*[0.25;-0.25;0.5;-0.5;0.25;-0.25];
            reports = table(reference,result,result-reference,(1:6)', ...
                VariableNames=["Reference","Result","Error","IndependentID"]);
            options = struct('IndependentUnit',"",'Confidence',0.95,'Coverage',0.95, ...
                'ErrorLimit',Inf,'VarianceRatio',NaN);
            [summary,levels] = patworks.validation.internal.agreementStudy(reports,"c",options);
            testCase.verifyEqual(summary.Bias,0,AbsTol=1e-14*s);
            testCase.verifyEqual(summary.RMSE,s*sqrt(1/8),RelTol=1e-13);
            testCase.verifyEqual(summary.Slope,1,AbsTol=1e-13);
            testCase.verifyEqual(summary.Intercept,0,AbsTol=1e-13*s);
            testCase.verifyEqual(levels.SD,s*sqrt([1/8;1/2;1/8]),RelTol=1e-13);
            testCase.verifyEqual(levels.RMSE,s*sqrt([1/16;1/4;1/16]),RelTol=1e-13);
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
