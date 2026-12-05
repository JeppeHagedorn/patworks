classdef SkillRecipesTest < matlab.unittest.TestCase
    %SkillRecipesTest - Validate the portable skill's executable recipes
    methods (TestClassSetup)
        function addRecipeFolder(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root,'skills','patworks-matlab','scripts')));
        end
    end
    methods (Test)
        function basicRetainsTrainingOnlyStateAndModelPredictions(testCase)
            result=patworksRecipe("basic");
            snv=result.Pipeline.Steps{1};
            expected=mean(snv.transform(result.Inputs.X(result.TrainingRows,:)),1);
            testCase.verifyEqual(result.Pipeline.Steps{2}.Mean,expected,AbsTol=1e-12);
            testCase.verifyEqual(result.RawPredictFcn(result.Inputs.X(result.TestRows,:)), ...
                result.Prediction,AbsTol=1e-12);
            testCase.verifyEqual(result.Evaluation.RMSE,patworks.metrics.rmse( ...
                result.Inputs.y(result.TestRows,:),result.Prediction),AbsTol=1e-12);
            testCase.verifyEmpty(intersect(result.TrainingRows,result.TestRows));
        end
        function nestedSearchPreservesGroupsAndOnlySeesTrainingMetadata(testCase)
            result=patworksRecipe("nested");
            evaluation=result.Evaluation;
            expected=arrayfun(@(split) split.TrainIndices, ...
                evaluation.OuterSplits,'UniformOutput',false);
            seen=cellfun(@(search) search.SeenOriginalRows, ...
                evaluation.Searches,'UniformOutput',false);
            testCase.verifyEqual(seen(:),expected(:));
            testCase.verifyTrue(groupSafe(evaluation,result.Inputs.Groups));
            testCase.verifyEqual(evaluation.TestCounts,ones(36,1));
            testCase.verifyEqual(evaluation.PooledScore,patworks.metrics.rmse( ...
                result.Inputs.y,evaluation.OutOfFoldPredictions),AbsTol=1e-12);
            testCase.verifyTrue(result.Search.BestEstimator.IsFitted);
        end
        function contributionsPreserveAxisAndRecoverQAndT2(testCase)
            result=patworksRecipe("contributions");
            actual=result.Contributions;
            testCase.verifyEqual(actual.XAxis,result.Inputs.Metadata.XAxis(result.SelectedIndices));
            testCase.verifyEqual(actual.QAmplitude,result.Evaluation.ReconstructionResidual,AbsTol=2e-10);
            testCase.verifyEqual(sum(actual.QContributions,2),result.Evaluation.QResiduals,AbsTol=2e-10);
            testCase.verifyEqual(sum(actual.T2Contributions,2),result.Evaluation.HotellingT2,AbsTol=2e-10);
            testCase.verifyEqual(actual.Convention,"native");
            testCase.verifyFalse(result.Capabilities.SHAP);
        end
        function glswLearnsOnlyIndependentNuisanceStandards(testCase)
            result=patworksRecipe("glsw");
            refitted=fit(patworks.preprocessing.GLSW( ...
                Alpha=.2,NumComponents=2),1e6*result.Inputs.X(result.TrainingRows,:), ...
                Metadata=result.Inputs.FitMetadata);
            testCase.verifyEqual(refitted.transform(result.Inputs.X(result.TestRows,:)), ...
                result.FilteredTest,AbsTol=2e-10);
            testCase.verifyEqual(result.Filter.NumNuisanceRows,size(result.Inputs.Nuisance,1));
            testCase.verifyLessThanOrEqual(size(result.Filter.Basis,2),2);
            testCase.verifyEqual(result.FilteredTest,result.Evaluation.LowRankApplication,AbsTol=1e-12);
        end
        function uncertaintyUsesExactCalibrationQuantileAndProperTraining(testCase)
            result=patworksRecipe("uncertainty");
            model=result.Pipeline;
            scores=sort(abs(result.Inputs.y(result.CalibrationRows,:)- ...
                model.predict(result.Inputs.X(result.CalibrationRows,:))));
            rank=ceil((numel(result.CalibrationRows)+1)*.8);
            testCase.verifyEqual(result.Evaluation.IntervalInfo.QuantileRank,rank);
            testCase.verifyEqual(result.Evaluation.Upper-result.Prediction, ...
                repmat(scores(rank,:),numel(result.TestRows),1),AbsTol=2e-11);
            testCase.verifyEqual(model.FittedEstimator.Steps{1}.Mean, ...
                mean(result.Inputs.X(result.TrainingRows,:),1),AbsTol=1e-12);
            testCase.verifyEmpty(intersect(result.TrainingRows,result.CalibrationRows));
            testCase.verifyEmpty(intersect(result.TestRows,[result.TrainingRows;result.CalibrationRows]));
        end
        function calibrationResponsesCannotTrainTheConformalPointModel(testCase)
            result=patworksRecipe("uncertainty");
            model=patworks.regression.SplitConformalRegressor( ...
                result.Pipeline.Estimator,Coverage=.8);
            changed=model.fitCalibration(result.Inputs.X(result.TrainingRows,:), ...
                result.Inputs.y(result.TrainingRows,:), ...
                result.Inputs.X(result.CalibrationRows,:), ...
                result.Inputs.y(result.CalibrationRows,:)+100);
            testCase.verifyEqual(changed.predict(result.Inputs.X(result.TestRows,:)), ...
                result.Prediction,AbsTol=1e-12);
            testCase.verifyNotEqual(changed.CalibrationScores,result.Pipeline.CalibrationScores);
        end
        function schemaExplicitlyReordersPredictionSpectra(testCase)
            result=patworksRecipe("schema");
            testCase.verifyEqual(result.Prediction,result.Evaluation.OrderedPrediction,AbsTol=1e-12);
            testCase.verifyEqual(result.RawPredictFcn(result.Inputs.PermutedTest), ...
                result.Prediction,AbsTol=1e-12);
            testCase.verifyEqual(result.Pipeline.Steps{1}.Schema.FeatureNames, ...
                result.Inputs.Metadata.FeatureNames);
            testCase.verifyFalse(result.Capabilities.UnitConversion);
        end
        function svmCapabilityIsExplicitEvenWhenUnavailable(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            result=patworksRecipe("svm");
            [available,reason]=patworks.compose.MatlabEstimator.isAvailable();
            testCase.verifyTrue(result.Capabilities.RequiresStatistics);
            testCase.verifyFalse(result.Capabilities.SHAP);
            testCase.verifyFalse(result.Capabilities.Native);
            testCase.verifyTrue(svmContract(result,available,reason));
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function nativeRecipesLeaveCallerStateUnchanged(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            originalPath=path; originalFolder=pwd;
            figures=findall(groot,'Type','figure');
            results=runNativeRecipes();
            testCase.verifyTrue(all(cellfun(@(result) result.Status=="passed",results)));
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
            testCase.verifyEqual(path,originalPath);
            testCase.verifyEqual(pwd,originalFolder);
            testCase.verifyEqual(findall(groot,'Type','figure'),figures);
        end
        function unknownRecipeHasAnActionableError(testCase)
            testCase.verifyError(@() patworksRecipe("invented-shap"), ...
                'patworks:skill:UnknownRecipe');
        end
    end
end

function safe=groupSafe(evaluation,groups)
    safe=true;
    for fold=1:numel(evaluation.OuterSplits)
        outer=evaluation.OuterSplits(fold);
        safe=safe && isempty(intersect(groups(outer.TrainIndices),groups(outer.TestIndices)));
        inner=evaluation.InnerSplitsOriginal{fold};
        for index=1:numel(inner)
            safe=safe && isempty(intersect(groups(inner(index).TrainIndices), ...
                groups(inner(index).TestIndices)));
        end
    end
end

function okay=svmContract(result,available,reason)
    if available
        prediction=result.RawPredictFcn(result.Inputs.X(result.TestRows,:));
        okay=result.Status=="passed" && result.Pipeline.IsFitted && ...
            isequal(prediction,result.Prediction) && all(isfinite(prediction),'all') && ...
            result.Pipeline.Steps{end}.Backend=="fitrsvm";
    else
        okay=result.Status=="skipped" && result.Reason==reason && ...
            isempty(result.Pipeline) && isempty(result.RawPredictFcn);
    end
end

function results=runNativeRecipes()
    names=["basic","nested","contributions","glsw","uncertainty","schema"];
    results=cell(size(names));
    for index=1:numel(names), results{index}=patworksRecipe(names(index)); end
end
