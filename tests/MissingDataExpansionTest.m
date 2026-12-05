classdef MissingDataExpansionTest < matlab.unittest.TestCase
    %MissingDataExpansionTest - Establish train-only missing-value contracts
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function observedValuesArePreservedAndTrainingMeansAreFixed(testCase)
            template=patworks.preprocessing.FittedImputer();
            fitted=template.fit([1 10;3 NaN;5 30]);
            actual=fitted.transform([NaN 1000;100 NaN]);
            testCase.verifyEqual(actual,[3 1000;100 20]);
            testCase.verifyEqual(fitted.Statistics,[3 20]);
            testCase.verifyFalse(template.IsFitted);
        end
        function medianAndConstantStrategiesHaveIndependentTruth(testCase)
            medianStep=fit(patworks.preprocessing.FittedImputer(Strategy="median"), ...
                [1 2;3 4;100 NaN]);
            constantStep=fit(patworks.preprocessing.FittedImputer(Strategy="constant",FillValue=-1), ...
                [1 2;3 4;100 NaN]);
            testCase.verifyEqual(medianStep.transform([NaN NaN]),[3 3]);
            testCase.verifyEqual(constantStep.transform([NaN NaN]),[-1 -1]);
        end
        function allMissingCalibrationColumnsFailByDefault(testCase)
            template=patworks.preprocessing.FittedImputer();
            testCase.verifyError(@() template.fit([1 NaN;3 NaN]), ...
                'patworks:preprocessing:AllMissingColumn');
        end
        function explicitEmptyColumnFallbackIsFixed(testCase)
            fitted=fit(patworks.preprocessing.FittedImputer( ...
                AllMissing="constant",FillValue=-7),[1 NaN;3 NaN]);
            testCase.verifyEqual(fitted.transform([NaN NaN]),[2 -7]);
        end
        function infinityIsNotTreatedAsMissing(testCase)
            template=patworks.preprocessing.FittedImputer();
            testCase.verifyError(@() template.fit([1 Inf;3 5]), ...
                'patworks:preprocessing:InvalidMissingData');
        end
        function metadataAndFeatureNamesKeepTheirOriginalMeaning(testCase)
            fitted=fit(patworks.preprocessing.FittedImputer(),[1 NaN;3 5]);
            data=struct('XAxis',[100 200]);
            testCase.verifyEqual(fitted.transformMetadata(data),data);
            testCase.verifyEqual(fitted.getFeatureNamesOut(["a" "b"]),["a" "b"]);
        end
        function imputedCrossValidationMatchesManualFoldCalculations(testCase)
            [X,y,folds]=missingFixture();
            model=patworks.regression.PLS(NumComponents=1,Scale=false);
            actual=patworks.modelSelection.imputedCrossValidate(model,X,y, ...
                FoldIDs=folds,Scoring="rmse",ReturnModels=true);
            expected=manualPredictions(model,X,y,folds);
            testCase.verifyEqual(actual.OutOfFoldPredictions,expected,AbsTol=2e-11);
            testCase.verifyEqual(actual.FittedImputers{1}.Statistics, ...
                mean(X(folds~=1,:),1,'omitnan'),AbsTol=1e-14);
            testCase.verifyEqual(actual.TestCounts,ones(size(y)));
        end
        function heldoutPerturbationCannotChangeTrainingImputation(testCase)
            [X,y]=missingFixture();
            split=struct('TrainIndices',(1:8).','TestIndices',(9:12).');
            model=patworks.regression.PLS(NumComponents=1,Scale=false);
            first=patworks.modelSelection.imputedCrossValidate(model,X,y, ...
                Splits=split,ReturnModels=true);
            changed=X; changed(9:12,:)=1e6;
            second=patworks.modelSelection.imputedCrossValidate(model,changed,y, ...
                Splits=split,ReturnModels=true);
            testCase.verifyEqual(first.FittedImputers{1}.Statistics,second.FittedImputers{1}.Statistics);
            testCase.verifyEqual(first.FittedModels{1}.Coef,second.FittedModels{1}.Coef,AbsTol=1e-14);
        end
        function fittedImputerIsRejectedByAutomaticValidation(testCase)
            [X,y,folds]=missingFixture();
            imputer=fit(patworks.preprocessing.FittedImputer(),X);
            model=patworks.regression.PLS(NumComponents=1);
            testCase.verifyError(@() patworks.modelSelection.imputedCrossValidate( ...
                model,X,y,FoldIDs=folds,Imputer=imputer), ...
                'patworks:modelSelection:AlreadyFittedImputer');
        end
        function imputerStateSurvivesPersistence(testCase)
            fitted=fit(patworks.preprocessing.FittedImputer(),[1 NaN;3 5]);
            root=fileparts(fileparts(mfilename('fullpath')));
            file=[tempname(fullfile(root,'artifacts')) '.mat'];
            testCase.addTeardown(@() delete(file)); save(file,'fitted');
            loaded=load(file,'fitted');
            testCase.verifyEqual(loaded.fitted.transform([NaN NaN]),[2 5]);
        end
    end
end
function [X,y,folds]=missingFixture()
    t=(1:12).'; X=[t,t.^2/20+sin(t)]; y=2*t+.3*cos(t);
    X([2 7 11],1)=NaN; X([4 9],2)=NaN;
    folds=mod((1:12).'-1,3)+1;
end
function predicted=manualPredictions(model,X,y,folds)
    predicted=zeros(size(y));
    for index=1:3
        train=folds~=index; test=~train;
        average=mean(X(train,:),1,'omitnan');
        trainX=fill(X(train,:),average); testX=fill(X(test,:),average);
        fitted=model.fit(trainX,y(train));
        predicted(test)=fitted.predict(testX);
    end
end
function X=fill(X,average)
    [rows,columns]=find(isnan(X));
    X(sub2ind(size(X),rows,columns))=average(columns);
end
