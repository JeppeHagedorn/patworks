classdef FoldPLSSelectorTest < matlab.unittest.TestCase
    %FoldPLSSelectorTest - Verify training-only PLS variable selection

    properties (TestParameter)
        method = struct('vip',"vip",'sr',"sr")
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function selectivityRatioCentresRawSpectra(testCase)
            % Centring is a no-op on centred data and changes raw-spectrum ratios.
            stream = RandStream('mt19937ar','Seed',41);
            X = 5 + rand(stream,30,12); y = X(:,3) - X(:,7) + 0.01*randn(stream,30,1);
            Xc = X - mean(X,1);
            model = patworks.regression.PLS(NumComponents=2).fit(Xc,y);
            centred = fit(patworks.featureSelection.SRSelector(model),Xc);
            raw = fit(patworks.featureSelection.SRSelector(model),X);
            testCase.verifyEqual(raw.FeatureScores,centred.FeatureScores,RelTol=1e-10);
            uncentred = fit(patworks.featureSelection.SRSelector(model,Center=false),X);
            testCase.verifyGreaterThan(nnz(uncentred.FeatureScores>1),nnz(centred.FeatureScores>1));
        end

        function matchesManualTrainingOnlySelection(testCase,method)
            [X,y] = regressionData();
            template = foldSelector(method);
            [actual,fitted] = template.fitTransform(X,y);
            model = supportModel().fit(X,y);
            expected = originalSelector(method,model).fit(X);

            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEmpty(template.Model);
            testCase.verifyEqual(fitted.Model.Coef,model.Coef,AbsTol=0);
            testCase.verifyEqual(fitted.Model.XScores,model.XScores,AbsTol=0);
            testCase.verifyEqual(fitted.FeatureScores,expected.FeatureScores,AbsTol=0);
            testCase.verifyEqual(fitted.getSupport(),expected.getSupport());
            testCase.verifyEqual(actual,expected.transform(X),AbsTol=0);
        end

        function selectsNamesAxesAndInverseColumns(testCase,method)
            X = [-1 0;0 -1;1 0;0 1];
            fitted = patworks.featureSelection.FoldPLSSelector( ...
                Method=method,Threshold=1,ModelFactory=@() ...
                patworks.regression.PLS(NumComponents=1,Scale=false));
            fitted = fitted.fit(X,2*X(:,1));
            metadata = fitted.transformMetadata(struct('XAxis',[900 1200], ...
                'FeatureNames',["signal","noise"],'Batch',"training"));

            testCase.verifyEqual(fitted.getSupport(),[true false]);
            testCase.verifyEqual(fitted.getSupport(Indices=true),1);
            testCase.verifyEqual(fitted.getFeatureNamesOut(),"x0");
            testCase.verifyEqual(fitted.getFeatureNamesOut(["a" "b"]),"a");
            testCase.verifyEqual(metadata.XAxis,900);
            testCase.verifyEqual(metadata.FeatureNames,"signal");
            testCase.verifyEqual(metadata.Batch,"training");
            testCase.verifyEqual(fitted.inverseTransform([3;5]),[3 0;5 0]);
        end

        function cvMatchesExplicitSupportingSelectionAndFinalFits(testCase,method)
            [X,y,folds] = regressionData();
            template = predictionPipeline(method,0);
            actual = patworks.modelSelection.crossValidate( ...
                template,X,y,FoldIDs=folds,Scoring='rmse',ReturnModels=true);
            rows = folds~=1;
            preprocessing = patworks.preprocessing.StandardScaler(WithStd=false);
            [training,preprocessing] = preprocessing.fitTransform(X(rows,:));
            supporting = supportModel().fit(training,y(rows));
            selector = originalSelector(method,supporting,0).fit(training);
            final = patworks.regression.PLS(NumComponents=1,Scale=false);
            final = final.fit(selector.transform(training),y(rows));
            expected = final.predict(selector.transform(preprocessing.transform(X(~rows,:))));

            testCase.verifyEqual(actual.SplitPredictions{1},expected,AbsTol=2e-13);
            testCase.verifyEqual(actual.FittedModels{1}.Steps{2}.Model.Coef, ...
                supporting.Coef,AbsTol=0);
            testCase.verifyEqual(size(actual.FittedModels{1}.Steps{2}.Model.XScores,1), ...
                nnz(rows));
            testCase.verifyEqual(size(actual.FittedModels{1}.Steps{3}.XScores,1), ...
                nnz(rows));
            testCase.verifyEqual(actual.FittedModels{1}.Steps{2}.Model.NumFeaturesIn, ...
                size(X,2));
            testCase.verifyEqual(actual.FittedModels{1}.Steps{3}.NumFeaturesIn, ...
                actual.FittedModels{1}.Steps{2}.NumFeaturesOut);
        end

        function heldoutValuesCannotChangeTrainingFits(testCase,method)
            [X,y] = regressionData();
            split = struct('TrainIndices',(1:16).','TestIndices',(17:24).');
            first = patworks.modelSelection.crossValidate( ...
                predictionPipeline(method,0),X,y,Splits=split, ...
                Scoring='rmse',ReturnModels=true);
            changedX = X;
            changedY = y;
            changedX(17:24,:) = 1000+3*changedX(17:24,:);
            changedY(17:24,:) = 500-changedY(17:24,:);
            second = patworks.modelSelection.crossValidate( ...
                predictionPipeline(method,0),changedX,changedY,Splits=split, ...
                Scoring='rmse',ReturnModels=true);

            testCase.verifyEqual(first.FittedModels{1}.Steps{1}.Mean, ...
                second.FittedModels{1}.Steps{1}.Mean,AbsTol=0);
            testCase.verifyEqual(first.FittedModels{1}.Steps{2}.Model.Coef, ...
                second.FittedModels{1}.Steps{2}.Model.Coef,AbsTol=0);
            testCase.verifyEqual(first.FittedModels{1}.Steps{2}.getSupport(), ...
                second.FittedModels{1}.Steps{2}.getSupport());
            testCase.verifyEqual(first.FittedModels{1}.Steps{3}.Coef, ...
                second.FittedModels{1}.Steps{3}.Coef,AbsTol=0);
            testCase.verifyNotEqual(first.FoldScores,second.FoldScores);
        end

        function supportsMultipleRegressionResponses(testCase,method)
            [X,y] = regressionData();
            responses = [y,2*X(:,2)-X(:,4)];
            fitted = foldSelector(method).fit(X,responses);
            supporting = supportModel().fit(X,responses);
            expected = originalSelector(method,supporting).fit(X);

            testCase.verifyEqual(fitted.Model.NumResponses,2);
            testCase.verifyEqual(fitted.FeatureScores,expected.FeatureScores,AbsTol=0);
            testCase.verifyEqual(fitted.getSupport(),expected.getSupport());
        end

        function acceptsRowVectorForSingleResponse(testCase,method)
            [X,y] = regressionData();
            row = foldSelector(method).fit(X,y.');
            column = foldSelector(method).fit(X,y);

            testCase.verifyEqual(row.FeatureScores,column.FeatureScores,AbsTol=0);
            testCase.verifyEqual(row.Model.Coef,column.Model.Coef,AbsTol=0);
        end

        function supportsClassificationSupportingModels(testCase,method)
            [X,y] = regressionData();
            labels = repmat("low",size(y));
            labels(y>median(y)) = "high";
            template = patworks.featureSelection.FoldPLSSelector( ...
                Method=method,Threshold=0,ModelFactory=@() ...
                patworks.classification.PLSDA(NumComponents=2,Scale=false));
            fitted = template.fit(X,labels);
            expected = originalSelector(method,fitted.Model,0).fit(X);

            testCase.verifyClass(fitted.Model,'patworks.classification.PLSDA');
            testCase.verifyEqual(fitted.Model.Classes,["high";"low"]);
            testCase.verifyEqual(fitted.FeatureScores,expected.FeatureScores,AbsTol=0);
            testCase.verifyEqual(fitted.getSupport(),expected.getSupport());
        end

        function searchRefitsSupportingAndPredictionModelsOnCalibrationRows(testCase,method)
            [X,y,folds] = regressionData();
            candidates = struct('Threshold',{0,.25},'Method',{method,method});
            actual = patworks.modelSelection.gridSearch( ...
                @candidatePipeline,candidates,X,y,FoldIDs=folds,Scoring='rmse');
            expected = candidatePipeline(actual.BestParameters).fit(X,y);

            testCase.verifyTrue(actual.BestEstimator.IsFitted);
            testCase.verifyEqual(actual.Results.Status,["passed";"passed"]);
            testCase.verifyEqual(size(actual.BestEstimator.Steps{2}.Model.XScores,1), ...
                size(X,1));
            testCase.verifyEqual(actual.BestEstimator.predict(X), ...
                expected.predict(X),AbsTol=0);
            testCase.verifyEqual(actual.BestEstimator.Steps{2}.getSupport(), ...
                expected.Steps{2}.getSupport());
        end

        function fittedSelectorPersistsWithoutRefitting(testCase,method)
            [X,y] = regressionData();
            fitted = foldSelector(method).fit(X,y);
            restored = persisted(fitted);

            testCase.verifyEqual(restored.transform(X),fitted.transform(X),AbsTol=0);
            testCase.verifyEqual(restored.Model.Coef,fitted.Model.Coef,AbsTol=0);
            testCase.verifyEqual(restored.FeatureScores,fitted.FeatureScores,AbsTol=0);
            testCase.verifyTrue(restored.IsFitted);
        end

        function refittingConstructsNewSupportingState(testCase,method)
            [X,y] = regressionData();
            first = foldSelector(method).fit(X,y);
            second = first.fit(X(1:16,:),y(1:16,:));
            expected = foldSelector(method).fit(X(1:16,:),y(1:16,:));

            testCase.verifyEqual(size(first.Model.XScores,1),24);
            testCase.verifyEqual(size(second.Model.XScores,1),16);
            testCase.verifyEqual(second.FeatureScores,expected.FeatureScores,AbsTol=0);
            testCase.verifyEqual(second.Model.Coef,expected.Model.Coef,AbsTol=0);
        end

        function rejectsPreviouslyFittedPipelineTemplates(testCase,method)
            [X,y,folds] = regressionData();
            fittedSelection = foldSelector(method).fit(X,y);
            pipeline = patworks.Pipeline({fittedSelection, ...
                patworks.regression.PLS(NumComponents=1)});

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                pipeline,X,y,FoldIDs=folds), ...
                'patworks:modelSelection:FittedTemplate');
        end

        function requiresTrainingResponses(testCase)
            testCase.verifyError(@() foldSelector("vip").fit(ones(4,2)), ...
                'patworks:featureSelection:MissingResponse');
        end

        function rejectsInvalidResponseRows(testCase)
            testCase.verifyError(@() foldSelector("vip").fit(ones(4,2),[1;2;3]), ...
                'patworks:regression:ResponseSize');
        end

        function rejectsInvalidMultiresponseRows(testCase)
            testCase.verifyError(@() foldSelector("vip").fit(ones(4,2),ones(3,2)), ...
                'patworks:regression:ResponseSize');
        end

        function rejectsSupportingFactoryThatRequiresInputs(testCase)
            testCase.verifyError(@() ...
                patworks.featureSelection.FoldPLSSelector(ModelFactory=@(x) x), ...
                'patworks:featureSelection:InvalidModelFactory');
        end

        function rejectsUnsupportedSupportingModel(testCase)
            selector = patworks.featureSelection.FoldPLSSelector( ...
                ModelFactory=@() patworks.decomposition.PCA());
            testCase.verifyError(@() selector.fit(ones(4,2),(1:4).'), ...
                'patworks:featureSelection:InvalidSupportingModel');
        end

        function rejectsFittedSupportingFactoryResult(testCase)
            [X,y] = regressionData();
            model = supportModel().fit(X,y);
            selector = patworks.featureSelection.FoldPLSSelector( ...
                ModelFactory=@() model);
            testCase.verifyError(@() selector.fit(X,y), ...
                'patworks:featureSelection:FittedSupportingModel');
        end

        function rejectsSupportingPipelineFactoryResult(testCase)
            selector = patworks.featureSelection.FoldPLSSelector( ...
                ModelFactory=@() predictionPipeline("vip",0));
            testCase.verifyError(@() selector.fit(ones(4,2),(1:4).'), ...
                'patworks:featureSelection:InvalidSupportingModel');
        end

        function supportModelValueMatchesTheFactory(testCase,method)
            % SupportModel= gives the selection of the same model made by a
            % factory, and selectors with equal models are equal values.
            [X,y] = regressionData();
            byValue = patworks.featureSelection.FoldPLSSelector( ...
                Method=method,Threshold=1,SupportModel=supportModel());
            testCase.verifyEmpty(byValue.ModelFactory);
            testCase.verifyEqual(byValue.SupportModel,supportModel());
            testCase.verifyTrue(isequal(byValue,patworks.featureSelection.FoldPLSSelector( ...
                Method=method,Threshold=1,SupportModel=supportModel())));
            fittedValue = byValue.fit(X,y);
            fittedFactory = foldSelector(method).fit(X,y);
            testCase.verifyEqual(fittedValue.FeatureScores,fittedFactory.FeatureScores,AbsTol=0);
            testCase.verifyEqual(fittedValue.getSupport(),fittedFactory.getSupport());
            testCase.verifyEqual(fittedValue.Model.Coef,fittedFactory.Model.Coef,AbsTol=0);
            testCase.verifyEqual(fittedValue.SupportModel,supportModel(),'The template stays unfitted.');
            % In cross-validation it is refitted in every fold, as the factory.
            [~,~,folds] = regressionData();
            template = patworks.Pipeline({byValue,patworks.regression.PLS(NumComponents=1,Scale=false)});
            reference = patworks.Pipeline({foldSelector(method),patworks.regression.PLS(NumComponents=1,Scale=false)});
            cv = patworks.modelSelection.crossValidate(template,X,y,FoldIDs=folds,NJobs=1);
            expected = patworks.modelSelection.crossValidate(reference,X,y,FoldIDs=folds,NJobs=1);
            testCase.verifyEqual(cv.FoldScores,expected.FoldScores,AbsTol=0);
        end

        function rejectsInvalidSupportModel(testCase)
            [X,y] = regressionData();
            testCase.verifyError(@() patworks.featureSelection.FoldPLSSelector( ...
                ModelFactory=@supportModel,SupportModel=supportModel()), ...
                'patworks:featureSelection:InvalidModelFactory');
            testCase.verifyError(@() patworks.featureSelection.FoldPLSSelector( ...
                SupportModel=supportModel().fit(X,y)), ...
                'patworks:featureSelection:InvalidSupportingModel');
            testCase.verifyError(@() patworks.featureSelection.FoldPLSSelector(SupportModel=3), ...
                'patworks:featureSelection:InvalidSupportingModel');
            testCase.verifyError(@() patworks.featureSelection.FoldPLSSelector(ModelFactory="PLS"), ...
                'patworks:featureSelection:InvalidModelFactory');
            selector = patworks.featureSelection.FoldPLSSelector( ...
                SupportModel=patworks.decomposition.PCA());
            testCase.verifyError(@() selector.fit(ones(4,2),(1:4).'), ...
                'patworks:featureSelection:InvalidSupportingModel');
            % The default is still the factory of a 2-LV PLS.
            default = patworks.featureSelection.FoldPLSSelector();
            testCase.verifyEmpty(default.SupportModel);
            testCase.verifyClass(default.ModelFactory(),'patworks.regression.PLS');
        end

        function unfittedTransformIsRejected(testCase)
            testCase.verifyError(@() foldSelector("vip").transform(ones(4,2)), ...
                'patworks:estimator:NotFitted');
        end

        function infiniteThresholdPreservesEmptySelectionBehavior(testCase)
            [X,y] = regressionData();
            fitted = patworks.featureSelection.FoldPLSSelector(Threshold=Inf).fit(X,y);

            testCase.verifyEqual(fitted.getSupport(),false(1,size(X,2)));
            testCase.verifyWarning(@() fitted.transform(X), ...
                'patworks:featureSelection:NoFeaturesSelected');
        end
    end
end

function [X,y,folds] = regressionData()
    coordinate = (1:24).';
    X = [sin(coordinate/3),cos(coordinate/4),sin(coordinate/7), ...
        cos(coordinate/2),sin(coordinate/5),coordinate/24];
    y = 2*X(:,1)-X(:,2)+.25*X(:,3);
    folds = mod(coordinate-1,3)+1;
end

function model = supportModel()
    model = patworks.regression.PLS(NumComponents=2,Scale=false);
end

function selector = foldSelector(method)
    % Threshold=1 is VIP's default; "sr" has no default cut-off.
    selector = patworks.featureSelection.FoldPLSSelector( ...
        Method=method,Threshold=1,ModelFactory=@supportModel);
end

function selector = originalSelector(method,model,threshold)
    if nargin<3, threshold=1; end
    if method=="vip"
        selector = patworks.featureSelection.VIPSelector(model,Threshold=threshold);
    else
        selector = patworks.featureSelection.SRSelector(model,Threshold=threshold);
    end
end

function pipeline = predictionPipeline(method,threshold)
    selector = patworks.featureSelection.FoldPLSSelector( ...
        Method=method,Threshold=threshold,ModelFactory=@supportModel);
    pipeline = patworks.Pipeline({ ...
        patworks.preprocessing.StandardScaler(WithStd=false),selector, ...
        patworks.regression.PLS(NumComponents=1,Scale=false)});
end

function pipeline = candidatePipeline(parameters)
    pipeline = predictionPipeline(parameters.Method,parameters.Threshold);
end

function restored = persisted(fitted)
    path = [tempname '.mat'];
    cleanup = onCleanup(@() delete(path));
    save(path,'fitted');
    loaded = load(path,'fitted');
    restored = loaded.fitted;
end
