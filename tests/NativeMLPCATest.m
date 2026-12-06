classdef NativeMLPCATest < matlab.unittest.TestCase
    %NativeMLPCATest - Verify independent-error maximum-likelihood PCA
    properties (TestParameter)
        UncertaintyScale={1e-90,1e90}
    end
    methods (TestClassSetup)
        function project(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function unfittedAndMissingUncertaintyContractsAreExplicit(testCase)
            model=patworks.multiway.MLPCA(NumComponents=1,NJobs=1);
            testCase.verifyFalse(model.IsFitted);
            testCase.verifyEqual(model.NumResponses,0);
            testCase.verifyError(@()model.transform(ones(2,3),StandardDeviations=ones(2,3)), ...
                'patworks:estimator:NotFitted');
            testCase.verifyError(@()model.fit(reshape(1:12,4,3)), ...
                'patworks:multiway:Uncertainties');
        end
        function equalUncertaintiesMatchTheUncenteredSvdOptimum(testCase)
            [X,~]=fixture();[U,S,V]=svd(X,'econ');expected=U(:,1:2)*S(1:2,1:2)*V(:,1:2).';
            model=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=2*ones(size(X)));
            testCase.verifyEqual(model.reconstruct(),expected,AbsTol=2e-12);
            testCase.verifyEqual(model.Loadings*model.Loadings.',V(:,1:2)*V(:,1:2).',AbsTol=2e-12);
            testCase.verifyEqual(model.Objective,sum((X-expected).^2,'all')/4,AbsTol=2e-12);
            testCase.verifyEqual(model.NumIterations,0);
            testCase.verifyTrue(model.Converged);
            testCase.verifyEqual(model.TerminationReason,"uniform-uncertainty-SVD");
        end
        function heteroscedasticRankOneMatchesIndependentAngleOracle(testCase)
            [X,S]=twoVariableFixture();
            model=patworks.multiway.MLPCA(NumComponents=1,Tolerance=1e-12,NJobs=1).fit(X,StandardDeviations=S);
            optimum=profiledAngleOracle(X,S);
            testCase.verifyEqual(model.Objective,optimum,AbsTol=1e-8);
            testCase.verifyTrue(model.Converged);
            testCase.verifyGreaterThan(model.NumIterations,1);
            testCase.verifyLessThanOrEqual(max(diff(model.ObjectiveHistory)),1e-10);
        end
        function newRowsUseTheirOwnEntrywiseUncertainty(testCase)
            [X,S]=fixture();model=patworks.multiway.MLPCA(NumComponents=1,NJobs=1).fit(X,StandardDeviations=S);
            query=[1 -3 4 2 5];noise=[.1 4 .2 3 .5];v=model.Loadings;
            expected=sum(v.*query.'./noise.'.^2)/sum(v.^2./noise.'.^2);
            actual=model.transform(query,StandardDeviations=noise);
            testCase.verifyEqual(actual,expected,AbsTol=2e-11);
            testCase.verifyGreaterThan(abs(actual-query*v),1e-3);
            testCase.verifyEqual(model.inverseTransform(actual),expected*v.',AbsTol=2e-11);
        end
        function trainingScoresAndDiagnosticsMatchIndependentWeightedSolves(testCase)
            [X,S]=fixture();model=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=S);
            expected=denseWeightedProjection(X,S,model.Loadings);
            data=model.diagnostics(X,StandardDeviations=S);
            testCase.verifyEqual(model.TrainingScores,expected,AbsTol=2e-10);
            testCase.verifyEqual(data.Scores,expected,AbsTol=2e-10);
            testCase.verifyEqual(data.WeightedResiduals,sum(((X-data.Reconstruction)./S).^2,2),AbsTol=2e-10);
            testCase.verifyEqual(sum(data.WeightedResiduals),model.Objective,AbsTol=2e-9);
            testCase.verifyEqual(model.Loadings.'*model.Loadings,eye(2),AbsTol=2e-12);
            testCase.verifyEqual(model.NumFeaturesOut,2);
        end
        function globalUncertaintyUnitsPreserveTheFit(testCase,UncertaintyScale)
            [X,S]=fixture();base=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=S);
            changed=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=UncertaintyScale*S);
            testCase.verifyEqual(changed.reconstruct(),base.reconstruct(),AbsTol=2e-8);
            testCase.verifyEqual(changed.Objective*UncertaintyScale^2,base.Objective,RelTol=2e-7);
        end
        function consistentDataAndNoiseUnitsPreserveWeightedObjective(testCase)
            [X,S]=fixture();base=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=S);
            changed=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(1e70*X,StandardDeviations=1e70*S);
            testCase.verifyEqual(changed.reconstruct()/1e70,base.reconstruct(),AbsTol=2e-8);
            testCase.verifyEqual(changed.Objective,base.Objective,RelTol=2e-7);
        end
        function objectiveRetainsPhysicalUnitsAfterTinyNormalizedResidual(testCase)
            X=1e200*eye(2);S=[1 1e200;1e200 1e200];
            model=patworks.multiway.MLPCA(NumComponents=1,NJobs=1).fit(X,StandardDeviations=S);
            independent=sum(((X-model.reconstruct())./S).^2,'all');
            testCase.verifyEqual(independent,1,AbsTol=1e-12);
            testCase.verifyEqual(model.Objective,independent,AbsTol=1e-12);
            testCase.verifyEqual(model.LogObjective,0,AbsTol=1e-12);
        end
        function unrepresentablePhysicalScoresFailExplicitly(testCase)
            X=zeros(3,4);X(1,:)=1e308;
            model=patworks.multiway.MLPCA(NumComponents=1,NJobs=1);
            testCase.verifyError(@()model.fit(X,StandardDeviations=ones(size(X))), ...
                'patworks:multiway:MLPCARange');
        end
        function iterationLimitIsReportedWithoutFalseConvergence(testCase)
            [X,S]=twoVariableFixture();
            model=patworks.multiway.MLPCA(NumComponents=1,MaxIterations=1,Tolerance=1e-14,NJobs=1).fit(X,StandardDeviations=S);
            testCase.verifyFalse(model.Converged);
            testCase.verifyEqual(model.ExitFlag,1);
            testCase.verifyEqual(model.NumIterations,1);
            testCase.verifyEqual(model.TerminationReason,"maximum-iterations");
            testCase.verifyNumElements(model.ObjectiveHistory,2);
        end
        function calibratedProjectionIsIndependentOfQueryCohort(testCase)
            [X,S]=fixture();model=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=S);
            batch=model.transform(X,StandardDeviations=S);
            one=model.transform(X(4,:),StandardDeviations=S(4,:));
            changed=model.transform(X,StandardDeviations=(1:size(X,1)).'.*S);
            testCase.verifyEqual(one,batch(4,:),AbsTol=2e-11);
            testCase.verifyEqual(changed,batch,AbsTol=2e-10);
        end
        function projectionScalesEachRowIndependently(testCase)
            X=[1 0;2 0;3 0];
            model=patworks.multiway.MLPCA(NumComponents=1,NJobs=1).fit(X,StandardDeviations=ones(size(X)));
            separate=model.transform([1e-200 0],StandardDeviations=ones(1,2));
            batch=model.transform([1e-200 0;1e200 0],StandardDeviations=ones(2));
            testCase.verifyEqual(abs(separate),1e-200,RelTol=1e-12);
            testCase.verifyEqual(batch(1,:),separate,RelTol=1e-12);
            testCase.verifyEqual(abs(batch(2,:)),1e200,RelTol=1e-12);
        end
        function repeatedNoisePatternsUseEquivalentProjection(testCase)
            [X,~]=fixture();S=repmat([.2 1 .4 2 .5],size(X,1),1);
            model=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=S);
            [actual,details]=model.transform(X,StandardDeviations=S);
            expected=denseWeightedProjection(X,S,model.Loadings);
            testCase.verifyEqual(actual,expected,AbsTol=2e-10);
            testCase.verifyEqual(details.PatternCount,1);
            testCase.verifyEqual(details.QRFactorizations,1);
        end
        function persistenceKeepsTheCalibrationWeightedProjection(testCase)
            [X,S]=fixture();fitted=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=S);
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=fullfile(folder,'weighted.mat');save(file,'fitted');loaded=load(file,'fitted');
            testCase.verifyEqual(loaded.fitted.transform(X,StandardDeviations=S),fitted.transform(X,StandardDeviations=S));
            testCase.verifyEqual(loaded.fitted.ObjectiveHistory,fitted.ObjectiveHistory);
        end
        function fitAndProjectionLeaveTheGlobalRandomStreamUntouched(testCase)
            stream=RandStream.getGlobalStream();state=stream.State;[X,S]=fixture();
            [scores,model]=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fitTransform(X,StandardDeviations=S);
            model.transform(X,StandardDeviations=S);
            testCase.verifyEqual(scores,model.TrainingScores);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function objectiveHistoryNeverIncreases(testCase)
            [X,S]=fixture();
            model=patworks.multiway.MLPCA(NumComponents=2,Tolerance=1e-13,NJobs=1).fit(X,StandardDeviations=S);
            history=model.ObjectiveHistory;
            testCase.verifyNumElements(history,model.NumIterations+1);
            testCase.verifyTrue(all(diff(history)<=0));
            testCase.verifyEqual(model.LogObjectiveHistory,log(history),AbsTol=1e-10);
            testCase.verifyEqual(history(end),model.Objective,RelTol=1e-9);
            testCase.verifyEqual(model.LogObjective,log(model.Objective),AbsTol=1e-12);
        end
        function weightedFitImprovesOnTheSvdStart(testCase)
            [X,S]=fixture();[~,~,V]=svd(X,'econ');V=V(:,1:2);
            start=denseWeightedProjection(X,S,V)*V.';
            startObjective=sum(((X-start)./S).^2,'all');
            model=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=S);
            testCase.verifyLessThanOrEqual(model.Objective,startObjective*(1+1e-12));
            testCase.verifyLessThanOrEqual(model.ObjectiveHistory(1),startObjective*(1+1e-12));
        end
        function convergedLoadingsSolveTheWeightedColumnProblem(testCase)
            [X,S]=twoVariableFixture();
            model=patworks.multiway.MLPCA(NumComponents=1,Tolerance=1e-14,MaxIterations=20000,NJobs=1).fit(X,StandardDeviations=S);
            testCase.assertTrue(model.Converged);
            T=model.TrainingScores;
            columns=zeros(size(X,2),1);
            for column=1:size(X,2)
                w=1./S(:,column).^2;columns(column)=sum(w.*T.*X(:,column))/sum(w.*T.^2);
            end
            % Stationarity: the column sweep reproduces the loadings.
            testCase.verifyEqual(columns,model.Loadings,AbsTol=1e-5);
        end
        function newRowsNeedTheFittedFeatureCount(testCase)
            [X,S]=fixture();model=patworks.multiway.MLPCA(NumComponents=1,NJobs=1).fit(X,StandardDeviations=S);
            testCase.verifyError(@()model.transform(X(:,1:4),StandardDeviations=S(:,1:4)), ...
                'patworks:multiway:ShapeMismatch');
            testCase.verifyError(@()model.transform(X),'patworks:multiway:Uncertainties');
        end
        function uncertaintyAndRankFailuresAreRejected(testCase)
            [X,S]=fixture();model=patworks.multiway.MLPCA(NumComponents=2,NJobs=1);
            testCase.verifyError(@()model.fit(X,StandardDeviations=zeros(size(S))),'patworks:multiway:Uncertainties');
            testCase.verifyError(@()model.fit(X,StandardDeviations=S(1,:)),'patworks:multiway:Uncertainties');
            testCase.verifyError(@()model.fit(ones(size(X)),StandardDeviations=S),'patworks:multiway:MLPCARank');
            testCase.verifyError(@()patworks.multiway.MLPCA(NumComponents=5).fit(X,StandardDeviations=S),'patworks:multiway:Ranks');
        end
    end
    methods (Test,TestTags={'Parallel'})
        function independentWeightedSolvesMatchOnAnExistingPool(testCase)
            pool=availablePool(testCase);[X,S]=fixture();
            serial=patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit(X,StandardDeviations=S);
            parallel=patworks.multiway.MLPCA(NumComponents=2,NJobs=6).fit(X,StandardDeviations=S);
            [query,details]=parallel.transform(X,StandardDeviations=S);
            testCase.verifyEqual(parallel.reconstruct(),serial.reconstruct(),AbsTol=2e-9);
            testCase.verifyEqual(parallel.Objective,serial.Objective,AbsTol=2e-9);
            testCase.verifyEqual(query,serial.transform(X,StandardDeviations=S),AbsTol=2e-9);
            testCase.verifyEqual(details.Execution.Method,"parallel");
            testCase.verifySameHandle(gcp('nocreate'),pool);
        end
    end
