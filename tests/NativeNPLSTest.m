classdef NativeNPLSTest < matlab.unittest.TestCase
    %NativeNPLSTest - Verify native multilinear supervised tensor regression
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Unit','Native','Multiway'})
        function rankOneTensorPredictsMultipleResponsesWithCalibrationMeans(testCase)
            [X,Y,Q,expected]=rankOneFixture();
            template=patworks.multiway.NPLS(NumComponents=1,SampleMode=3);
            fitted=template.fit(X,Y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyEqual(fitted.predict(Q),expected,AbsTol=2e-10);
            testCase.verifyEqual(fitted.YMean,mean(Y,1),AbsTol=1e-13);
            testCase.verifyEqual(fitted.transform(X),fitted.XScores,AbsTol=2e-11);
            testCase.verifyEqual(fitted.NumComponentsFitted,1);
            testCase.verifyTrue(fitted.Converged);
            reconstruction=fitted.reconstruct();
            testCase.verifyLessThan(norm(reconstruction(:)-X(:)),1e-9);
            testCase.verifyEqual(fitted.predict(Q(:,:,1)),expected(1,:),AbsTol=2e-10);
        end
        function oneComponentMatchesIndependentCovarianceMatrixSvd(testCase)
            raw=reshape(sin((1:210)/7)+cos((1:210)/11),[3 5 14]);
            Y=[sin((1:14)'/3),cos((1:14)'/5)];
            Y=Y(:,1)+.4*Y(:,2);
            rows=reshape(permute(raw,[3 1 2]),14,15);
            centered=rows-mean(rows,1);response=Y-mean(Y,1);
            covariance=reshape(centered'*response,3,5);
            [left,~,right]=svd(covariance,'econ');
            weight=kron(right(:,1),left(:,1));
            score=centered*weight;
            expected=score*(score\response)+mean(Y,1);
            fitted=patworks.multiway.NPLS(NumComponents=1,SampleMode=3).fit(raw,Y);
            testCase.verifyEqual(fitted.predict(raw),expected,AbsTol=2e-10);
            testCase.verifyLessThan(rank(reshape(fitted.FeatureWeights(:,1),3,5),1e-10),2);
            testCase.verifyGreaterThan(norm(weight-(centered'*response)/norm(centered'*response)),1e-3);
        end
        function twoOrthogonalTensorComponentsRecoverHeldoutTruth(testCase)
            [X,Y,Q,expected]=twoComponentFixture();
            fitted=patworks.multiway.NPLS(NumComponents=2,SampleMode=3).fit(X,Y);
            testCase.verifyEqual(fitted.predict(Q),expected,AbsTol=1e-9);
            testCase.verifyEqual(fitted.XScores\(Y-fitted.YMean), ...
                fitted.ScoreCoefficients,AbsTol=2e-10);
            testCase.verifySize(fitted.Factors{1},[3 2]);
            testCase.verifySize(fitted.Factors{2},[4 2]);
            testCase.verifySize(fitted.Factors{3},[20 2]);
            testCase.verifyLessThanOrEqual(max(diff(fitted.YResidualSumSquares)),1e-10);
            testCase.verifyEqual(fitted.score(Q,expected),1,AbsTol=1e-10);
        end
        function arbitrarySampleModeAndOneQueryAreEquivalent(testCase)
            [X,Y,Q,expected]=rankOneFixture();
            sampleFirst=patworks.multiway.NPLS(NumComponents=1,SampleMode=1).fit(permute(X,[3 1 2]),Y);
            sampleSecond=patworks.multiway.NPLS(NumComponents=1,SampleMode=2).fit(permute(X,[1 3 2]),Y);
            testCase.verifyEqual(sampleFirst.predict(permute(Q,[3 1 2])),expected,AbsTol=2e-10);
            testCase.verifyEqual(sampleSecond.predict(permute(Q,[1 3 2])),expected,AbsTol=2e-10);
            testCase.verifyEqual(sampleFirst.predict(permute(Q(:,:,1),[3 1 2])),expected(1,:),AbsTol=2e-10);
            testCase.verifySize(sampleFirst.Factors{1},[18 1]);
            testCase.verifySize(sampleFirst.Factors{2},[4 1]);
        end
        function fourWayFitRetainsThreeSeparateFeatureFactors(testCase)
            t=(-4:5)';query=[-2.3;6.2];
            pattern=reshape([1;2;-.5],3,1,1).*reshape([2;-.2],1,2,1).*reshape([1;-.4;2;3],1,1,4);
            X=pattern.*reshape(t,1,1,1,[])+.7;
            Q=pattern.*reshape(query,1,1,1,[])+.7;
            fitted=patworks.multiway.NPLS(NumComponents=1,SampleMode=4,Seed=8).fit(X,[3*t+12,-t+4]);
            testCase.verifyEqual(fitted.predict(Q),[3*query+12,-query+4],AbsTol=1e-9);
            testCase.verifyNumElements(fitted.Weights,3);
            testCase.verifySize(fitted.Weights{1},[3 1]);
            testCase.verifySize(fitted.Weights{2},[2 1]);
            testCase.verifySize(fitted.Weights{3},[4 1]);
            testCase.verifyTrue(fitted.Converged);
        end
        function explicitFeatureShapeAllowsNativeMatrixPipelineAndCv(testCase)
            [X,Y,Q,expected]=rankOneFixture();
            rows=reshape(permute(X,[3 1 2]),18,20);
            query=reshape(permute(Q,[3 1 2]),3,20);
            estimator=patworks.multiway.NPLS(NumComponents=1,FeatureShape=[4 5],SampleMode=3);
            pipeline=patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false),estimator});
            fitted=pipeline.fit(rows,Y);
            cv=patworks.modelSelection.crossValidate(estimator,rows,Y, ...
                FoldIDs=repmat((1:3)',6,1),Scoring="rmse",NJobs=1,ReturnModels=true);
            testCase.verifyEqual(fitted.predict(query),expected,AbsTol=3e-10);
            testCase.verifyLessThan(max(cv.FoldScores),1e-9);
            testCase.verifyEqual(cv.OutOfFoldPredictions,Y,AbsTol=1e-9);
            testCase.verifyFalse(estimator.IsFitted);
        end
        function predictionIsCohortIndependentAndFitIsFresh(testCase)
            [X,Y,Q,expected]=rankOneFixture();
            fitted=patworks.multiway.NPLS(NumComponents=1,SampleMode=3).fit(X,Y);
            before=fitted;
            singlePrediction=fitted.predict(Q(:,:,2));
            changed=fitted.fit(2*X+5,Y(:,1)-7);
            fresh=patworks.multiway.NPLS(NumComponents=1,SampleMode=3).fit(2*X+5,Y(:,1)-7);
            testCase.verifyEqual(singlePrediction,expected(2,:),AbsTol=2e-10);
            testCase.verifyEqual(fitted,before);
            testCase.verifyEqual(changed.predict(2*Q+5),fresh.predict(2*Q+5),AbsTol=2e-10);
            testCase.verifyEqual(changed.NumResponses,1);
            testCase.verifyEqual(changed.YMean,mean(Y(:,1))-7,AbsTol=1e-13);
        end
        function declaredFeatureShapeAlsoAcceptsOneCompleteTensorSample(testCase)
            [X,Y,Q,expected]=rankOneFixture();
            fitted=patworks.multiway.NPLS(NumComponents=1,FeatureShape=[4 5],SampleMode=3).fit(X,Y);
            single=Q(:,:,1);row=reshape(single,1,[]);
            testCase.verifyEqual(fitted.predict(single),expected(1,:),AbsTol=2e-10);
            testCase.verifyEqual(fitted.predict(row),expected(1,:),AbsTol=2e-10);
            testCase.verifyEqual(fitted.predict(Q),expected,AbsTol=2e-10);
            testCase.verifyEqual(fitted.transform(single),fitted.transform(row),AbsTol=2e-10);
            testCase.verifyError(@()fitted.predict(ones(4,6)),'patworks:multiway:ShapeMismatch');
        end
        function callerStateMetadataAndPersistenceRemainNative(testCase)
            [X,Y,Q,expected]=rankOneFixture();
            stream=RandStream.getGlobalStream;state=stream.State;oldPath=path;folder=pwd;
            metadata=struct('Experiment',"native independent tensor");
            fitted=patworks.multiway.NPLS(NumComponents=1,Seed=9,SampleMode=3).fit(X,Y,Metadata=metadata);
            file=[tempname '.mat'];
            testCase.addTeardown(@()delete(file));
            save(file,'fitted');loaded=load(file,'fitted');
            testCase.verifyEqual(loaded.fitted.predict(Q,Metadata=metadata),expected,AbsTol=2e-10);
            testCase.verifySameHandle(RandStream.getGlobalStream,stream);
            testCase.verifyEqual(stream.State,state);
            testCase.verifyEqual(path,oldPath);
            testCase.verifyEqual(pwd,folder);
            testCase.verifyEqual(fitted.TrainingMetadata,metadata);
        end
        function constantResponsesBecomeAnExplicitInterceptOnlyFit(testCase)
            [X,~,Q]=rankOneFixture();
            fitted=patworks.multiway.NPLS(NumComponents=2,SampleMode=3).fit(X,repmat([9 -4],18,1));
            testCase.verifyEqual(fitted.NumComponentsFitted,0);
            testCase.verifyEqual(fitted.predict(Q),repmat([9 -4],3,1));
            testCase.verifyEqual(fitted.TerminationReason,"no-response-variation");
        end
        function exhaustedPredictiveRankIsReportedWithoutInventedFactors(testCase)
            [X,Y,Q,expected]=rankOneFixture();
            fitted=patworks.multiway.NPLS(NumComponents=3,SampleMode=3).fit(X,Y);
            testCase.verifyEqual(fitted.NumComponentsFitted,1);
            testCase.verifySize(fitted.FeatureWeights,[20 1]);
            testCase.verifyEqual(fitted.predict(Q),expected,AbsTol=2e-10);
            testCase.verifyEqual(fitted.TerminationReason,"response-residual-tolerance");
        end
        function explicitIterationLimitDoesNotClaimConvergence(testCase)
            X=reshape(sin((1:336)/5)+cos((1:336)/13),[4 6 14]);
            Y=[sin((1:14)'/3),cos((1:14)'/4)];
            fitted=patworks.multiway.NPLS(NumComponents=1,MaxIterations=1,Tolerance=1e-14,SampleMode=3).fit(X,Y);
            testCase.verifyFalse(fitted.Converged);
            testCase.verifyEqual(fitted.TerminationReason,"iteration-limit");
            testCase.verifyTrue(all(isfinite(fitted.predict(X)),'all'));
        end
        function invalidInputsAndPrematurePredictionHaveSpecificErrors(testCase)
            [X,Y]=rankOneFixture();
            blank=patworks.multiway.NPLS(NumComponents=1,SampleMode=3);
            fitted=blank.fit(X,Y);
            testCase.verifyError(@()blank.predict(X),'patworks:estimator:NotFitted');
            testCase.verifyError(@()blank.fit(X,Y(1:3,:)),'patworks:multiway:Responses');
            testCase.verifyError(@()blank.fit(X,NaN(18,1)),'patworks:multiway:Responses');
            testCase.verifyError(@()blank.fit(ones(size(X)),Y),'patworks:multiway:DegenerateTensor');
            testCase.verifyError(@()fitted.predict(ones(4,6,2)),'patworks:multiway:ShapeMismatch');
            testCase.verifyError(@()blank.fit(ones(18,20),Y),'patworks:multiway:TensorShape');
            testCase.verifyError(@()patworks.multiway.NPLS(NumComponents=0,SampleMode=3),'MATLAB:validators:mustBePositive');
        end
        function singletonSecondModeReproducesOrdinaryPLS1(testCase)
            % With a feature mode of length one the multilinear restriction
            % is void and the covariance weights span the PLS1 Krylov space
            rows=(1:15)';columns=1:6;
            X=sin(rows*columns/5)+cos(rows*sqrt(columns)/3)+.05*rows;
            y=X*[1;-.5;.3;0;.2;-.1]+.1*cos(rows.^1.3);
            query=sin((16:19)'*columns/4)+cos((16:19)'*sqrt(columns)/2);
            reference=patworks.regression.PLS(NumComponents=3,Scale=false).fit(X,y);
            fitted=patworks.multiway.NPLS(NumComponents=3,FeatureShape=[6 1],SampleMode=3).fit(X,y);
            testCase.verifyEqual(fitted.NumComponentsFitted,3);
            testCase.verifyEqual(fitted.predict(query),reference.predict(query),AbsTol=1e-8);
            testCase.verifyEqual(fitted.predict(X),reference.predict(X),AbsTol=1e-8);
        end
        function interactionCoreIsTheLeastSquaresTuckerCore(testCase)
            % Bro, Smilde & de Jong (2001): with scores and mode weights
            % fixed, the residual is orthogonal to every core direction
            X=reshape(sin((1:240)/7)+cos((1:240).^1.1/5),[3 4 20]);
            Y=[sin((1:20)'/3),cos((1:20)'/4)+(1:20)'/10];
            fitted=patworks.multiway.NPLS(NumComponents=2,SampleMode=3).fit(X,Y);
            testCase.verifyEqual(fitted.NumComponentsFitted,2);
            testCase.verifySize(fitted.Core,[2 2 2]);
            rows=reshape(permute(X,[3 1 2]),20,12);
            rebuilt=reshape(permute(fitted.reconstruct(),[3 1 2]),20,12);
            residual=rows-rebuilt;
            normal=fitted.XScores'*residual*kron(fitted.Weights{2},fitted.Weights{1});
            testCase.verifyLessThan(max(abs(normal),[],'all'),1e-9);
            testCase.verifyEqual(fitted.XResidualSumSquares(end),sum(residual.^2,'all'),RelTol=1e-8);
            testCase.verifyLessThanOrEqual(max(diff(fitted.XResidualSumSquares)),1e-10);
            unitNorms=[vecnorm(fitted.Weights{1}),vecnorm(fitted.Weights{2})];
            testCase.verifyEqual(unitNorms,ones(1,4),AbsTol=1e-12);
        end
        function denseWorkMemoryIsGuardedBeforeModelAllocation(testCase)
            [X,Y]=rankOneFixture();
            template=patworks.multiway.NPLS(NumComponents=1,MaxBytes=64,SampleMode=3);
            testCase.verifyError(@()template.fit(X,Y),'patworks:multiway:MemoryLimit');
        end
    end
end
function [X,Y,Q,expected]=rankOneFixture()
    a=[1;2;-.5;3];b=[2;-.3;1;4;2];t=(1:18)'/4;
    pattern=a*b';offset=reshape(cos(1:20),4,5);
    X=pattern.*reshape(t,1,1,[])+offset;
    Y=[2*t+3,-.7*t+1];query=[1.3;5.1;-2];
    Q=pattern.*reshape(query,1,1,[])+offset;
    expected=[2*query+3,-.7*query+1];
end
function [X,Y,Q,expected]=twoComponentFixture()
    a=[1 0;0 1;0 0];b=[1 0;0 1;0 0;0 0];
    t=[(-9.5:9.5)',sin((1:20)'*pi/2)];
    query=[-3 .2;4 -.7;8 1.2];
    pattern1=a(:,1)*b(:,1)';pattern2=a(:,2)*b(:,2)';
    offset=reshape((1:12)/10,3,4);
    X=pattern1.*reshape(t(:,1),1,1,[])+pattern2.*reshape(t(:,2),1,1,[])+offset;
    Q=pattern1.*reshape(query(:,1),1,1,[])+pattern2.*reshape(query(:,2),1,1,[])+offset;
    coefficients=[2 -.4;.3 1.7];Y=t*coefficients+[7 -3];
    expected=query*coefficients+[7 -3];
end
