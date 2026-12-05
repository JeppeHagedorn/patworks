classdef SkillPriorityRecipesTest < matlab.unittest.TestCase
    %SkillPriorityRecipesTest - Exercise the skill's 0.5 native workflows
    methods (TestClassSetup)
        function addRecipeFolder(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root,'skills','patworks-matlab','scripts')));
        end
    end
    methods (Test)
        function explanationsConserveModelPredictionsWithinTheirBudgets(testCase)
            result=patworksRecipe("explain");
            local=result.Explanations.Local;
            importance=result.Explanations.Permutation;
            testCase.verifyEqual(local.BaseValue+sum(local.Values,2), ...
                local.Prediction,AbsTol=2e-10);
            testCase.verifyEqual(local.Prediction,result.RawPredictFcn( ...
                result.Inputs.X(result.QueryRows,:)),AbsTol=1e-12);
            testCase.verifyEqual(importance.BaselineScore,result.Evaluation.RMSE,AbsTol=1e-12);
            testCase.verifyEqual(result.Pipeline.Steps{1}.Mean, ...
                mean(result.Inputs.X(result.TrainingRows,:),1),AbsTol=1e-12);
            testCase.verifyEqual([local.Work.Fits importance.Work.Fits],[0 0]);
            testCase.verifyLessThanOrEqual(local.Work.PredictionRows,local.Work.MaxEvaluations);
            testCase.verifyLessThanOrEqual(importance.Work.PredictionRows,importance.Work.MaxEvaluations);
            testCase.verifyTrue(all(ismember(result.BackgroundRows,result.TrainingRows)));
            testCase.verifyTrue(result.Capabilities.SHAP);
            testCase.verifyTrue(result.Capabilities.RecipeScoped);
        end
        function nativeDoePredictsKnownInteractionTruthAtNewPhysicalRuns(testCase)
            result=patworksRecipe("doe");
            z=result.Inputs.X;
            truth=2+3*z(:,1)-4*z(:,2)+5*z(:,1).*z(:,2);
            testCase.verifyEqual(result.Inputs.y,truth,AbsTol=1e-12);
            testCase.verifyEqual(result.Model.Coefficients,[2;3;-4;5],AbsTol=1e-12);
            testCase.verifyEqual(result.Prediction,truth(result.TestRows),AbsTol=1e-12);
            testCase.verifyEqual(result.RawPredictFcn( ...
                result.Inputs.Runs(result.TestRows,:)),result.Prediction,AbsTol=1e-12);
            testCase.verifyEqual(numel(unique(result.Plan.RunIDs)),numel(result.TrainingRows));
            testCase.verifyEmpty(intersect(result.TrainingRows,result.TestRows));
            testCase.verifyFalse(result.Capabilities.RequiresStatistics);
            testCase.verifyTrue(result.Capabilities.GeneralDOE);
        end
        function monitoringComparesFutureRowsAgainstUnchangedCalibration(testCase)
            result=patworksRecipe("monitoring");
            monitor=result.Monitor;
            processed=monitor.Preprocessing.transform(result.Inputs.X(result.TrainingRows,:));
            testCase.verifyEqual(monitor.ReferenceMean,mean(processed,1),AbsTol=1e-12);
            testCase.verifyEqual(result.Evaluation.ReferenceReplay.PSI,zeros(1,size(processed,2)),AbsTol=1e-12);
            incoming=monitor.Preprocessing.transform(result.Inputs.X(result.TestRows,:));
            expected=(mean(incoming,1)-monitor.ReferenceMean)./monitor.ReferenceScale;
            testCase.verifyEqual(result.Evaluation.Future.StandardizedMeanShift,expected,AbsTol=1e-12);
            testCase.verifyEqual(monitor.ReferenceMean,result.Evaluation.ReferenceMeanBefore);
            testCase.verifyEqual(result.Evaluation.Future.Samples,numel(result.TestRows));
            testCase.verifyEmpty(result.Pipeline);
            testCase.verifyEmpty(result.RawPredictFcn);
        end
        function stabilityUsesWholeTrainingGroupsAndHonestFrequencies(testCase)
            result=patworksRecipe("stability");
            evidence=result.Stability;
            expected=mean(double(evidence.Supports(evidence.ValidResamples,:)),1);
            testCase.verifyEqual(evidence.SelectionFrequency,expected,AbsTol=1e-12);
            testCase.verifyTrue(wholeTrainingGroups(evidence.TrainIndices, ...
                result.Inputs.Groups,result.TrainingRows));
            testCase.verifyEmpty(intersect(vertcat(evidence.TrainIndices{:}),result.TestRows));
            testCase.verifyEqual(result.RawPredictFcn( ...
                result.Inputs.X(result.TestRows,:)),result.Prediction,AbsTol=1e-12);
        end
        function multiintervalRefitRetainsRawAxesAndAnIndependentHoldout(testCase)
            result=patworksRecipe("multiinterval"); search=result.Search;
            expected=unique([search.Intervals{search.SelectedIntervalIndices}]);
            testCase.verifyEqual(search.SelectedIndices,expected(:));
            testCase.verifyLessThanOrEqual(search.EvaluatedCandidates,search.MaxCandidates);
            metadata=result.Pipeline.Steps{1}.transformMetadata(result.Inputs.Metadata);
            testCase.verifyEqual(metadata.XAxis, ...
                result.Inputs.Metadata.XAxis(search.SelectedIndices));
            testCase.verifyEqual(result.RawPredictFcn( ...
                result.Inputs.X(result.TestRows,:)),result.Prediction,AbsTol=1e-12);
            testCase.verifyEqual(result.Evaluation.RMSE,patworks.metrics.rmse( ...
                result.Inputs.y(result.TestRows),result.Prediction),AbsTol=1e-12);
            testCase.verifyEmpty(intersect(result.TrainingRows,result.TestRows));
        end
        function nativeTensorInferenceRecoversKnownUnseenBatches(testCase)
            result=patworksRecipe("multiway");
            expected=result.Inputs.Tensor(:,:,result.TestRows);
            testCase.verifyEqual(result.Reconstruction,expected,AbsTol=1e-10);
            testCase.verifyEqual(result.Model.reconstruct(), ...
                result.Inputs.Tensor(:,:,result.TrainingRows),AbsTol=1e-10);
            testCase.verifySize(result.Scores,[numel(result.TestRows),1]);
            testCase.verifyEqual(result.Model.SampleMode,3);
            testCase.verifyEqual(result.Model.Factors,result.Evaluation.FactorsBefore);
            testCase.verifyEmpty(result.Pipeline);
            testCase.verifyEmpty(result.RawPredictFcn);
            testCase.verifyLessThan(result.Evaluation.ReconstructionRMSE,1e-10);
        end
        function priorityRecipesPreserveTheCallerSession(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            originalPath=path; originalFolder=pwd;
            figures=findall(groot,'Type','figure');
            results=priorityRecipes();
            testCase.verifyTrue(all(cellfun(@(r) r.Status=="passed",results)));
            testCase.verifyTrue(all(cellfun(@(r) r.Capabilities.RecipeScoped,results)));
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
            testCase.verifyEqual(path,originalPath);
            testCase.verifyEqual(pwd,originalFolder);
            testCase.verifyEqual(findall(groot,'Type','figure'),figures);
        end
    end
end

function result=wholeTrainingGroups(resamples,groups,training)
    result=true; groups=groups(:);
    for index=1:numel(resamples)
        rows=resamples{index};
        expected=find(ismember(groups,unique(groups(rows))));
        result=result && all(ismember(rows,training)) && isequal(sort(rows),expected);
    end
end

function results=priorityRecipes()
    names=["explain","doe","monitoring","stability","multiinterval","multiway"];
    results=cell(size(names));
    for index=1:numel(names), results{index}=patworksRecipe(names(index)); end
end