end

function [X,S]=fixture()
    row=(1:14).';X=sin(row*(1:5)/13)+cos(row*(1:5)/7)+.01*cos(row.^2*(1:5));
    S=.4+.03*row+.1*(1:5);
end
function [X,S]=twoVariableFixture()
    X=[3 2;4 2;2 1;1 .2;-3 -1.9;-2 -1;.2 1;1.5 -.2];
    S=[.2 1;.3 2;.4 .3;.1 .7;.6 .2;.5 .3;2 .1;.5 1];
end
function scores=denseWeightedProjection(X,S,V)
    scores=zeros(size(X,1),size(V,2));
    for row=1:size(X,1)
        Q=diag(1./S(row,:).^2);scores(row,:)=((V.'*Q*V)\(V.'*Q*X(row,:).')).';
    end
end
function objective=profiledAngleOracle(X,S)
    angles=linspace(0,pi,50001);v=[cos(angles);sin(angles)];weights=1./S.^2;
    scores=((X.*weights)*v)./(weights*(v.^2));
    residualOne=X(:,1)-scores.*v(1,:);residualTwo=X(:,2)-scores.*v(2,:);
    objective=min(sum(residualOne.^2.*weights(:,1)+residualTwo.^2.*weights(:,2),1));
end
function pool=availablePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
    pool=gcp('nocreate');
    if isempty(pool)
        pool=parpool('Threads',patworks.internal.parallelWorkerLimit());testCase.addTeardown(@()delete(pool));
    end
end
