classdef NativeLatentDiagnosticsTest < matlab.unittest.TestCase
    %NativeLatentDiagnosticsTest - Verify cumulative fitted Q/T2 paths
    properties (TestParameter)
        PLSAlgorithm={1,2}
        PCRIntercept={true,false}
    end
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'tests')));
        end
    end
    methods (Test)
        function diagonalPcaHasAnalyticalCumulativeDistances(testCase)
            [X,Q]=diagonalFixture();model=patworks.decomposition.PCA(NumComponents=3).fit(X);
            actual=patworks.inspector.latentDiagnostics(model,X,XTest=Q,Components=[3 1 2]);
            centered=Q-[5 -2 11];variances=(8/7)*[9 4 1];
            expectedT2=cumsum(centered.^2./variances,2);
            expectedIncrement=centered.^2./variances;
            expectedQ=[sum(centered(:,2:3).^2,2),centered(:,3).^2,zeros(size(Q,1),1)];
            testCase.verifyEqual(actual.Components,[3 1 2]);
            testCase.verifyEqual(actual.Test.Q,expectedQ(:,[3 1 2]),AbsTol=3e-12);
            testCase.verifyEqual(actual.Test.T2,expectedT2(:,[3 1 2]),AbsTol=3e-12);
            testCase.verifyEqual(actual.Test.T2Increment,expectedIncrement(:,[3 1 2]),AbsTol=3e-12);
            testCase.verifyEqual(actual.QLimit,[0 5 1],AbsTol=3e-12);
            testCase.verifyEqual(actual.T2Limit,(7/8)*[3 1 2],AbsTol=3e-12);
            testCase.verifyTrue(all(actual.ValidComponents));
            testCase.verifyEqual(actual.Geometry.Kind,"pca");
            testCase.verifyEqual(actual.Geometry.ComponentLabel,"PC");
        end
        function whiteningDoesNotChangeRawScoreGeometry(testCase)
            [X,Q]=diagonalFixture();plain=patworks.decomposition.PCA(NumComponents=3).fit(X);
            white=patworks.decomposition.PCA(NumComponents=3,Whiten=true).fit(X);
            first=patworks.inspector.latentDiagnostics(plain,X,XTest=Q);
            second=patworks.inspector.latentDiagnostics(white,X,XTest=Q);
            testCase.verifyEqual(second.Test.Q,first.Test.Q,AbsTol=2e-12);
            testCase.verifyEqual(second.Test.T2,first.Test.T2,AbsTol=2e-12);
            testCase.verifyEqual(second.Test.Scores,first.Test.Scores,AbsTol=2e-12);
        end
        function plsPrefixesMatchIndependentFits(testCase,PLSAlgorithm)
            [X,Y,Q]=spectralFixture();model=patworks.regression.PLS( ...
                NumComponents=3,Scale=true,Algorithm=PLSAlgorithm).fit(X,Y);
            actual=patworks.inspector.latentDiagnostics(model,X,XTest=Q);
            [q,t]=independentPlsPaths(X,Y,Q,PLSAlgorithm);
            testCase.verifyEqual(actual.Test.Q,q,AbsTol=2e-10);
            testCase.verifyEqual(actual.Test.T2,t,AbsTol=2e-10);
            testCase.verifyEqual(actual.Geometry.ComponentLabel,"LV");
            testCase.verifyEqual(actual.Geometry.ScoreCovariance,diag(var(model.XScores,0,1)),AbsTol=1e-13);
        end
        function referenceLimitsNeverUseTestOrValidationRows(testCase)
            [X,Y,Q]=spectralFixture();model=patworks.regression.PLS(NumComponents=3).fit(X,Y);
            first=patworks.inspector.latentDiagnostics(model,X,XTest=Q,XValidation=Q+1);
            second=patworks.inspector.latentDiagnostics(model,X,XTest=1e8*Q,XValidation=-1e7*Q);
            testCase.verifyEqual(second.Calibration,first.Calibration);
            testCase.verifyEqual(second.QLimit,first.QLimit);
            testCase.verifyEqual(second.T2Limit,first.T2Limit);
            testCase.verifyGreaterThan(max(second.Test.Q,[],'all'),max(first.Test.Q,[],'all'));
        end
        function percentilesAreTakenOnlyFromTheExplicitReference(testCase)
            [X,Y,Q]=spectralFixture();model=patworks.regression.PLS(NumComponents=2).fit(X,Y);
            actual=patworks.inspector.latentDiagnostics(model,X(1:11,:),XTest=Q,Confidence=.73);
            testCase.verifyEqual(actual.QLimit,independentPercentiles(actual.Calibration.Q,.73),AbsTol=2e-12);
            testCase.verifyEqual(actual.T2Limit,independentPercentiles(actual.Calibration.T2,.73),AbsTol=2e-12);
            testCase.verifyEqual(actual.Geometry.ScoreCovariance,diag(var(model.XScores,0,1)),AbsTol=1e-13);
        end
        function queryCohortAndLargeOffsetsDoNotMoveTheOrigin(testCase)
            [X,Q]=diagonalFixture();shift=2^40;
            model=patworks.decomposition.PCA(NumComponents=2).fit(X+shift);
            one=patworks.inspector.latentDiagnostics(model,X+shift,XTest=Q(1,:)+shift);
            many=patworks.inspector.latentDiagnostics(model,X+shift,XTest=[Q(1,:);1e5*Q(2,:)]+shift);
            base=patworks.inspector.latentDiagnostics( ...
                patworks.decomposition.PCA(NumComponents=2).fit(X),X,XTest=Q(1,:));
            testCase.verifyEqual(many.Test.Q(1,:),one.Test.Q,AbsTol=1e-12);
            testCase.verifyEqual(many.Test.T2(1,:),one.Test.T2,AbsTol=1e-12);
            testCase.verifyEqual(one.Test.Q,base.Test.Q,AbsTol=1e-12);
            testCase.verifyEqual(one.Test.T2,base.Test.T2,AbsTol=1e-12);
        end
        function zeroVariancePcaComponentsAreExplicitlyInvalid(testCase)
            X=[(-4:5).',zeros(10,2)];model=patworks.decomposition.PCA(NumComponents=3).fit(X);
            actual=patworks.inspector.latentDiagnostics(model,X,XTest=[2 1 1],Components=1:3);
            testCase.verifyEqual(actual.ValidComponents,[true false false]);
            testCase.verifyTrue(all(isnan(actual.Test.Q(:,2:3)),'all'));
            testCase.verifyTrue(all(isnan(actual.Test.T2(:,2:3)),'all'));
            testCase.verifyTrue(all(strlength(actual.InvalidReasons(2:3))>0));
            testCase.verifyTrue(all(isnan(actual.T2Limit(2:3))));
        end
        function laterLargePlsVarianceCannotInvalidateAnEarlierPrefix(testCase)
            first=[1;-1;zeros(6,1)]*2^-50;
            second=[0;0;1;-1;zeros(4,1)]*2^50;
            third=[zeros(4,1);1;-1;0;0];X=[first,second,third];Y=[first*2^250,second];
            model=patworks.regression.PLS(NumComponents=2,Scale=false).fit(X,Y);
            single=patworks.regression.PLS(NumComponents=1,Scale=false).fit(X,Y);
            query=X(1:4,:);actual=patworks.inspector.latentDiagnostics(model,X,XTest=query,Components=1:2);
            previous=patworks.inspector.latentDiagnostics(single,X,XTest=query);
            scores=model.transform(query);expected=cumsum(scores.^2./var(model.XScores,0,1),2);
            testCase.verifyEqual(model.MaxStableComponents,2);
            testCase.verifyEqual(actual.ValidComponents,[true true]);
            testCase.verifyEqual(actual.Test.T2,expected,AbsTol=1e-12);
            testCase.verifyEqual(actual.Test.T2(:,1),previous.Test.T2,AbsTol=1e-12);
            testCase.verifyEqual(actual.Geometry.ScoreCorrelationCholesky,eye(2),AbsTol=1e-12);
            testCase.verifyEqual(actual.Geometry.ScoreCholesky'*actual.Geometry.ScoreCholesky, ...
                actual.Geometry.ScoreCovariance,RelTol=1e-12);
        end
        function numericallyZeroPcaEigenvaluesRemainInvalid(testCase)
            H=hadamard(8);X=[H(:,2),H(:,3)*1e-12];
            model=patworks.decomposition.PCA(NumComponents=2).fit(X);
            actual=patworks.inspector.latentDiagnostics(model,X,Components=1:2);
            testCase.verifyEqual(actual.ValidComponents,[true false]);
            testCase.verifyTrue(all(isnan(actual.Calibration.T2(:,2))));
            testCase.verifyGreaterThan(strlength(actual.InvalidReasons(2)),0);
        end
        function defaultComponentListContainsOnlyValidPrefixes(testCase)
            X=[(-4:5).',zeros(10,2)];model=patworks.decomposition.PCA(NumComponents=3).fit(X);
            actual=patworks.inspector.latentDiagnostics(model,X);
            testCase.verifyEqual(actual.Components,1);
            testCase.verifyEqual(actual.ValidComponents,true);
            testCase.verifyEmpty(actual.Test);
            testCase.verifyEmpty(actual.Validation);
        end
        function exhaustedPlsDoesNotInventExtraLatentVariables(testCase)
            t=(-7:8).';X=t*[1 2 3 4];model=patworks.regression.PLS(NumComponents=3).fit(X,2*t);
            actual=patworks.inspector.latentDiagnostics(model,X,Components=[3 1 2]);
            testCase.verifyEqual(actual.ValidComponents,[false true false]);
            testCase.verifyTrue(all(isnan(actual.Calibration.Q(:,[1 3])),'all'));
            testCase.verifyTrue(all(isnan(actual.Calibration.T2(:,[1 3])),'all'));
            testCase.verifyEqual(actual.Geometry.NumStableComponents,1);
        end
        function robustPcaPreservesFittedDistanceGeometry(testCase)
            [X,~,Q]=spectralFixture();model=patworks.decomposition.RobustPCA( ...
                NumComponents=2,NumTrials=30,Seed=17).fit(X);
            expected=model.diagnostics(Q);actual=patworks.inspector.latentDiagnostics(model,X,XTest=Q);
            testCase.verifyEqual(actual.Test.Q(:,2),expected.OrthogonalDistance.^2,AbsTol=2e-10);
            testCase.verifyEqual(actual.Test.T2(:,2),expected.ScoreDistance.^2,AbsTol=2e-10);
            testCase.verifyEqual(actual.Geometry.Kind,"robust-pca");
            testCase.verifyEqual(actual.Limits.Method,"calibration-percentile");
        end
        function robustPlsUsesTheFullLeadingRobustScoreCovariance(testCase)
            [X,Y,Q]=spectralFixture();model=patworks.regression.RobustPLS( ...
                NumComponents=2,NumTrials=30,Seed=19).fit(X,Y);
            expected=model.diagnostics(Q);actual=patworks.inspector.latentDiagnostics(model,X,XTest=Q);
            scores=model.transform(Q);first=(scores(:,1)-model.ScoreCenter(1)).^2/model.ScoreCovariance(1,1);
            testCase.verifyEqual(actual.Test.T2(:,1),first,AbsTol=2e-10);
            testCase.verifyEqual(actual.Test.T2(:,2),expected.ScoreDistance.^2,AbsTol=2e-9);
            testCase.verifyEqual(actual.Test.Q(:,2),expected.OrthogonalDistance.^2,AbsTol=2e-10);
            testCase.verifyGreaterThanOrEqual(min(actual.Test.T2Increment,[],'all'),-1e-12);
        end
        function pcrSupportsItsFittedCenterAndScale(testCase,PCRIntercept)
            [X,Y,Q]=spectralFixture();model=patworks.regression.PCR( ...
                NumComponents=3,FitIntercept=PCRIntercept,Scale=true,NJobs=1).fit(X,Y);
            actual=patworks.inspector.latentDiagnostics(model,X,XTest=Q);
            [q,t]=independentPcrPaths(X,Y,Q,PCRIntercept);
            testCase.verifyEqual(actual.Test.Q,q,AbsTol=2e-10);
            testCase.verifyEqual(actual.Test.T2,t,AbsTol=2e-10);
            testCase.verifyEqual(actual.Geometry.Kind,"pcr");
        end
        function fittedPipelinePreservesFeatureMetadataAndNeverRefits(testCase)
            [X,~,Q]=spectralFixture();axis=1100:2:1108;
            prefix=patworks.preprocessing.IndexSelector(Features=[1 3 5]).fit(X);
            identity=latentdiagnosticstest.FixedPrefix(3,false);
            final=patworks.decomposition.PCA(NumComponents=2).fit(prefix.transform(X));
            model=patworks.Pipeline.fromFittedSteps({prefix,identity,final});before=model;
            actual=patworks.inspector.latentDiagnostics(model,X,XTest=Q,Metadata=struct('XAxis',axis));
            expected=patworks.inspector.latentDiagnostics(final,X(:,[1 3 5]),XTest=Q(:,[1 3 5]));
            testCase.verifyEqual(actual.Test.Q,expected.Test.Q,AbsTol=1e-12);
            testCase.verifyEqual(actual.Test.T2,expected.Test.T2,AbsTol=1e-12);
            testCase.verifyEqual(actual.Metadata.XAxis,axis([1 3 5]));
            testCase.verifyEqual(model,before);
        end
        function rowChangingPrefixesFailWithAClearError(testCase)
            [X,~,~]=spectralFixture();prefix=latentdiagnosticstest.FixedPrefix(5,true);
            model=patworks.Pipeline.fromFittedSteps({prefix,patworks.decomposition.PCA(NumComponents=2).fit(X)});
            testCase.verifyError(@()patworks.inspector.latentDiagnostics(model,X), ...
                'patworks:diagnostics:SampleCountChanged');
        end
        function nestedTerminalPipelinesMatchTheFlatFittedChain(testCase)
            [X,~,Q]=spectralFixture();axis=1100:2:1108;
            scaler=patworks.preprocessing.StandardScaler().fit(X);scaled=scaler.transform(X);
            selector=patworks.preprocessing.IndexSelector(Features=[1 3 5]).fit(scaled);
            final=patworks.decomposition.PCA(NumComponents=2).fit(selector.transform(scaled));
            flat=patworks.Pipeline.fromFittedSteps({scaler,selector,final});
            terminal=patworks.Pipeline.fromFittedSteps({selector,final});
            nested=patworks.Pipeline.fromFittedSteps({scaler,terminal});before=nested;
            expected=patworks.inspector.latentDiagnostics(flat,X,XTest=Q,Metadata=struct('XAxis',axis));
            actual=patworks.inspector.latentDiagnostics(nested,X,XTest=Q,Metadata=struct('XAxis',axis));
            testCase.verifyEqual(actual,expected);
            testCase.verifyEqual(actual.Metadata.XAxis,axis([1 3 5]));
            testCase.verifyEqual(nested,before);
        end
        function rotatedAndSparseSequentialPathsAreExplicitlyUnsupported(testCase)
            [X,~,~]=spectralFixture();pca=patworks.decomposition.PCA(NumComponents=2).fit(X);
            rotated=patworks.decomposition.orthomax(pca);
            testCase.verifyError(@()patworks.inspector.latentDiagnostics(rotated,X), ...
                'patworks:diagnostics:LatentPrefixUnsupported');
            testCase.verifyError(@()patworks.inspector.latentDiagnostics(patworks.decomposition.SparsePCA(),X), ...
                'patworks:diagnostics:LatentPrefixUnsupported');
        end
        function invalidRequestsAndPrematureUseAreRejected(testCase)
            [X,Q]=diagonalFixture();model=patworks.decomposition.PCA(NumComponents=3).fit(X);
            testCase.verifyError(@()patworks.inspector.latentDiagnostics(patworks.decomposition.PCA(),X),'patworks:estimator:NotFitted');
            testCase.verifyError(@()patworks.inspector.latentDiagnostics(model,X,Components=[1 1]),'patworks:diagnostics:InvalidComponent');
            testCase.verifyError(@()patworks.inspector.latentDiagnostics(model,X,Components=4),'patworks:diagnostics:InvalidComponent');
            testCase.verifyError(@()patworks.inspector.latentDiagnostics(model,X,XTest=Q(:,1:2)),'patworks:estimator:FeatureMismatch');
        end
    end
end
function [X,Q]=diagonalFixture()
    H=hadamard(8);X=H(:,2:4).*[3 2 1]+[5 -2 11];Q=[7 2 14;4 -3 9];
end
function [X,Y,Q]=spectralFixture()
    r=(1:32).';X=sin(r*(1:5)/7)+cos(r*(1:5)/13)+.02*cos(r.^2*(1:5));
    Y=[2*X(:,1)-.4*X(:,3),X(:,2)+.3*X(:,4)];Q=X(3:8,:)+.07*cos((1:6).'*(1:5));
end
function [Q,T2]=independentPlsPaths(X,Y,query,algorithm)
    Q=zeros(size(query,1),3);T2=Q;
    for count=1:3
        model=patworks.regression.PLS(NumComponents=count,Scale=true,Algorithm=algorithm).fit(X,Y);
        scores=model.transform(query);residual=query-model.inverseTransform(scores);
        Q(:,count)=sum(residual.^2,2);T2(:,count)=sum(scores.^2./var(model.XScores,0,1),2);
    end
end
function [Q,T2]=independentPcrPaths(X,Y,query,intercept)
    Q=zeros(size(query,1),3);T2=Q;
    for count=1:3
        model=patworks.regression.PCR(NumComponents=count,FitIntercept=intercept,Scale=true,NJobs=1).fit(X,Y);
        scores=model.transform(query);reconstructed=(scores*model.XLoadings.').*model.XScale+model.XMean;
        Q(:,count)=sum((query-reconstructed).^2,2);T2(:,count)=sum(scores.^2./model.ExplainedVariance.',2);
    end
end
function values=independentPercentiles(matrix,probability)
    sorted=sort(matrix,1);position=1+(size(matrix,1)-1)*probability;
    low=floor(position);high=ceil(position);values=sorted(low,:)+(position-low)*(sorted(high,:)-sorted(low,:));
end
