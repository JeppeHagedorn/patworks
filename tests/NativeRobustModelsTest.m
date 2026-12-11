classdef NativeRobustModelsTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function pcaFullCoverageMatchesIndependentClassicalSubspace(testCase)
            a=(0:63)'*2*pi/64;X=[2*cos(a),sin(a),.2*cos(2*a)]+[3 -5 2];
            fitted=fit(patworks.decomposition.RobustPCA(NumComponents=2,Alpha=1),X);
            [~,S,V]=svd(X-mean(X,1),'econ');P=V(:,1:2);
            testCase.verifyEqual(fitted.XLoadings*fitted.XLoadings',P*P',AbsTol=1e-10);
            testCase.verifyEqual(fitted.ExplainedVariance,diag(S(1:2,1:2)).^2/63,AbsTol=1e-10);
            testCase.verifyEqual(fitted.Mean,mean(X,1),AbsTol=1e-10);
        end
        function pcaResistsOrthogonalContamination(testCase)
            [Xclean,X,truth]=contaminatedPredictors();
            robust=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);
            [~,~,V]=svd(X-mean(X,1),'econ');
            robustError=norm(robust.XLoadings*robust.XLoadings'-truth*truth','fro');
            classicalError=norm(V(:,1:2)*V(:,1:2)'-truth*truth','fro');
            testCase.verifyLessThan(robustError,.25*classicalError);
            testCase.verifyLessThan(norm(robust.Mean-mean(Xclean,1)),1);
            testCase.verifyLessThanOrEqual(nnz(robust.InlierMask(81:end)),2);
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function pcaHighDimensionalGeometryAndPrediction(testCase)
            stream=RandStream('mt19937ar','Seed',testSupport.seed(111));
            X=randn(stream,48,3)*randn(stream,3,90)+.02*randn(stream,48,90);
            template=patworks.decomposition.RobustPCA(NumComponents=3,Seed=17);
            fitted=fit(template,X);future=10+randn(stream,4,90);
            T=transform(fitted,future);D=diagnostics(fitted,future);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fitted.XLoadings'*fitted.XLoadings,eye(3),AbsTol=1e-10);
            testCase.verifyEqual(T,(future-fitted.Mean)*fitted.XLoadings,AbsTol=1e-10);
            testCase.verifyEqual(reconstruct(fitted,future),inverseTransform(fitted,T),AbsTol=1e-10);
            testCase.verifyEqual(D.OrthogonalDistance,sqrt(sum((future-reconstruct(fitted,future)).^2,2)),AbsTol=1e-10);
            testCase.verifyEqual(D.ScoreDistance,sqrt(sum(T.^2./fitted.ExplainedVariance',2)),AbsTol=1e-10);
        end

        function pcaTranslationAndOrthogonalRotationAreEquivariant(testCase)
            [~,X]=contaminatedPredictors();
            stream=RandStream('mt19937ar','Seed',testSupport.seed(42));[R,~]=qr(randn(stream,8));shift=1:8;
            first=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);
            second=fit(patworks.decomposition.RobustPCA(NumComponents=2),X*R+shift);
            testCase.verifyEqual(second.XLoadings*second.XLoadings',R'*(first.XLoadings*first.XLoadings')*R,AbsTol=1e-8);
            testCase.verifyEqual(second.Mean,first.Mean*R+shift,AbsTol=1e-8);
        end
    end

    methods (Test)
        function fitsPreserveCallerRngAndCreateNoFiguresOrOutput(testCase)
            [~,X]=contaminatedPredictors(); %#ok<ASGLU>
            before=rng;figuresBefore=findall(groot,'Type','figure');
            output=evalc('fitted=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);');
            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(findall(groot,'Type','figure'),figuresBefore);
            testCase.verifyEmpty(strtrim(output));
            testCase.verifyEqual(fitted.Execution.Method,"serial");
        end
        function pcaRejectsConstantAndExcessiveComponents(testCase)
            testCase.verifyError(@() fit(patworks.decomposition.RobustPCA(),ones(20,4)), ...
                'patworks:robust:ZeroRank');
            testCase.verifyError(@() fit(patworks.decomposition.RobustPCA(NumComponents=3),[(1:20)' (1:20)'.^2]), ...
                'patworks:robust:TooManyComponents');
        end
        function pcaRejectsUnfittedAndFeatureMismatch(testCase)
            X=[(1:30)',sin((1:30)'),cos((1:30)')];
            fitted=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);
            testCase.verifyError(@() transform(patworks.decomposition.RobustPCA(),X),'patworks:estimator:NotFitted');
            testCase.verifyError(@() diagnostics(fitted,X(:,1:2)),'patworks:estimator:FeatureMismatch');
        end
        function pcaMetadataUsesComponentNames(testCase)
            a=(0:39)'*2*pi/40;X=[cos(a),sin(a),cos(2*a)];
            fitted=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);
            M=transformMetadata(fitted,struct('XAxis',1:3,'SampleID',(1:40)'));
            testCase.verifyFalse(isfield(M,'XAxis'));
            testCase.verifyEqual(M.FeatureNames,["robpca0","robpca1"]);
            testCase.verifyEqual(M.SampleID,(1:40)');
        end
        function plsFullCoverageMatchesIndependentLeastSquares(testCase)
            a=(0:63)'*2*pi/64;X=[2*cos(a),sin(a)]+[3 -5];Y=4+X*[2;-3]+.2*cos(2*a);
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            independent=[X ones(64,1)]\Y;
            testCase.verifyEqual(fitted.Coef,independent(1:2)',AbsTol=1e-10);
            testCase.verifyEqual(fitted.Intercept,independent(3),AbsTol=1e-10);
            testCase.verifyEqual(predict(fitted,X),[X ones(64,1)]*independent,AbsTol=1e-10);
        end
        function plsSupportsMultipleResponsesAndCalibrationTransforms(testCase)
            a=(0:79)'*2*pi/80;X=[2*cos(a),sin(a)]+[3 -5];
            Y=X*[2 -1;-3 4]+[7 -2]+[.1*cos(2*a),.2*sin(2*a)];
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            future=[2 4;-3 1;8 -6];reference=[X ones(80,1)]\Y;
            T=transform(fitted,future);
            testCase.verifyEqual(predict(fitted,future),[future ones(3,1)]*reference,AbsTol=1e-10);
            testCase.verifyEqual(T,(future-fitted.XMean)*fitted.XRotations,AbsTol=1e-11);
            testCase.verifyEqual(reconstruct(fitted,future),T*fitted.XLoadings'+fitted.XMean,AbsTol=1e-11);
            testCase.verifySize(diagnostics(fitted,future,[future ones(3,1)]*reference).ResponseResiduals,[3 2]);
        end
        function plsResistsBadLeverageAndResponseContamination(testCase)
            [X,Y,Xtest,Ytest]=contaminatedRegression();
            robust=fit(patworks.regression.RobustPLS(NumComponents=2,NumTrials=100),X,Y);
            classical=[X ones(size(X,1),1)]\Y;
            robustError=norm(predict(robust,Xtest)-Ytest);
            classicalError=norm([Xtest ones(size(Xtest,1),1)]*classical-Ytest);
            testCase.verifyLessThan(robustError,.25*classicalError);
            testCase.verifyLessThanOrEqual(nnz(robust.TrainingWeights(81:end)),2);
        end
        function plsDiagnosticsUseCalibrationResidualCovariance(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a)];Y=2+X*[3;-1]+.15*cos(2*a);
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            D=diagnostics(fitted,X,Y);
            testCase.verifyEqual(D.ResponseResiduals,Y-predict(fitted,X),AbsTol=1e-12);
            testCase.verifyEqual(D.ResponseDistance,abs(D.ResponseResiduals)/sqrt(fitted.ResidualCovariance),AbsTol=1e-10);
            testCase.verifyEqual(score(fitted,X,Y),patworks.metrics.r2(Y,predict(fitted,X)),AbsTol=1e-12);
        end
        function plsResidualCovarianceCountsTheFittedCoefficients(testCase)
            % Alpha=1 is least squares of Y on [1 T]: the residual
            % variance divides by n - A - 1. Up to 0.20 it divided by n - 1.
            a=(0:19)'*2*pi/20;X=[cos(a),sin(a),cos(2*a)+.1*sin(3*a)];
            Y=1+X*[2;-1;.5]+.2*sin(5*a+1);
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            residual=Y-predict(fitted,X);
            testCase.verifyEqual(fitted.ResidualCovariance,sum(residual.^2)/(20-2-1),RelTol=1e-10);
        end
        function plsResponseLimitHoldsItsLevelOnCleanData(testCase)
            % Clean Gaussian data: about 1 - Confidence = 2.5% of the
            % samples exceed the response cutoff. Without the 0.975
            % trimming consistency factor about 3.9% did.
            stream=RandStream('mt19937ar','Seed',2027);
            n=3000;X=randn(stream,n,4);Y=X*[1;-.5;.3;0]+randn(stream,n,1);
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,NumTrials=50,Seed=1),X,Y);
            D=diagnostics(fitted,X,Y);
            rate=mean(D.ResponseDistance>fitted.ResponseCutoff);
            testCase.verifyGreaterThan(rate,.016);
            testCase.verifyLessThan(rate,.034);
        end
        function plsMissingResponsesAndRankReject(testCase)
            X=[(1:30)',sin((1:30)'),cos((1:30)')];
            testCase.verifyError(@() fit(patworks.regression.RobustPLS(),X),'patworks:regression:MissingResponses');
            testCase.verifyError(@() fit(patworks.regression.RobustPLS(NumComponents=4),X,X(:,1)), ...
                'patworks:robust:TooManyComponents');
        end
        function exactFitResidualsHaveZeroDistanceAndNovelErrorsInfinite(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a)];Y=2+X*[3;-1];
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            exact=diagnostics(fitted,X,Y);novel=diagnostics(fitted,X,Y+.1);
            testCase.verifyEqual(predict(fitted,X),Y,AbsTol=1e-11);
            testCase.verifyEqual(exact.ResponseDistance,zeros(64,1));
            testCase.verifyEqual(novel.ResponseDistance,Inf(64,1));
        end
        function exhaustedPredictiveCovarianceReturnsTheValidShorterFit(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a)];Y=2+X*[3;-1];
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            testCase.verifyEqual(fitted.NumComponents,2);
            testCase.verifyEqual(fitted.NumComponentsFitted,1);
            testCase.verifyEqual(fitted.TerminationReason,"predictive-covariance-exhausted");
            testCase.verifyEqual(predict(fitted,X),Y,AbsTol=1e-11);
            testCase.verifySize(transform(fitted,X),[64 1]);
        end
        function pcaOutlierFlagsAreIndependentOfCompanionRows(testCase)
            t=(-20:20)';X=[t 2*t];
            fitted=fit(patworks.decomposition.RobustPCA(NumComponents=1),X);
            single=diagnostics(fitted,[1 2.001]);batch=diagnostics(fitted,[1 2.001;1e20 2e20]);
            testCase.verifyFalse(single.InlierMask);
            testCase.verifyEqual(batch.InlierMask(1),single.InlierMask);
            testCase.verifyEqual(batch.OrthogonalDistance(1),single.OrthogonalDistance,AbsTol=1e-12);
        end
        function singularResponseDistanceIsIndependentOfCompanionRows(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a)];Y=2+X*[3;-1];
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            query=[1 0;1e20 0];observed=predict(fitted,query)+[.001;0];
            single=diagnostics(fitted,query(1,:),observed(1,:));batch=diagnostics(fitted,query,observed);
            testCase.verifyEqual(single.ResponseDistance,Inf);
            testCase.verifyEqual(batch.ResponseDistance(1),single.ResponseDistance);
            testCase.verifyEqual(batch.InlierMask(1),single.InlierMask);
        end
        function reproducibleSeedAndFreshRefit(testCase)
            [~,X]=contaminatedPredictors();template=patworks.decomposition.RobustPCA(NumComponents=2,Seed=23);
            first=fit(template,X);second=fit(template,X);refitted=fit(first,X+4);
            testCase.verifyEqual(first.XLoadings,second.XLoadings);
            testCase.verifyEqual(first.Mean,second.Mean);
            testCase.verifyEqual(refitted.Mean,first.Mean+4,AbsTol=1e-10);
            testCase.verifyEqual(first.Mean,second.Mean);
        end
        function projectionWorksInsideNativePipeline(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a),.1*cos(2*a)];Y=X*[2;-3;0];
            template=patworks.Pipeline({patworks.decomposition.RobustPCA(NumComponents=2,Alpha=1),patworks.regression.MLR()});
            fitted=fit(template,X,Y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(predict(fitted,X),Y,AbsTol=1e-10);
        end
        function crossValidationRefitsIndependentTrainingRows(testCase)
            a=(0:59)'*2*pi/60;X=[cos(a),sin(a)];Y=2+X*[3;-1]+.1*cos(2*a);
            template=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.RobustPLS(NumComponents=2,Alpha=1,NumTrials=20)});
            result=patworks.modelSelection.crossValidate(template,X,Y,FoldIDs=repmat((1:3)',20,1), ...
                NJobs=1,ReturnModels=true,ReturnIndices=true,Scoring="rmse");
            independent=fit(template,X(result.TrainIndices{1},:),Y(result.TrainIndices{1},:));
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(result.SplitPredictions{1},predict(independent,X(result.TestIndices{1},:)),AbsTol=1e-10);
            testCase.verifySize(result.OutOfFoldPredictions,[60 1]);
        end
    end
    methods (Test,TestTags={'Parallel','PCT'})
        function parforFoldsMatchSerialRobustFitsWithoutWarnings(testCase)
            requirePool(testCase);
            a=(0:59)'*2*pi/60;X=[cos(a),sin(a)];Y=2+X*[3;-1]+.1*cos(2*a);
            template=patworks.regression.RobustPLS(NumComponents=2,Alpha=1,NumTrials=20);
            folds=repmat((1:3)',20,1);
            serial=patworks.modelSelection.crossValidate(template,X,Y,FoldIDs=folds,NJobs=1);
            before=rng;
            parallel=testCase.verifyWarningFree(@()patworks.modelSelection.crossValidate( ...
                template,X,Y,FoldIDs=folds,NJobs=6,ReturnModels=true));
            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(parallel.OutOfFoldPredictions,serial.OutOfFoldPredictions,AbsTol=1e-10);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifyEqual(parallel.FittedModels{1}.Execution.Method,"serial");
        end
    end
end

function [clean,X,truth]=contaminatedPredictors()
    stream=RandStream('mt19937ar','Seed',123);
    [Q,~]=qr(randn(stream,8));truth=Q(:,1:2);
    clean=randn(stream,80,2)*diag([3 1.5])*truth'+.015*randn(stream,80,8);
    X=[clean;randn(stream,14,2)*truth'+35*Q(:,3)'+.02*randn(stream,14,8)];
end

function [X,Y,Xtest,Ytest]=contaminatedRegression()
    stream=RandStream('mt19937ar','Seed',92);
    Xclean=randn(stream,80,2);Yclean=2+Xclean*[3;-2]+.03*randn(stream,80,1);
    Xbad=8+randn(stream,14,2);Ybad=-100+2*randn(stream,14,1);
    X=[Xclean;Xbad];Y=[Yclean;Ybad];Xtest=randn(stream,30,2);Ytest=2+Xtest*[3;-2];
end

function requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
    pool=gcp('nocreate');
    if isempty(pool),pool=parpool('Threads',patworks.internal.parallelWorkerLimit());testCase.addTeardown(@()delete(pool));end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2);
end
