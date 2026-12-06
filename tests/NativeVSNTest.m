classdef NativeVSNTest < matlab.unittest.TestCase
    %NativeVSNTest - Verify native VSN consensus and normalization with calibrated weights
    properties (TestParameter)
        effectParameters=struct('multiplicative',1,'constant',2,'linear',3,'quadratic',4);
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function constructorKeepsUnfittedValueSettings(testCase)
            original=patworks.preprocessing.VSN(NumParameters=3,ResidualTolerance=.05,NumCouples=8,NumIterations=20,Seed=7,NJobs=1);
            testCase.verifyFalse(original.IsFitted);
            testCase.verifyEqual(original.NumParameters,3);
            testCase.verifyEmpty(original.Weights);
            testCase.verifyError(@()original.transform(ones(2,12)),'patworks:estimator:NotFitted');
        end
        function exactEffectFamiliesHaveUnitWeightsAndIndependentCorrection(testCase,effectParameters)
            [X,future]=effectData(effectParameters);
            model=patworks.preprocessing.VSN(NumParameters=effectParameters, ...
                ResidualTolerance=1e-7,NumCouples=6,NumIterations=24,Seed=9,NJobs=1);
            fitted=model.fit(X);
            expected=weightedOracle(future,ones(1,size(X,2)),effectParameters);
            testCase.verifyEqual(fitted.Weights,ones(1,size(X,2)),AbsTol=1e-14);
            testCase.verifyEqual(fitted.transform(future),expected,AbsTol=2e-10,RelTol=2e-10);
            testCase.verifyFalse(model.IsFitted);
        end
        function bestConsensusMatchesAnExhaustiveIndependentPairOracle(testCase)
            [X,~]=contrastData();
            expected=exhaustivePairMask(X(1,:),X(2,:),2,1e-8);
            fitted=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-8, ...
                NumCouples=6,NumIterations=80,Seed=2,NJobs=1).fit(X);
            testCase.verifyEqual(expected,[true true true true false false]);
            testCase.verifyEqual(fitted.InlierProbability,double(expected));
            testCase.verifyEqual(fitted.Weights,double(expected).^2);
        end
        function nonuniformWeightsMatchExplicitDenseWeightedFormula(testCase)
            [X,future]=contrastData();
            fitted=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-8, ...
                NumCouples=6,NumIterations=80,Seed=2,NJobs=1).fit(X);
            expected=weightedOracle(future,fitted.Weights,2);
            testCase.verifyEqual(fitted.transform(future),expected,AbsTol=1e-12,RelTol=1e-12);
            testCase.verifyEqual(fitted.Result.weights,fitted.Weights);
        end
        function calibratedWeightsIgnorePredictionCohortAndPreserveState(testCase)
            [X,future]=contrastData();
            fitted=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-8, ...
                NumCouples=6,NumIterations=80,Seed=2,NJobs=1).fit(X);
            weights=fitted.Weights;before=fitted.Result;state=rng;
            together=fitted.transform(future);
            alone=fitted.transform(future(2,:));
            testCase.verifyEqual(alone,together(2,:),AbsTol=1e-12);
            testCase.verifyEqual(fitted.Weights,weights);
            testCase.verifyEqual(fitted.Result,before);
            testCase.verifyEqual(rng,state);
        end
        function fitUsesLocalSeedAndReproducesPairPlan(testCase)
            [X,~]=effectData(2);state=rng;stream=RandStream.getGlobalStream();
            original=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-7, ...
                NumCouples=6,NumIterations=24,Seed=19,NJobs=1);
            fitted=original.fit(X);second=original.fit(X);
            testCase.verifyEqual(fitted.PairIndices,second.PairIndices);
            testCase.verifyEqual(fitted.Weights,second.Weights);
            testCase.verifyEqual(rng,state);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
        end
        function autoCountsResolveWithoutInteractiveCalls(testCase)
            [X,~]=effectData(2);
            fitted=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-7, ...
                NumCouples=[],NumIterations="auto",NJobs=1).fit(X);
            testCase.verifyEqual(fitted.Result.ncouples,max(1,round(200*log10(size(X,1)))));
            testCase.verifyEqual(fitted.Result.niterations,max(1,round(100*log10(size(X,2)))));
        end
        function automaticGridSelectsRecordedLargestWeightContrast(testCase)
            [X,~]=contrastData();
            fitted=patworks.preprocessing.VSN(NumParameters="auto",ResidualTolerance="auto", ...
                NumCouples=3,NumIterations=20,Seed=2,NJobs=1).fit(X);
            grid=fitted.Result.grid_search;
            testCase.verifyEqual(numel(grid.Candidates),35);
            testCase.verifyEqual(grid.SelectedScore,max([grid.Candidates.Score]));
            testCase.verifyEqual(fitted.Result.nparameters,grid.Candidates(grid.SelectedCandidate).NumParameters);
            testCase.verifyEqual(fitted.Result.tolerance,grid.Candidates(grid.SelectedCandidate).Tolerance);
            testCase.verifyEqual(fitted.Weights,fitted.InlierProbability.^2,AbsTol=1e-15);
        end
        function defaultsRejectInteractiveAndInvalidSettings(testCase)
            testCase.verifyError(@()patworks.preprocessing.VSN(NumParameters="prompt"),'patworks:preprocessing:VSNInvalidSetting');
            testCase.verifyError(@()patworks.preprocessing.VSN(ResidualTolerance=0),'patworks:preprocessing:VSNInvalidSetting');
            testCase.verifyError(@()patworks.preprocessing.VSN(NumCouples=2.5),'patworks:preprocessing:VSNInvalidSetting');
        end
        function dataShapeAndRankFailuresAreExplicit(testCase)
            model=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=.05,NumCouples=3,NumIterations=8,NJobs=1);
            testCase.verifyError(@()model.fit(1:6),'patworks:preprocessing:VSNTooFewSamples');
            testCase.verifyError(@()model.fit((1:4).'),'patworks:preprocessing:VSNTooFewVariables');
            testCase.verifyError(@()model.fit(ones(4,6)),'patworks:preprocessing:VSNNoConsensus');
            large=patworks.preprocessing.VSN(NumParameters=7,ResidualTolerance=.05,NumCouples=3,NumIterations=8,NJobs=1);
            testCase.verifyError(@()large.fit(repmat(1:6,4,1)),'patworks:preprocessing:VSNTooFewVariables');
        end
        function zeroSpreadRequiresExplicitHandling(testCase)
            [X,~]=effectData(2);
            original=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-7,NumCouples=5,NumIterations=20,NJobs=1);
            fitted=original.fit(X);
            testCase.verifyError(@()fitted.transform(ones(1,size(X,2))),'patworks:preprocessing:VSNZeroScale');
            zero=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-7, ...
                NumCouples=5,NumIterations=20,NJobs=1,ZeroScale="zero").fit(X);
            testCase.verifyEqual(zero.transform(ones(1,size(X,2))),zeros(1,size(X,2)),AbsTol=1e-14);
        end
        function workspaceGuardRejectsBeforePairAllocation(testCase)
            [X,~]=effectData(2);
            model=patworks.preprocessing.VSN(NumCouples=1e8,NumIterations=4,MaxMemoryMB=.1,NJobs=1);
            testCase.verifyError(@()model.fit(X),'patworks:preprocessing:VSNMemoryLimit');
        end
        function normalizationRetainsAxisAndFeatureMetadata(testCase)
            [X,~]=effectData(2);
            [~,fitted]=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-7,NumCouples=5,NumIterations=20,NJobs=1).fitTransform(X);
            metadata=struct('XAxis',linspace(900,1700,size(X,2)),'FeatureNames',"v"+string(1:size(X,2)));
            testCase.verifyEqual(fitted.transformMetadata(metadata),metadata);
        end
        function fittingAndPredictionWorkInsideNativePipeline(testCase)
            [X,~]=effectData(2);y=(1:size(X,1)).';
            pipeline=patworks.Pipeline({patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-7, ...
                NumCouples=4,NumIterations=16,NJobs=1),patworks.regression.MLR()});
            fitted=pipeline.fit(X,y);actual=fitted.predict(X);
            testCase.verifySize(actual,size(y));
            testCase.verifyTrue(all(isfinite(actual)));
        end
        function multiplicativeScalingIsRemovedExactly(testCase)
            axis=linspace(-1,1,25);shape=1.2+exp(-((axis-.1)/.3).^2)+.2*sin(3*axis);
            X=(.5:.25:2).'*shape;future=[.3;4.2]*shape;
            fitted=patworks.preprocessing.VSN(NumParameters=1,ResidualTolerance=1e-9, ...
                NumCouples=5,NumIterations=10,Seed=3,NJobs=1).fit(X);
            testCase.verifyEqual(fitted.Weights,ones(1,25));
            actual=fitted.transform(future);
            testCase.verifyEqual(actual(1,:),actual(2,:),AbsTol=1e-12);
            testCase.verifyEqual(actual(1,:),shape./std(shape),RelTol=1e-12);
        end
        function chemicalBandIsExcludedAndUnaffectedVariablesKeepUnitWeight(testCase)
            v=1:30;shape=1+.5*cos(v/4)+.02*v;band=exp(-((v-25)/2).^2);
            levels=(1:6).';
            X=(.8+.1*levels).*(shape+.2*levels.*band)+.05*levels;
            fitted=patworks.preprocessing.VSN(NumParameters=2,ResidualTolerance=1e-9, ...
                NumCouples=10,NumIterations=200,Seed=4,NJobs=1).fit(X);
            testCase.verifyEqual(fitted.Weights(1:12),ones(1,12));
            testCase.verifyEqual(fitted.Weights(23:27),zeros(1,5));
            future=[1.3*shape+.4;.7*shape-.1];
            actual=fitted.transform(future);
            testCase.verifyEqual(actual(1,:),actual(2,:),AbsTol=1e-12);
        end
        function persistenceRetainsCalibrationWeightsAndProjection(testCase)
            [X,future]=effectData(3);
            fitted=patworks.preprocessing.VSN(NumParameters=3,ResidualTolerance=1e-7,NumCouples=5,NumIterations=20,NJobs=1).fit(X);
            folder=artifactFolder();file=[tempname(folder) '.mat'];
            testCase.addTeardown(@()delete(file));save(file,'fitted');restored=load(file,'fitted');
            testCase.verifyEqual(restored.fitted.Weights,fitted.Weights);
            testCase.verifyEqual(restored.fitted.transform(future),fitted.transform(future),AbsTol=1e-13);
        end
    end
    methods (Test,TestTags={'Parallel'})
        function parallelCouplesMatchSerialWithoutNestedRandomDrift(testCase)
            testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
            [X,future]=effectData(3);
            serial=patworks.preprocessing.VSN(NumParameters=3,ResidualTolerance=1e-7,NumCouples=6,NumIterations=24,Seed=19,NJobs=1).fit(X);
            parallel=patworks.preprocessing.VSN(NumParameters=3,ResidualTolerance=1e-7,NumCouples=6,NumIterations=24,Seed=19,NJobs=6).fit(X);
            testCase.verifyEqual(parallel.PairIndices,serial.PairIndices);
            testCase.verifyEqual(parallel.Weights,serial.Weights);
            testCase.verifyEqual(parallel.transform(future),serial.transform(future),AbsTol=1e-12);
            testCase.verifyEqual(parallel.Execution.Pairs.Backend,"parfor");
        end
    end
