classdef NativeClassifiersTest < matlab.unittest.TestCase
    %NativeClassifiersTest - Check native SIMCA and C-SVM contracts
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'tests')));
        end
    end
    methods (Test)
        function svmLinearSolutionHasAnalyticalWeightAndZeroGap(testCase)
            model=patworks.classification.SVMDA(Kernel="linear", ...
                Standardize=false,BoxConstraint=10,Tolerance=1e-7,NJobs=1);
            fitted=model.fit([-2;-1;1;2],[1;1;2;2]);
            testCase.verifyEqual(fitted.PairwiseWeights,-1,AbsTol=1e-7);
            testCase.verifyEqual(fitted.PairwiseIntercept,0,AbsTol=1e-7);
            testCase.verifyEqual(fitted.predict([-3;3]),[1;2]);
            testCase.verifyTrue(fitted.Converged);
            testCase.verifyLessThan(fitted.Convergence{1}.DualityGap,1e-6);
            testCase.verifyLessThan(fitted.Convergence{1}.KKTResidual,1e-6);
            testCase.verifyFalse(model.IsFitted);
        end
        function linearSvmUsesTrainingCenterWithoutInterceptCancellation(testCase)
            X=[-1;1];y=[1;2];queries=[-.5;-1/1024;0;1/1024;.5];offset=1e12;
            first=patworks.classification.SVMDA(Standardize=true, ...
                BoxConstraint=.1,Tolerance=1e-7,NJobs=1).fit(X,y);
            shifted=patworks.classification.SVMDA(Standardize=true, ...
                BoxConstraint=.1,Tolerance=1e-7,NJobs=1).fit(offset+X,y);
            expected=first.diagnostics(queries);actual=shifted.diagnostics(offset+queries);
            testCase.verifyEqual(actual.PairwiseMargins,expected.PairwiseMargins,AbsTol=1e-14);
            testCase.verifyEqual(shifted.PairwiseIntercept, ...
                shifted.BinaryModels{1}.Bias-shifted.XMean*shifted.PairwiseWeights);
        end
        function svmTinyBoxConstraintStillSolvesBoundedDual(testCase)
            cost=1e-12;
            model=patworks.classification.SVMDA(Standardize=false, ...
                BoxConstraint=cost,Tolerance=1e-7,NJobs=1).fit([-1;1],["a";"b"]);
            testCase.verifyEqual(model.PairwiseWeights,-2*cost,RelTol=1e-10);
            testCase.verifyEqual(model.BinaryModels{1}.Alpha,[cost;cost],RelTol=1e-10);
            testCase.verifyTrue(model.Converged);
            testCase.verifyLessThan(model.Convergence{1}.DualityGap,1e-22);
        end
        function svmUnequalClassBoundsRetainSmallFreeMultipliers(testCase)
            model=patworks.classification.SVMDA(Standardize=false, ...
                ClassWeights=[1e12 1],Tolerance=1e-7,NJobs=1).fit([-2;-1;1],["a";"a";"b"]);
            testCase.verifyEqual(model.PairwiseWeights,-1,AbsTol=1e-7);
            testCase.verifyEqual(model.PairwiseIntercept,0,AbsTol=1e-7);
            testCase.verifyTrue(model.Converged);
            testCase.verifyLessThan(model.Convergence{1}.KKTResidual,1e-7);
            testCase.verifyLessThan(model.Convergence{1}.DualityGap,1e-6);
        end
        function svmRbfIsInvariantToLargeCommonTranslation(testCase)
            X=[0;1;2;3];y=["a";"a";"b";"b"];
            first=patworks.classification.SVMDA(Kernel="rbf", ...
                Standardize=false,BoxConstraint=10,Tolerance=1e-7,NJobs=1).fit(X,y);
            shifted=patworks.classification.SVMDA(Kernel="rbf", ...
                Standardize=false,BoxConstraint=10,Tolerance=1e-7,NJobs=1).fit(1e9+X,y);
            testCase.verifyEqual(shifted.predict(1e9+X),first.predict(X));
            testCase.verifyEqual(shifted.decisionFunction(1e9+X),first.decisionFunction(X),AbsTol=1e-8);
        end
        function svmAutoKernelScaleIsTheMedianHeuristic(testCase)
            [X,y]=threeClasses();
            model=patworks.classification.SVMDA(Kernel="rbf",NJobs=1).fit(X,y);
            Z=(X-mean(X,1))./std(X,0,1);
            testCase.verifyEqual(model.KernelScale,"auto");
            testCase.verifyEqual(model.FittedKernelScale, ...
                median(pairDistances(Z))/sqrt(2),RelTol=1e-10);
            fixed=patworks.classification.SVMDA(Kernel="rbf", ...
                KernelScale=model.FittedKernelScale,NJobs=1).fit(X,y);
            testCase.verifyEqual(fixed.FittedKernelScale,model.FittedKernelScale);
            testCase.verifyEqual(fixed.decisionFunction(X),model.decisionFunction(X),AbsTol=1e-12);
            linear=patworks.classification.SVMDA(NJobs=1).fit(X,y);
            testCase.verifyEmpty(linear.FittedKernelScale);
            testCase.verifyError(@()patworks.classification.SVMDA(KernelScale="wide"), ...
                'patworks:classification:KernelScale');
            testCase.verifyError(@()patworks.classification.SVMDA(KernelScale=-1), ...
                'patworks:classification:KernelScale');
        end
        function svmAutoKernelScaleSubsamplesLargeCalibrationSets(testCase)
            rows=(1:600).';
            X=[sin(rows/7) cos(rows/11) mod(rows,13)/13];
            y=1+(X(:,1)>0);
            model=patworks.classification.SVMDA(Kernel="rbf",Standardize=false, ...
                MaxIterations=50,NJobs=1).fit(X,y);
            used=X(round(linspace(1,600,500)),:);
            testCase.verifyEqual(model.FittedKernelScale, ...
                median(pairDistances(used))/sqrt(2),RelTol=1e-10);
            constant=patworks.classification.SVMDA(Kernel="rbf",Standardize=false, ...
                NJobs=1).fit(ones(4,2),[1;1;2;2]);
            testCase.verifyEqual(constant.FittedKernelScale,1);
        end
        function svmRbfSeparatesNonlinearExclusiveOr(testCase)
            X=[-1 -1;-1 1;1 -1;1 1]; y=["same";"different";"different";"same"];
            model=patworks.classification.SVMDA(Kernel="rbf", ...
                Standardize=false,KernelScale=1,BoxConstraint=10, ...
                Tolerance=1e-7,NJobs=1).fit(X,y);
            testCase.verifyEqual(model.predict(X),y);
            testCase.verifyTrue(model.Converged);
        end
        function svmDuplicateOppositeLabelsUseEndpointUpdates(testCase)
            model=patworks.classification.SVMDA(Standardize=false, ...
                Tolerance=1e-7,NJobs=1).fit(zeros(6,2),[1;1;1;2;2;2]);
            report=model.diagnostics(zeros(2,2));
            testCase.verifyTrue(all(isfinite(report.Scores),'all'));
            testCase.verifyTrue(model.Converged);
            testCase.verifyLessThan(model.Convergence{1}.EqualityResidual,1e-10);
            testCase.verifyLessThan(model.Convergence{1}.DualityGap,1e-6);
        end
        function svmMulticlassRetainsOriginalLabelsAndCalibrationScaling(testCase)
            [X,y]=threeClasses();
            model=patworks.classification.SVMDA(NJobs=1).fit(X,y);
            [labels,scores]=model.predict(X);
            testCase.verifyEqual(labels,y);
            testCase.verifySize(scores,[size(X,1),3]);
            testCase.verifyEqual(model.Classes,[-3;7;21]);
            testCase.verifyEqual(model.XMean,mean(X,1),AbsTol=1e-14);
            testCase.verifyEqual(model.NumSamples,size(X,1));
        end
        function svmPreservesLogicalAndCategoricalLabels(testCase)
            first=patworks.classification.SVMDA(NJobs=1).fit([-2;-1;1;2],logical([0;0;1;1]));
            second=patworks.classification.SVMDA(NJobs=1).fit([-2;-1;1;2], ...
                categorical(["a";"a";"b";"b"]));
            testCase.verifyClass(first.predict([-3;3]),'logical');
            testCase.verifyEqual(second.predict([-3;3]),categorical(["a";"b"]));
        end
        function svmKernelCacheBudgetDoesNotChangeSolution(testCase)
            [X,y]=threeClasses();
            reference=patworks.classification.SVMDA(Kernel="rbf", ...
                Tolerance=1e-6,CacheSizeMB=8,NJobs=1).fit(X,y);
            bounded=patworks.classification.SVMDA(Kernel="rbf", ...
                Tolerance=1e-6,CacheSizeMB=.001,NJobs=1).fit(X,y);
            testCase.verifyEqual(bounded.predict(X),reference.predict(X));
            % Kernel cache arithmetic may select different valid SMO paths.
            % Require scores within one tenth of the configured KKT tolerance.
            testCase.verifyEqual(bounded.decisionFunction(X),reference.decisionFunction(X),AbsTol=1e-7);
            verifyCacheOptimality(testCase,reference);verifyCacheOptimality(testCase,bounded);
        end
        function svmPredictionBatchesLargeQueryAtTinyCacheBudget(testCase)
            [X,y]=threeClasses();queries=repmat(X,35,1);
            reference=patworks.classification.SVMDA(Kernel="rbf", ...
                CacheSizeMB=8,Tolerance=1e-6,NJobs=1).fit(X,y);
            bounded=patworks.classification.SVMDA(Kernel="rbf", ...
                CacheSizeMB=.001,Tolerance=1e-6,NJobs=1).fit(X,y);
            testCase.verifyEqual(bounded.predict(queries),reference.predict(queries));
            testCase.verifyEqual(bounded.decisionFunction(queries), ...
                reference.decisionFunction(queries),AbsTol=1e-7);
            verifyCacheOptimality(testCase,reference);verifyCacheOptimality(testCase,bounded);
        end
        function svmIterationLimitIsReportedTruthfully(testCase)
            [X,y]=threeClasses();
            model=patworks.classification.SVMDA(MaxIterations=1,NJobs=1).fit(X,y);
            testCase.verifyFalse(model.Converged);
            testCase.verifyTrue(all(isfinite(model.decisionFunction(X)),'all'));
        end
        function svmFitAndPredictionPreserveRandomStream(testCase)
            stream=RandStream.getGlobalStream();state=stream.State;
            model=patworks.classification.SVMDA(NJobs=1).fit([-2;-1;1;2],[1;1;2;2]);
            model.predict([-3;3]);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function svmRejectsUnfittedAndMismatchedFeatures(testCase)
            model=patworks.classification.SVMDA(NJobs=1);
            fitted=model.fit([-2;-1;1;2],[1;1;2;2]);
            testCase.verifyError(@()model.predict(zeros(2,1)),'patworks:NotFitted');
            testCase.verifyError(@()fitted.predict(zeros(2,2)),'patworks:FeatureMismatch');
            testCase.verifyError(@()model.fit([1;2],[1;1]),'patworks:classification:Classes');
        end
        function simcaRecognizesClassCentersAndRejectsUnknown(testCase)
            [X,y,centers]=simcaData();
            template=patworks.classification.SIMCA(NumComponents=1,NJobs=1);
            model=template.fit(X,y);
            actual=model.diagnostics([centers;100 100 100 100]);
            testCase.verifyEqual(actual.Membership(1:2,:),logical(eye(2)));
            testCase.verifyTrue(actual.IsRejected(3));
            testCase.verifyEqual(model.predict([centers;100 100 100 100]),["amber";"violet";""]);
            testCase.verifyFalse(template.IsFitted);
        end
        function simcaExplicitAmbiguityDoesNotBecomeForcedClass(testCase)
            [X,~,centers]=simcaData();first=X(1:40,:);
            model=patworks.classification.SIMCA(NumComponents=1,NJobs=1).fit( ...
                [first;first],[repmat("a",40,1);repmat("b",40,1)]);
            actual=model.diagnostics(centers(1,:));
            testCase.verifyTrue(actual.IsAmbiguous);
            testCase.verifyFalse(actual.IsRejected);
            testCase.verifyEqual(model.predict(centers(1,:)),"");
        end
        function simcaSingleClassAndRankDeficiencyAreSupported(testCase)
            X=(-3:3).'*[1 2 3 4];
            model=patworks.classification.SIMCA(NumComponents=2,NJobs=1).fit(X,repmat("known",7,1));
            report=model.diagnostics([0 0 0 0;0 0 0 10]);
            testCase.verifyEqual(model.ComponentsFitted,1);
            testCase.verifyTrue(report.Membership(1));
            testCase.verifyFalse(report.Membership(2));
        end
        function simcaT2LimitAgreesWithIndependentFQuantile(testCase)
            X=[diag([3 2 1]);-diag([3 2 1])];
            model=patworks.classification.SIMCA(NumComponents=1,Confidence=.95,NJobs=1).fit(X,ones(6,1));
            expected=(35/30)*6.607890973703367;
            testCase.verifyEqual(model.ClassModels{1}.T2Limit,expected,RelTol=1e-10);
            testCase.verifyEqual(model.ClassModels{1}.Eigenvalues(1),18/5,AbsTol=1e-14);
        end
        function simcaMomentLimitsAreInvariantToLargeScalarRescaling(testCase)
            X=[diag([3 2 1]);-diag([3 2 1])];queries=[0 0 0;1 1 1;10 10 10];
            first=patworks.classification.SIMCA(NumComponents=1,NJobs=1).fit(X,ones(6,1));
            scaled=patworks.classification.SIMCA(NumComponents=1,NJobs=1).fit(1e80*X,ones(6,1));
            expected=first.diagnostics(queries);actual=scaled.diagnostics(1e80*queries);
            testCase.verifyTrue(isfinite(actual.QLimits));
            testCase.verifyEqual(actual.QLimits/1e160,expected.QLimits,RelTol=1e-12);
            testCase.verifyEqual(actual.T2Limits,expected.T2Limits,RelTol=1e-12);
            testCase.verifyEqual(actual.Membership,expected.Membership);
            tiny=patworks.classification.SIMCA(NumComponents=1,NJobs=1).fit(1e-80*X,ones(6,1));
            tinyResult=tiny.diagnostics(1e-80*queries);
            testCase.verifyEqual(tinyResult.QLimits/1e-160,expected.QLimits,RelTol=1e-12);
            testCase.verifyEqual(tinyResult.Membership,expected.Membership);
        end
        function simcaMostProbableAndClassesPreserveCategoricalLabels(testCase)
            [X,y,centers]=simcaData();y=categorical(y);
            model=patworks.classification.SIMCA(NumComponents=1, ...
                PredictionRule="mostprobable",NJobs=1).fit(X,y);
            testCase.verifyClass(model.Classes,'categorical');
            testCase.verifyEqual(model.predict(centers),categorical(["amber";"violet"]));
            testCase.verifyEqual(model.diagnostics(centers).NearestClass,categorical(["amber";"violet"]));
        end
        function simcaPredictDoesNotRefitOrChangeModel(testCase)
            [X,y,centers]=simcaData();
            model=patworks.classification.SIMCA(NumComponents=1,NJobs=1).fit(X,y);
            original=model.ClassModels;
            model.predict([centers;1e6*ones(1,4)]);
            testCase.verifyEqual(model.ClassModels,original);
        end
        function classifiersWorkAsPipelineFinalStepsAndCrossValidate(testCase)
            [X,y]=threeClasses();
            pipeline=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.classification.SVMDA(NJobs=1)});
            result=patworks.modelSelection.crossValidate(pipeline,X,y, ...
                FoldIDs=repmat((1:3).',12,1),NJobs=1);
            testCase.verifyEqual(result.OutOfFoldPredictions,y);
            testCase.verifyEqual(result.MeanScore,1,AbsTol=1e-14);
        end
        function classifierSerializationPreservesFittedPrediction(testCase)
            [X,y]=threeClasses();
            model=patworks.classification.SVMDA(NJobs=1).fit(X,y);
            file=[tempname(tempFolder()) '.mat'];
            testCase.addTeardown(@()delete(file));save(file,'model');loaded=load(file,'model');
            testCase.verifyEqual(loaded.model.predict(X),model.predict(X));
        end
        function simcaInvalidInputsHaveExplicitErrors(testCase)
            model=patworks.classification.SIMCA(NumComponents=1,NJobs=1);
            testCase.verifyError(@()model.predict(zeros(2,3)),'patworks:NotFitted');
            testCase.verifyError(@()model.fit(ones(4,3),[1;1;NaN;2]),'patworks:classification:InvalidLabels');
            testCase.verifyError(@()model.fit(ones(2,3),[1;2]),'patworks:classification:ClassSamples');
        end
    end
    methods (Test,TestTags={'Parallel'})
        function simcaParallelClassesAgreeAndKeepExistingPool(testCase)
            pool=parallelFixture(testCase);workers=pool.NumWorkers;
            [X,y,centers]=simcaData();queries=[X;centers;100*ones(1,4)];
            serial=patworks.classification.SIMCA(NumComponents=1,NJobs=1).fit(X,y);
            parallel=patworks.classification.SIMCA(NumComponents=1,NJobs=6).fit(X,y);
            expected=serial.diagnostics(queries);actual=parallel.diagnostics(queries);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifyEqual(actual.Membership,expected.Membership);
            testCase.verifyEqual(actual.QLimits,expected.QLimits,AbsTol=1e-10);
            testCase.verifyEqual(actual.T2Limits,expected.T2Limits,AbsTol=1e-10);
            testCase.verifyEqual(actual.ReducedQ,expected.ReducedQ,RelTol=1e-10,AbsTol=1e-10);
            testCase.verifyEqual(pool.NumWorkers,workers);
            testCase.verifySameHandle(gcp('nocreate'),pool);
        end
        function svmParallelPairsAgreeAndKeepExistingPool(testCase)
            pool=parallelFixture(testCase);workers=pool.NumWorkers;
            [X,y]=threeClasses();
            serial=patworks.classification.SVMDA(Kernel="rbf",NJobs=1).fit(X,y);
            parallel=patworks.classification.SVMDA(Kernel="rbf",NJobs=6).fit(X,y);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifyEqual(parallel.predict(X),serial.predict(X));
            testCase.verifyEqual(parallel.decisionFunction(X),serial.decisionFunction(X),AbsTol=1e-8);
            testCase.verifyEqual(cellfun(@(s)s.KKTResidual,parallel.Convergence), ...
                cellfun(@(s)s.KKTResidual,serial.Convergence),AbsTol=1e-8);
            testCase.verifyTrue(parallel.Converged);
            testCase.verifyEqual(pool.NumWorkers,workers);
            testCase.verifySameHandle(gcp('nocreate'),pool);
        end
    end
end
function verifyCacheOptimality(testCase,model)
    testCase.verifyTrue(model.Converged);
    testCase.verifyLessThanOrEqual(cellfun(@(s)s.KKTResidual,model.Convergence),model.Tolerance);
    testCase.verifyLessThan(cellfun(@(s)s.EqualityResidual,model.Convergence),1e-10);
    % Each binary problem has 24 rows with C=1; KKT bounds the gap by
    % 24*tolerance, with a small allowance for objective arithmetic.
    testCase.verifyLessThanOrEqual(cellfun(@(s)s.DualityGap,model.Convergence),30*model.Tolerance);
end
function pool=parallelFixture(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
    pool=gcp('nocreate');
    if isempty(pool)
        pool=parpool('Threads',patworks.internal.parallelWorkerLimit());
        testCase.addTeardown(@()delete(pool));
    end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2);
end
function d=pairDistances(X)
    % Independent pairwise Euclidean distances, one row pair at a time
    n=size(X,1);d=zeros(n*(n-1)/2,1);k=0;
    for i=1:n-1
        for j=i+1:n
            k=k+1;d(k)=norm(X(i,:)-X(j,:));
        end
    end
end
function [X,y]=threeClasses()
    t=linspace(-.25,.25,12).';
    X=[[-3+t,zeros(12,1)];[3+t,zeros(12,1)];[t,3+zeros(12,1)]];
    y=[repmat(-3,12,1);repmat(7,12,1);repmat(21,12,1)];
end
function [X,y,centers]=simcaData()
    t=linspace(-2,2,40).';u=.025*sin((1:40).');u=u-mean(u);
    first=t*[1 .2 .1 0]+u*[0 .1 -1 .2];
    second=[8 -8 4 2]+t*[-.2 1 0 .3]+u*[1 .2 .3 0];
    X=[first;second];y=[repmat("amber",40,1);repmat("violet",40,1)];
    centers=[mean(first,1);mean(second,1)];
end
function folder=tempFolder()
    root=fileparts(fileparts(mfilename('fullpath')));
    folder=fullfile(root,'artifacts','native_models','classifiers','test_temp');
    if ~isfolder(folder),mkdir(folder);end
end
