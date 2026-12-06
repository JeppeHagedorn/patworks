classdef IntervalSelectionExpansionTest < matlab.unittest.TestCase
    %IntervalSelectionExpansionTest - Check native interval path selection
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function recoversKnownInformativeIntervalAndPrediction(testCase)
            [X,y,folds,Xtest,ytest] = data();
            actual = patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=4,Components=[1 2 3],FoldIDs=folds,ModelOptions=struct('Scale',false));
            testCase.verifyEqual(actual.SelectedIndices,(1:4).');
            testCase.verifyLessThan(actual.BestScore,.12);
            testCase.verifyLessThan(sqrt(mean((actual.BestEstimator.predict(Xtest)-ytest).^2)),.12);
            testCase.verifyEqual(actual.SupportMask,[true(1,4),false(1,8)]);
        end
        function independentDirectCVAgreesWithSelectedError(testCase)
            [X,y,folds] = data();
            actual = patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=4,Components=[1 2],FoldIDs=folds,ModelOptions=struct('Scale',false));
            direct = patworks.regression.PLS( ...
                NumComponents=actual.BestNumComponents,Scale=false);
            expected = patworks.modelSelection.crossValidate(direct,X(:,1:4),y, ...
                FoldIDs=folds,Scoring="rmse");
            testCase.verifyEqual(actual.BestScore,expected.Score,AbsTol=2e-10);
        end
        function includesFinalPartialWindowAndUsesOnePathPerFold(testCase)
            [X,y,folds] = data();
            actual = patworks.modelSelection.intervalPLSSearch(X(:,1:10),y, ...
                Width=4,Components=[1 2],FoldIDs=folds,ModelOptions=struct('Scale',false));
            testCase.verifyEqual(actual.Intervals{3},[9 10]);
            testCase.verifyEqual(actual.Work.PLSFitCalls,3*3+1);
            testCase.verifyEqual(height(actual.Results),6);
        end
        function mandatoryAndExcludedVariablesUseOriginalCoordinates(testCase)
            [X,y,folds] = data();
            actual = patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=4,Components=1,FoldIDs=folds,MandatoryFeatures=12,ExcludedFeatures=4);
            testCase.verifyTrue(all(cellfun(@(v) ismember(12,v),actual.Intervals)));
            testCase.verifyFalse(any(cellfun(@(v) ismember(4,v),actual.Intervals)));
            testCase.verifyTrue(ismember(12,actual.SelectedIndices));
        end
        function preprocessingHappensBeforeRegionSelection(testCase)
            [X,y,folds] = data();
            prefix = @(~) patworks.preprocessing.MeanFilter(Window=3);
            actual = patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=4,Components=1,FoldIDs=folds,PreprocessingFactory=prefix);
            expected = patworks.Pipeline({patworks.preprocessing.MeanFilter(Window=3), ...
                patworks.preprocessing.IndexSelector(Features=actual.SelectedIndices), ...
                patworks.regression.PLS(NumComponents=1,Scale=false)});
            expected = expected.fit(X,y);
            testCase.verifyEqual(actual.BestEstimator.predict(X),expected.predict(X),AbsTol=1e-10);
        end
        function refitFalseReturnsNoFittedModel(testCase)
            [X,y,folds] = data();
            actual = patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=4,Components=1,FoldIDs=folds,Refit=false);
            testCase.verifyEmpty(actual.BestEstimator);
            testCase.verifyNotEmpty(actual.SelectedIndices);
        end
        function rejectsContradictoryVariablesAndChangedWidth(testCase)
            [X,y,folds] = data();
            testCase.verifyError(@() patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=4,Components=1,FoldIDs=folds,MandatoryFeatures=3,ExcludedFeatures=3), ...
                'patworks:modelSelection:IntervalFeatures');
            testCase.verifyError(@() patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=4,Components=1,FoldIDs=folds,ErrorAction="error", ...
                PreprocessingFactory=@(~) patworks.preprocessing.IndexSelector(Features=1:6)), ...
                'patworks:modelSelection:IntervalPreprocessingWidth');
        end
        function fittedSelectionSurvivesMatPersistence(testCase)
            [X,y,folds,Xtest] = data();
            actual = patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=4,Components=1,FoldIDs=folds);
            fitted = actual.BestEstimator;
            folder = fileparts(fileparts(mfilename('fullpath')));
            folder = fullfile(folder,'artifacts');
            file = [tempname(folder) '.mat'];
            testCase.addTeardown(@() delete(file));
            save(file,'fitted');
            restored = load(file,'fitted');
            testCase.verifyEqual(restored.fitted.predict(Xtest),fitted.predict(Xtest),AbsTol=1e-12);
        end
    end
end

function [X,y,folds,Xtest,ytest] = data()
    t = (1:36).';
    X = cos(pi*(t-.5)*(1:12)/36);
    y = 2*X(:,2)-.4*X(:,3)+.01*X(:,11);
    folds = mod(t-1,3)+1;
    tt = (1.5:3.1:34).';
    Xtest = cos(pi*(tt-.5)*(1:12)/36);
    ytest = 2*Xtest(:,2)-.4*Xtest(:,3)+.01*Xtest(:,11);
end
