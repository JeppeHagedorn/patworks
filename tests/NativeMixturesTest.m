classdef NativeMixturesTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function clsLeastSquaresMatchesIndependentPseudoinverse(testCase)
            S=[1 2 0 1;0 1 3 1]; X=[2 -1;1 3;0 2]*S;
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="ls",NJobs=1),X);
            testCase.verifyEqual(predict(model,X),X*pinv(S),AbsTol=1e-11);
            testCase.verifyEqual(reconstruct(model,X),X,AbsTol=1e-11);
        end
        function clsSpectrumAndConcentrationConstraintsAreSeparate(testCase)
            C=[1 0;0 1;1 1;2 1]; S=[1 -2 3;2 1 -1]; X=C*S;
            spectral=fit(patworks.regression.CLS(Algorithm="snnls",NJobs=1),X,C);
            concentration=fit(patworks.regression.CLS(Algorithm="cnnls",NJobs=1),X,C);
            testCase.verifyGreaterThanOrEqual(min(spectral.Spectra,[],'all'),0);
            testCase.verifyEqual(concentration.Spectra,S,AbsTol=1e-11);
            testCase.verifyGreaterThanOrEqual(min(predict(concentration,-X),[],'all'),-1e-12);
        end
        function nnlsSatisfiesKktConditionsForCorrelatedBasis(testCase)
            S=[1 0 1 2;1 1 2 1;0 1 1 1]; X=[-1 2 0 3;2 -1 3 1;1 1 -2 0];
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="cnnls",NJobs=1),X);
            C=predict(model,X); gradient=(C*S-X)*S.';
            testCase.verifyGreaterThanOrEqual(min(C,[],'all'),-1e-12);
            testCase.verifyGreaterThanOrEqual(min(gradient,[],'all'),-1e-10);
            testCase.verifyLessThan(max(abs(C.*gradient),[],'all'),1e-10);
            testCase.verifyEqual(C,exhaustiveNnls(S,X),AbsTol=1e-10);
        end
        function nnlsIsInvariantToSmallSpectralUnits(testCase)
            S=1e-12*[1 .1 .5;.2 1 .3];C=[1 2;3 4];X=C*S;
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="cnnls",NJobs=1),X);
            testCase.verifyEqual(predict(model,X),C,AbsTol=1e-10);
        end
        function nnlsIsInvariantToLargeSpectralUnits(testCase)
            S=1e12*[1 .1 .5;.2 1 .3];C=[1 2;3 4];X=C*S;
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="cnnls",NJobs=1),X);
            testCase.verifyEqual(predict(model,X),C,AbsTol=1e-10);
        end
        function nnlsSmallConcentrationsAreNotDroppedByAbsoluteTolerance(testCase)
            S=[1 .1 .5;.2 1 .3];C=1e-12*[1 2;3 4];X=C*S;
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="cnnls",NJobs=1),X);
            testCase.verifyEqual(predict(model,X),C,AbsTol=1e-22);
        end
        function nnlsFastFeasibleColumnsAndActiveFallbackMatchOracle(testCase)
            S=[1 .1 .5;.2 1 .3];X=[1 2;3 4;-1 2;2 -1]*S;
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="cnnls",NJobs=1),X);
            actual=predict(model,X);
            testCase.verifyEqual(actual,exhaustiveNnls(S,X),AbsTol=1e-10);
            testCase.verifyGreaterThanOrEqual(min(actual,[],'all'),0);
        end
        function singleComponentNnlsHandlesNegativeAndZeroObservations(testCase)
            S=[1 2 3 4];X=[-S;zeros(1,4);2*S];
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="cnnls",NJobs=1),X);
            testCase.verifyEqual(predict(model,X),[0;0;2],AbsTol=1e-12);
        end
        function singleComponentNnlsSupportsMultipleSpectralChannels(testCase)
            C=[0;1;2;3];X=C*[1 2 3];
            model=fit(patworks.regression.CLS(Algorithm="nnls",NJobs=1),X,C);
            testCase.verifyEqual(model.Spectra,[1 2 3],AbsTol=1e-12);
            testCase.verifyEqual(predict(model,[-1 -2 -3]),0,AbsTol=1e-12);
        end
        function bothConstraintsAreHonoured(testCase)
            C=[1 0;0 1;1 1;2 1]; X=C*[1 -2 3;2 1 -1];
            model=fit(patworks.regression.CLS(Algorithm="nnls",NJobs=1),X,C);
            testCase.verifyGreaterThanOrEqual(min(model.Spectra,[],'all'),0);
            testCase.verifyGreaterThanOrEqual(min(predict(model,X),[],'all'),-1e-12);
        end
        function suppliedSpectraStayFixedAndTemplateIsValue(testCase)
            S=[1 0 1;0 1 1]; template=patworks.regression.CLS(PureSpectra=S,Algorithm="cnnls",NJobs=1);
            model=fit(template,[2 3]*S);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(model.Spectra,S);
            testCase.verifyEqual(predict(model,[4 5]*S),[4 5],AbsTol=1e-11);
        end
        function constrainedSuppliedNegativeSpectraReject(testCase)
            template=patworks.regression.CLS(PureSpectra=[1 -1;0 1],Algorithm="snnls");
            testCase.verifyError(@() fit(template,ones(3,2)), ...
                'patworks:regression:NegativeFixedSpectra');
        end
        function stepwiseSelectsOnlyNecessaryLibraryTargets(testCase)
            S=eye(5); X=[0 2 0 0 0;0 0 0 3 0];
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="stepwise",NJobs=1),X);
            details=diagnostics(model,X);
            testCase.verifyEqual(details.Concentrations,X,AbsTol=1e-12);
            testCase.verifyEqual(details.SelectedComponents,logical(X));
        end
        function stepwiseNonnegativeRejectsNegativeContributions(testCase)
            S=eye(5); X=[-2 3 0 0 0];
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="stepwisennls",NJobs=1),X);
            testCase.verifyEqual(predict(model,X),[0 3 0 0 0],AbsTol=1e-12);
        end
        function stepwiseIsInvariantToSpectralUnitScale(testCase)
            S=1e-12*eye(5);C=[0 2 0 0 0;0 0 0 3 0];X=C*S;
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="stepwise",NJobs=1),X);
            testCase.verifyEqual(predict(model,X),C,AbsTol=1e-11);
        end
        function stepwiseNnlsRetainsSmallConcentrationAmounts(testCase)
            S=eye(5);C=1e-12*[0 2 0 0 0;0 0 0 3 0];X=C*S;
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="stepwisennls",NJobs=1),X);
            testCase.verifyEqual(predict(model,X),C,AbsTol=1e-23);
        end
        function mcrPartialEqualityConvergenceIsInvariantToSpectralUnits(testCase)
            S=[1 .2 2 1;.1 1 1 2];C=[1 0;0 1;1 1;2 1;1 3];X=C*S;
            known=S;known(:,3:4)=NaN;initial=S;initial(:,3:4)=.6*initial(:,3:4);
            base=fit(patworks.decomposition.MCR(NumComponents=2,InitialSpectra=initial, ...
                KnownSpectra=known,MaxIterations=200,Tolerance=1e-12,NJobs=1),X);
            small=fit(patworks.decomposition.MCR(NumComponents=2,InitialSpectra=initial*1e-12, ...
                KnownSpectra=known*1e-12,MaxIterations=200,Tolerance=1e-12,NJobs=1),X*1e-12);
            testCase.verifyGreaterThan(small.NumIterations,2);
            testCase.verifyEqual(small.Spectra/1e-12,base.Spectra,AbsTol=1e-6);
            testCase.verifyEqual(predict(small,[3 4]*S*1e-12),predict(base,[3 4]*S),AbsTol=1e-6);
        end
        function mcrKnownSpectraRecoverIndependentMixtures(testCase)
            S=[1 0 2 1;0 1 1 2]; C=[1 0;0 1;1 1;2 1;1 3];
            model=fit(patworks.decomposition.MCR(NumComponents=2, ...
                InitialSpectra=S,KnownSpectra=S,NJobs=1),C*S);
            testCase.verifyEqual(model.Spectra,S);
            testCase.verifyEqual(predict(model,[3 4]*S),[3 4],AbsTol=1e-10);
            testCase.verifyLessThanOrEqual(max(diff(model.ObjectiveHistory)),1e-10);
        end
        function mcrPartialSpectralEqualitiesAreExact(testCase)
            S=[1 .1 2 1;.2 1 1 2]; C=[1 0;0 1;1 1;2 1;1 3];
            known=nan(size(S));known(:,[1 4])=S(:,[1 4]);
            model=fit(patworks.decomposition.MCR(NumComponents=2, ...
                InitialSpectra=S,KnownSpectra=known,NJobs=1),C*S);
            testCase.verifyEqual(model.Spectra(:,[1 4]),S(:,[1 4]));
            testCase.verifyLessThan(max(model.diagnostics(C*S).QResiduals),1e-16);
        end
        function mcrClosureIsEnforcedDuringConcentrationFit(testCase)
            S=[1 0 2 1;0 1 1 2]; C=[1 0;0 1;.2 .8;.6 .4;.5 .5];
            model=fit(patworks.decomposition.MCR(NumComponents=2,InitialSpectra=S, ...
                KnownSpectra=S,Closure=true,NJobs=1),C*S);
            actual=predict(model,[.3 .7]*S);
            testCase.verifyEqual(sum(actual,2),1,AbsTol=1e-12);
            testCase.verifyEqual(actual,[.3 .7],AbsTol=1e-10);
        end
        function oneComponentMcrClosureRemainsExact(testCase)
            S=[1 2 3];X=repmat(S,4,1);
            model=fit(patworks.decomposition.MCR(NumComponents=1,InitialSpectra=S, ...
                KnownSpectra=S,Closure=true,NJobs=1),X);
            testCase.verifyEqual(predict(model,2*S),1,AbsTol=1e-12);
        end
        function mcrClosureHandlesZeroObservationWithoutZeroDualTolerance(testCase)
            S=[1 .2 2 1;.1 1 1 2];C=[1 0;0 1;.2 .8;.6 .4;.5 .5];
            model=fit(patworks.decomposition.MCR(NumComponents=2,InitialSpectra=S, ...
                KnownSpectra=S,Closure=true,NJobs=1),C*S);
            difference=S(1,:)-S(2,:);
            coefficient=max(0,min(1,-S(2,:)*difference.'/sum(difference.^2)));
            actual=predict(model,zeros(1,4));
            testCase.verifyEqual(actual,[coefficient 1-coefficient],AbsTol=1e-11);
            testCase.verifyEqual(sum(actual,2),1,AbsTol=1e-12);
        end
        function mcrNoClosurePreservesNonunitTotal(testCase)
            S=[1 0 2 1;0 1 1 2]; C=[1 0;0 1;1 1;2 1;1 3];
            model=fit(patworks.decomposition.MCR(NumComponents=2,InitialSpectra=S, ...
                KnownSpectra=S,Closure=false,NJobs=1),C*S);
            testCase.verifyEqual(predict(model,[3 4]*S),[3 4],AbsTol=1e-10);
        end
        function mcrRandomStartsPreserveCallerRandomStream(testCase)
            X=[1 2 1 3;2 1 2 2;3 2 1 1;1 3 2 1;2 2 3 1]; before=rng;
            first=fit(patworks.decomposition.MCR(NumComponents=2,NumStarts=2, ...
                MaxIterations=12,Seed=17,NJobs=1),X);
            second=fit(patworks.decomposition.MCR(NumComponents=2,NumStarts=2, ...
                MaxIterations=12,Seed=17,NJobs=1),X);
            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(first.Spectra,second.Spectra);
            testCase.verifyLessThanOrEqual(max(diff(first.ObjectiveHistory)),1e-10);
        end
        function mcrSelectiveNonnegativityAllowsSignedComponent(testCase)
            S=[1 0 2 1;0 1 1 2]; C=[1 -2;0 1;1 -1;2 1;1 3];
            model=fit(patworks.decomposition.MCR(NumComponents=2,InitialSpectra=S, ...
                KnownSpectra=S,ConcentrationNonnegative=[true false],NJobs=1),C*S);
            testCase.verifyEqual(predict(model,C*S),C,AbsTol=1e-10);
        end
        function mlrMatchesIndependentInterceptLeastSquares(testCase)
            X=[(1:7).' sin((1:7).')]; Y=[ones(7,1) X]*[2 -1;3 4;-2 .5];
            model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            expected=[ones(7,1) X]*([ones(7,1) X]\Y);
            testCase.verifyEqual(predict(model,X),expected,AbsTol=1e-11);
            testCase.verifyEqual(model.score(X,Y),1,AbsTol=1e-12);
        end
        function mlrRankDeficiencyHasMinimumNormCenteredSolution(testCase)
            X=[(1:7).' 2*(1:7).']; Y=3+(1:7).';
            model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            expected=pinv(X-mean(X,1))*(Y-mean(Y,1));
            testCase.verifyEqual(model.Coef.',expected,AbsTol=1e-12);
            testCase.verifyEqual(predict(model,X),Y,AbsTol=1e-11);
        end
        function pcrAllComponentsAgreeWithMlr(testCase)
            X=[(1:9).' sin((1:9).') cos((1:9).')]; Y=[ones(9,1) X]*[2;3;-2;.5];
            pcr=fit(patworks.regression.PCR(NumComponents=3,NJobs=1),X,Y);
            mlr=fit(patworks.regression.MLR(NJobs=1),X,Y);
            testCase.verifyEqual(predict(pcr,X),predict(mlr,X),AbsTol=1e-11);
        end
        function pcrUsesOnlyTrainingCenterAndDirections(testCase)
            X=[(1:9).' sin((1:9).') cos((1:9).')]; Y=1+X*[3;-2;.5];
            model=fit(patworks.regression.PCR(NumComponents=1,Scale=false,NJobs=1),X,Y);
            [~,~,V]=svd(X-mean(X,1),'econ'); T=(X-mean(X,1))*V(:,1);
            future=X(1:2,:)+4; expected=mean(Y,1)+(future-mean(X,1))*V(:,1)*(T\(Y-mean(Y,1)));
            testCase.verifyEqual(predict(model,future),expected,AbsTol=1e-11);
            testCase.verifyEqual(model.XMean,mean(X,1));
        end
        function pipelineFitsNativeMlrWithMetadata(testCase)
            X=[(1:7).' sin((1:7).')]; Y=2+X*[3;-2];
            fitted=fit(patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.MLR(NJobs=1)}),X,Y);
            testCase.verifyEqual(predict(fitted,X),Y,AbsTol=1e-11);
        end
        function clsComponentMaskLeavesSelectedInterferentSigned(testCase)
            S=[1 0 2 1;0 1 1 2]; C=[1 -2;0 1;1 -1;2 1;1 3];
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="cnnls", ...
                NonnegativeComponents=[true false],NJobs=1),C*S);
            testCase.verifyEqual(predict(model,C*S),C,AbsTol=1e-10);
        end
        function clsAndMcrResidualDiagnosticsAreExact(testCase)
            S=[1 0 2 1;0 1 1 2]; X=[1 2]*S+[.1 -.1 .2 -.2];
            model=fit(patworks.regression.CLS(PureSpectra=S,Algorithm="ls",NJobs=1),X);
            data=diagnostics(model,X);
            testCase.verifyEqual(data.Reconstruction+data.Residuals,X,AbsTol=1e-14);
            testCase.verifyEqual(data.QResiduals,sum(data.Residuals.^2,2));
        end
        function mcrNonorthogonalClosureMatchesIndependentTwoComponentFit(testCase)
            S=[1 .2 2 1;.1 1 1 2]; C=[1 0;0 1;.2 .8;.6 .4;.5 .5];
            model=fit(patworks.decomposition.MCR(NumComponents=2,InitialSpectra=S, ...
                KnownSpectra=S,Closure=true,NJobs=1),C*S);
            X=[.3 .7]*S+[.05 -.07 .03 .02];difference=S(1,:)-S(2,:);
            coefficient=max(0,min(1,(X-S(2,:))*difference.'/sum(difference.^2)));
            testCase.verifyEqual(predict(model,X),[coefficient 1-coefficient],AbsTol=1e-11);
        end
        function mlrValueTemplateAndFutureRowsStayIndependent(testCase)
            X=[(1:7).' sin((1:7).')]; Y=2+X*[3;-2];
            template=patworks.regression.MLR(Scale=true,NJobs=1);model=fit(template,X,Y);
            future=[8 100];
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(predict(model,future),2+future*[3;-2],AbsTol=1e-11);
            testCase.verifyEqual(model.XMean,mean(X,1));
        end
        function mlrCentersNewRowsUsingTrainingMeanAtLargeOffsets(testCase)
            t=(1:9).';X=[1e12+t sin(t)];Y=3+2*t-.5*sin(t);
            model=fit(patworks.regression.MLR(Scale=true,NJobs=1),X,Y);
            future=[1e12+10.5 sin(10.5);1e12+12.25 sin(12.25)];
            expected=3+2*[10.5;12.25]-.5*sin([10.5;12.25]);
            testCase.verifyEqual(predict(model,future),expected,AbsTol=1e-10);
        end
        function pcrCentersNewRowsUsingTrainingMeanAtLargeOffsets(testCase)
            t=(1:9).';X=[1e12+t sin(t)];Y=3+2*t-.5*sin(t);
            model=fit(patworks.regression.PCR(NumComponents=2,Scale=true,NJobs=1),X,Y);
            future=[1e12+10.5 sin(10.5);1e12+12.25 sin(12.25)];
            expected=3+2*[10.5;12.25]-.5*sin([10.5;12.25]);
            testCase.verifyEqual(predict(model,future),expected,AbsTol=1e-10);
        end
        function predictorFeatureMismatchRejects(testCase)
            X=[(1:7).' sin((1:7).')];Y=2+X*[3;-2];
            model=fit(patworks.regression.MLR(),X,Y);
            testCase.verifyError(@() predict(model,ones(2,3)),'patworks:estimator:FeatureMismatch');
        end
        function nativeModelsRejectUnfittedPrediction(testCase)
            testCase.verifyError(@() predict(patworks.regression.CLS(),ones(2,3)), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() predict(patworks.decomposition.MCR(),ones(2,3)), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() predict(patworks.regression.MLR(),ones(2,3)), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() predict(patworks.regression.PCR(),ones(2,3)), 'patworks:estimator:NotFitted');
        end
    end
    methods (Test,TestTags={'Parallel','PCT'})
        function nnlsCoefficientParforChunksMatchSerial(testCase)
            pool=requirePool(testCase);
            S=[1 .2 2 1 .5 0;.1 1 1 2 .2 .5]; C=[1 0;0 1;1 1;2 1;1 3];X=C*S;
            serial=fit(patworks.regression.CLS(PureSpectra=S,NJobs=1),X);
            parallel=fit(patworks.regression.CLS(PureSpectra=S,NJobs=6),X);
            [a,details]=predict(parallel,X+.01);b=predict(serial,X+.01);
            testCase.verifyEqual(a,b,AbsTol=1e-11);
            testCase.verifyEqual(parallel.Execution.Concentrations.Method,"parallel");
            testCase.verifyEqual(details.Execution.Backend,"parfor");
            testCase.verifyEqual(gcp('nocreate'),pool);
        end
        function mcrMultistartParforMatchesSerialAndSuppressesInnerWork(testCase)
            requirePool(testCase);
            S=[1 .2 2 1 .5 0;.1 1 1 2 .2 .5]; C=[1 0;0 1;1 1;2 1;1 3];X=C*S;
            serial=fit(patworks.decomposition.MCR(NumComponents=2,KnownSpectra=S, ...
                NumStarts=3,Seed=17,NJobs=1),X);
            parallel=fit(patworks.decomposition.MCR(NumComponents=2,KnownSpectra=S, ...
                NumStarts=3,Seed=17,NJobs=6),X);
            testCase.verifyEqual(parallel.Spectra,serial.Spectra,AbsTol=1e-12);
            testCase.verifyEqual(parallel.StartObjectives,serial.StartObjectives,AbsTol=1e-12);
            testCase.verifyEqual(parallel.SelectedStart,serial.SelectedStart);
            testCase.verifyEqual(predict(parallel,[2 4]*S),predict(serial,[2 4]*S),AbsTol=1e-11);
            testCase.verifyEqual(parallel.Execution.Starts.Backend,"parfor");
            testCase.verifyEqual(parallel.Execution.Concentrations.Method,"serial");
        end
        function clsInvokedInsideWorkersDoesNotNestParallelWork(testCase)
            requirePool(testCase);
            execution=patworks.internal.parallelPlan(2,NJobs=6,TaskName="native mixture outer tasks");
            records=patworks.internal.executeTasks(@nestedMixture,execution);
            testCase.verifyEqual(records{1}.Method,"serial");
            testCase.verifyEqual(records{2}.Method,"serial");
            testCase.verifyEqual(records{1}.Reason,"inside-worker");
        end
    end
end
function execution=nestedMixture(~)
    S=[1 .2 2 1;.1 1 1 2];C=[1 0;0 1;1 1;2 1;1 3];
    model=fit(patworks.regression.CLS(PureSpectra=S,NJobs=6),C*S);
    execution=model.Execution.Concentrations;
end
function pool=requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'), ...
        'Parallel Computing Toolbox is needed for native parfor checks.');
    pool=gcp('nocreate');
    if isempty(pool)
        pool=parpool('Threads',patworks.internal.parallelWorkerLimit());testCase.addTeardown(@() delete(pool));
    end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2);
end
function C=exhaustiveNnls(S,X)
    k=size(S,1); C=zeros(size(X,1),k);
    for row=1:size(X,1)
        best=norm(X(row,:))^2;
        for bits=1:2^k-1
            chosen=logical(bitget(bits,1:k)); value=pinv(S(chosen,:).')*X(row,:).';
            residual=norm(X(row,:).'-S(chosen,:).'*value)^2;
            if all(value>=0) && residual<best
                best=residual;C(row,:)=0;C(row,chosen)=value;
            end
        end
    end
end