end
function [X,future]=effectData(k)
    axis=linspace(-1,1,30);shape=1+.8*exp(-((axis+.3)/.21).^2)+.3*cos(4*axis);
    levels=(1:8).';X=(.8+.05*levels)*shape;future=[1.17;1.42]*shape;
    if k>1
        B=ones(k-1,numel(axis));
        for power=1:k-2,B(power+1,:)=axis.^power;end
        coefficients=.03*sin(levels*(1:k-1));futureCoefficients=[.12 .02 -.01;.08 -.03 .04];
        X=X+coefficients*B;future=future+futureCoefficients(:,1:k-1)*B;
    end
end
function [X,future]=contrastData()
    first=1:6;second=2*first+3;second(5:6)=second(5:6)+[50 -37];
    X=[first;second];future=[1.2*first+.2;1.8*first-.4;2.1*first+.7];
    future(:,5:6)=future(:,5:6)+[3 8;4 -2;7 1];
end
function expected=weightedOracle(X,w,k)
    p=size(X,2);W=diag(w/sum(w));Z=X;
    if k>1
        axis=linspace(-1,1,p).';L=ones(p,k-1);
        for power=1:k-2,L(:,power+1)=axis.^power;end
        Z=X-X*W*L*pinv(L.'*W*L)*L.';
    end
    expected=Z./std((Z*W).',0,1).'/sum(w);
end
function mask=exhaustivePairMask(first,second,k,tolerance)
    L=ones(numel(first),k-1);
    A=[second(:),L];choices=nchoosek(1:numel(first),k);best=0;mask=false(size(first));
    for row=1:size(choices,1)
        subset=choices(row,:);D=A(subset,:);
        if rank(D)==k
            coefficients=D\first(subset).';candidate=abs(A*coefficients-first(:))<=tolerance;
            if nnz(candidate)>best,best=nnz(candidate);mask=candidate.';end
        end
    end
end
function folder=artifactFolder()
    folder=fullfile(fileparts(fileparts(mfilename('fullpath'))),'artifacts','native_vsn','tests');
    if ~isfolder(folder),mkdir(folder);end
end
