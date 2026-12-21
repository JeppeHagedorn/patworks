classdef NumericalSentinelTest < matlab.unittest.TestCase
    %NumericalSentinelTest - Fast independent checks of the numerical core
    %   Small cases with an independent answer (QR least squares, SVD,
    %   closed-form derivatives, hand counts, scalar formulas, a unit or
    %   offset change). No figures, files or parallel pool: run it after any
    %   numerical change, before the affected class tests.

    properties (TestParameter)
        algorithm = struct('direct',1,'gram',2)
        derivative = struct('smooth',0,'first',1,'second',2,'third',3)
        multiplier = struct('one',1,'tiny',1e-170,'huge',1e160)
    end

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test,TestTags={'Unit','Native'})
        function fullRankPLSPredictsLikeQR(testCase,algorithm)
            stream = RandStream('mt19937ar','Seed',412);
            x = randn(stream,48,5);
            y = randn(stream,48,2);
            z = randn(stream,11,5);
            expected = [ones(11,1),z]*([ones(48,1),x]\y);
            model = fit(patworks.regression.PLS(NumComponents=5,Algorithm=algorithm),x,y);
            testCase.verifyEqual(predict(model,z),expected,AbsTol=1e-10);
        end

        function spectraUnitChangesPreservePredictions(testCase,algorithm)
            stream = RandStream('mt19937ar','Seed',7331);
            x = randn(stream,40,8);
            z = randn(stream,9,8);
            y = x(:,1)-3*x(:,3)+0.01*randn(stream,40,1);
            template = patworks.regression.PLS(NumComponents=3,Algorithm=algorithm);
            expected = predict(fit(template,x,y),z);
            for k = [1e-12 1e12]
                actual = predict(fit(template,k*x,y),k*z);
                testCase.verifyLessThan(max(abs(actual-expected)),1e-9,sprintf('X unit multiplier %g',k));
            end
        end

        function cubicDerivativeIncludesBothEdges(testCase,derivative)
            u = -24:24;
            x = [u.^3-2*u; 3*u.^2+1];
            target = {x,[3*u.^2-2; 6*u],[6*u; 6+0*u],[6+0*u; 0*u]};
            sg = patworks.preprocessing.SavGol(Window=9,PolyOrder=3,Derivative=derivative,PaddingMode="interp");
            testCase.verifyEqual(transform(fit(sg,x),x),target{derivative+1},AbsTol=1e-9);
        end

        function pcaHeldOutProjectionIgnoresSignChoice(testCase)
            stream = RandStream('mt19937ar','Seed',301);
            x = randn(stream,54,8);
            z = randn(stream,12,8);
            [~,~,v] = svd(x-mean(x),'econ');
            fitted = fit(patworks.decomposition.PCA(NumComponents=3),x);
            expected = (z-mean(x))*v(:,1:3)*v(:,1:3)'+mean(x);
            testCase.verifyEqual(fitted.inverseTransform(fitted.transform(z)),expected,AbsTol=1e-10);
        end

        function zeroWeightDoesNotChangeClassBalance(testCase)
            truth = [1;1;0;0;0];
            predicted = [1;0;0;1;1];
            w = [3;1;5;1;0];
            score = patworks.metrics.balancedAccuracy(truth,predicted,SampleWeights=w);
            testCase.verifyEqual(score,(3/4+5/6)/2,AbsTol=1e-12);
            testCase.verifyEqual(patworks.metrics.matthewsCorrelation(truth,predicted,SampleWeights=w), ...
                14/24,AbsTol=1e-12);
        end

        function missingPairExcludedBeforeBiasAndSpread(testCase)
            r = patworks.metrics.regressionStatistics([2;4;6;8],[1;6;11;NaN]);
            s = r.Summary;
            testCase.verifyEqual([s.N s.MissingPairs],[3 1]);
            testCase.verifyEqual([s.Bias s.RMSE s.SEP],[2 sqrt(10) 3],AbsTol=1e-12);
        end

        function agreementStatisticsFollowTheUnits(testCase,multiplier)
            % Reference -3:3, errors [1 -1 0 2 0 -1 1]: the scalar formulas
            % against a QR fit of the agreement line, at extreme units.
            x = (-3:3)';
            p = x+[1;-1;0;2;0;-1;1];
            design = [ones(7,1),x];
            coefficients = design\p;
            expected = [norm(p-x)/sqrt(7), 1-norm(p-x)^2/norm(x)^2, coefficients(2), ...
                norm(p-design*coefficients)/sqrt(5), std(p-x)];
            s = multiplier;
            y = s*x;
            q = s*p;
            report = patworks.metrics.regressionStatistics(y,q).Summary;
            actual = [patworks.metrics.rmse(y,q)/s, patworks.metrics.r2(y,q), ...
                patworks.metrics.slope(y,q), patworks.metrics.syx(y,q)/s, patworks.metrics.sep(y,q)/s];
            weighted = [patworks.metrics.rmse(y,q,SampleWeights=ones(7,1))/s, ...
                patworks.metrics.r2(y,q,SampleWeights=ones(7,1)), ...
                patworks.metrics.slope(y,q,SampleWeights=ones(7,1)), ...
                patworks.metrics.syx(y,q,SampleWeights=ones(7,1))/s, ...
                patworks.metrics.sep(y,q,SampleWeights=ones(7,1))/s];
            reported = [report.RMSE/s, report.R2, report.Slope, report.Syx/s, report.SEP/s];
            testCase.verifyEqual(actual,expected,AbsTol=1e-11);
            testCase.verifyEqual(weighted,expected,AbsTol=1e-11);
            testCase.verifyEqual(reported,expected,AbsTol=1e-11);
        end

        function agreementLineIgnoresACommonOffset(testCase)
            x = (-3:3)';
            p = x+[1;-1;0;2;0;-1;1];
            design = [ones(7,1),x];
            expected = norm(p-design*(design\p))/sqrt(5);
            for offset = [1e8 1e12 1e15]
                report = patworks.metrics.regressionStatistics(x+offset,p+offset).Summary;
                testCase.verifyEqual(report.Syx,expected,sprintf('report, offset %g',offset),AbsTol=1e-10);
                testCase.verifyEqual(patworks.metrics.syx(x+offset,p+offset),expected, ...
                    sprintf('syx, offset %g',offset),AbsTol=1e-10);
            end
        end

        function collinearPathPreservesWeightedChoiceAndPredictions(testCase)
            stream = RandStream('mt19937ar','Seed',111);
            x = randn(stream,54,5);
            y = x(:,1)-3*x(:,3)+0.2*randn(stream,54,1);
            x = [x x(:,1:4)+1e-10*randn(stream,54,4)];
            w = (1:54)'.^2;
            w(1:4) = 0;
            splits = patworks.modelSelection.makeSplits(54,Method="venetian",NumFolds=5);
            path = patworks.modelSelection.plsPathSearch(@(~) [],struct(),1:4,x,y, ...
                Splits=splits,NJobs=1,Refit=false,SampleWeights=w);
            scores = zeros(4,1);
            predictions = zeros(54,4);
            for j = 1:4
                model = patworks.regression.PLS(NumComponents=j);
                cv = patworks.modelSelection.crossValidate(model,x,y,Splits=splits,NJobs=1,SampleWeights=w);
                predictions(:,j) = cv.OutOfFoldPredictions;
                scores(j) = sqrt(sum(w.*(predictions(:,j)-y).^2)/sum(w));
            end
            [~,best] = min(scores);
            testCase.verifyEqual(path.Results.PooledScore,scores,AbsTol=1e-10);
            testCase.verifyEqual(path.BestNumComponents,best);
            testCase.verifyEqual(path.BestCV.OutOfFoldPredictions,predictions(:,best),AbsTol=1e-9);
        end
    end
end
