classdef NativeModelIntegrationTest < matlab.unittest.TestCase
    %NativeModelIntegrationTest - Check training and scheduling boundaries
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function pcrValidationMatchesIndependentFoldProjection(testCase)
            [X,y,folds]=regressionData();
            model=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PCR(NumComponents=2,NJobs="auto")});
            result=patworks.modelSelection.crossValidate(model,X,y, ...
                FoldIDs=folds,Scoring="rmse",ReturnModels=true,NJobs=1);
            train=folds~=1; test=~train;
            center=mean(X(train,:),1); scale=std(X(train,:),1,1);
            scaled=(X(train,:)-center)./scale;
            [~,~,V]=svd(scaled-mean(scaled,1),'econ');
            scores=(scaled-mean(scaled,1))*V(:,1:2);
            expected=mean(y(train,:),1)+ ...
                (((X(test,:)-center)./scale-mean(scaled,1))*V(:,1:2))* ...
                (scores\(y(train,:)-mean(y(train,:),1)));
            testCase.verifyEqual(result.SplitPredictions{1},expected,AbsTol=1e-10);
            testCase.verifyEqual(result.FittedModels{1}.Steps{1}.Mean,center,AbsTol=1e-14);
            testCase.verifyFalse(model.IsFitted);
        end
        function clsValidationLearnsSpectraOnlyFromTrainingRows(testCase)
            C=[1 0;0 1;1 1;2 1;1 2;2 2;3 1;1 3;3 2];
            S=[1 0 2 1;0 1 1 2];
            X=C*S+.01*cos(reshape(1:36,9,4));
            folds=repmat((1:3).',3,1);
            result=patworks.modelSelection.crossValidate( ...
                patworks.regression.CLS(Algorithm="ls",NJobs="auto"),X,C, ...
                FoldIDs=folds,Scoring="rmse",ReturnModels=true,NJobs=1);
            train=folds~=1;
            expected=pinv(C(train,:))*X(train,:);
            testCase.verifyEqual(result.FittedModels{1}.Spectra,expected,AbsTol=1e-10);
            testCase.verifyEqual(result.SplitPredictions{1},X(~train,:)*pinv(expected),AbsTol=1e-10);
        end
        function nativeClassifierSearchRefitsWinningFactory(testCase)
            t=linspace(-.5,.5,18).';
            X=[[-2+t,t.^2];[2+t,t.^2]];
            y=[repmat("low",18,1);repmat("high",18,1)];
            candidates=struct('C',{.1,1});
            search=patworks.modelSelection.gridSearch( ...
                @(p)patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.classification.SVMDA(BoxConstraint=p.C,NJobs="auto")}), ...
                candidates,X,y,FoldIDs=repmat((1:3).',12,1), ...
                Scoring="accuracy",NJobs=1,ErrorAction="error");
            testCase.verifyEqual(search.BestEstimator.predict(X),y);
            testCase.verifyEqual(search.BestEstimator.Steps{1}.Mean,mean(X,1),AbsTol=1e-14);
            testCase.verifyEqual(search.BestEstimator.Steps{2}.NumSamples,36);
        end
        function nestedPcrKeepsTheFinalRefitSeparate(testCase)
            [X,y]=regressionData();
            outer=patworks.modelSelection.makeSplits(size(X,1),NumFolds=3,Seed=23);
            result=patworks.modelSelection.nestedValidate(@pcrSearch,X,y, ...
                OuterSplits=outer,NumInnerFolds=3,Seed=9,NJobs=1);
            first=result.Searches{1}.BestEstimator;
            train=outer(1).TrainIndices;
            testCase.verifyEqual(first.Steps{1}.Mean,mean(X(train,:),1),AbsTol=1e-14);
            testCase.verifyEqual(result.SplitPredictions{1},first.predict(X(outer(1).TestIndices,:)),AbsTol=1e-12);
            testCase.verifyEqual(result.Execution.Method,"serial");
            testCase.verifyEqual(size(result.OutOfFoldPredictions),size(y));
            testCase.verifyFalse(isfield(result,'BestEstimator'));
        end
        function serialScopeSuppressesForcedModelParallelism(testCase)
            [X,y]=regressionData();
            cleanup=patworks.internal.serialExecutionScope(1); %#ok<NASGU>
            fitted=patworks.regression.MLR(NJobs=6).fit(X,y);
            testCase.verifyEqual(fitted.Execution.Method,"serial");
            testCase.verifyEqual(fitted.predict(X),[ones(size(X,1),1) X]* ...
                ([ones(size(X,1),1) X]\y),AbsTol=1e-10);
        end
        function generatedNativeDemoKeepsFitAndAssessmentSeparate(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
            state=rng;figures=findall(groot,'Type','figure');
            testCase.addTeardown(@()closeNewFigures(figures));
            result=demoNativeModels(Visible="off",NJobs=1,PauseBetweenSteps=false);
            testCase.verifyEqual(result.Status,"passed");
            testCase.verifyEqual(result.Metrics.NativeFamilies,8);
            testCase.verifyFalse(result.Metrics.VendorDependencyUsed);
            testCase.verifyFalse(result.Metrics.Classification.TestRowsUsedForFit);
            testCase.verifyTrue(result.Metrics.Embeddings.UMAPTrainingUnchanged);
            testCase.verifyTrue(result.Metrics.Embeddings.UMAPHeldoutFinite);
            testCase.verifyFalse(result.Metrics.Embeddings.TSNEOutOfSampleSupported);
            testCase.verifyEqual(rng,state);
            testCase.verifyEqual(numel(result.Figures),3);
        end
    end
    methods (Test,TestTags={'Parallel'})
        function parallelPcrFoldsEqualSerialAndKeepInnerModelsSerial(testCase)
            requirePCT(testCase);
            [X,y,folds]=regressionData();
            template=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PCR(NumComponents=2,NJobs="auto")});
            serial=patworks.modelSelection.crossValidate(template,X,y, ...
                FoldIDs=folds,Scoring="rmse",NJobs=1,ReturnModels=true);
            parallel=patworks.modelSelection.crossValidate(template,X,y, ...
                FoldIDs=folds,Scoring="rmse",NJobs=6,ReturnModels=true);
            testCase.verifyEqual(parallel.OutOfFoldPredictions,serial.OutOfFoldPredictions,AbsTol=1e-12);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifyEqual(parallel.FittedModels{1}.Steps{2}.Execution.Method,"serial");
        end
        function parallelClassifierFoldsPreserveTypedLabels(testCase)
            requirePCT(testCase);
            t=linspace(-.5,.5,12).';X=[[-2+t,t.^2];[2+t,t.^2]];
            y=[repmat(int16(-3),12,1);repmat(int16(7),12,1)];
            model=patworks.classification.SVMDA(NJobs="auto");
            serial=patworks.modelSelection.crossValidate(model,X,y, ...
                FoldIDs=repmat((1:3).',8,1),Scoring="accuracy",NJobs=1);
            parallel=patworks.modelSelection.crossValidate(model,X,y, ...
                FoldIDs=repmat((1:3).',8,1),Scoring="accuracy",NJobs=6);
            testCase.verifyEqual(parallel.OutOfFoldPredictions,serial.OutOfFoldPredictions);
            testCase.verifyClass(parallel.OutOfFoldPredictions,'int16');
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
        end
    end
end
function [X,y,folds]=regressionData()
    t=linspace(-2,3,24).';X=[t,sin(t),cos(2*t),t.^2];
    y=[1+X*[2;-.5;.3;.1],-2+X*[-1;1;.2;.5]];
    folds=repmat((1:3).',8,1);
end
function result=pcrSearch(X,y,splits,~)
    result=patworks.modelSelection.gridSearch( ...
        @(p)patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
        patworks.regression.PCR(NumComponents=p.Components,NJobs="auto")}), ...
        struct('Components',{1,2,3}),X,y,Splits=splits,Scoring="rmse",NJobs="auto");
end
function requirePCT(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'), ...
        'Parallel Computing Toolbox is optional.');
end
function closeNewFigures(figures)
    delete(setdiff(findall(groot,'Type','figure'),figures));
end
