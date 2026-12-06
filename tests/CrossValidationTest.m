classdef CrossValidationTest < matlab.unittest.TestCase
    %CrossValidationTest - Verify fold-local fitting and out-of-fold ordering

    properties (TestParameter)
        labelKind = struct('numeric',"numeric",'integer',"integer",'logical',"logical", ...
            'string',"string",'cellstr',"cellstr",'categorical',"categorical")
    end

    methods (Test)
        function directRegressionMatchesIndependentManualFits(testCase)
            [X,y,ids] = CrossValidationTest.example();
            template = patworks.regression.PLS(NumComponents=2);
            expected = CrossValidationTest.manual(template,X,y,ids);

            result = patworks.modelSelection.crossValidate( ...
                template,X,y,FoldIDs=ids.',ReturnIndices=true,Scoring="model");

            testCase.verifyEqual(result.FoldIDs,ids);
            testCase.verifyEqual(result.FoldValues,[10;20;30]);
            testCase.verifyEqual(result.OutOfFoldPredictions,expected.Predictions,AbsTol=1e-12);
            testCase.verifyEqual(result.FoldScores,expected.Scores,AbsTol=1e-12);
            testCase.verifyEqual(result.TrainIndices,expected.TrainIndices);
            testCase.verifyEqual(result.TestIndices,expected.TestIndices);
            testCase.verifyEmpty(result.FittedModels);
            testCase.verifyClass(result.FittedModels,'cell');
            testCase.verifyFalse(template.IsFitted);
        end

        function preprocessingLearnsEachTrainingFoldInsteadOfGlobalStatistics(testCase)
            [X,y,ids] = CrossValidationTest.example();
            template = patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2)});
            expected = CrossValidationTest.manual(template,X,y,ids);

            result = patworks.modelSelection.crossValidate( ...
                template,X,y,FoldIDs=ids,ReturnModels=true,ReturnIndices=true,Scoring="model");

            testCase.verifyEqual(result.OutOfFoldPredictions,expected.Predictions,AbsTol=1e-12);
            testCase.verifyEqual(result.FoldScores,expected.Scores,AbsTol=1e-12);
            first = result.FittedModels{1}.Steps{1};
            testCase.verifyEqual(first.Mean,mean(X(ids ~= 10,:),1),AbsTol=1e-12);
            testCase.verifyGreaterThan(norm(first.Mean-mean(X,1)),0.01);
            testCase.verifyEqual(first.NumFeaturesIn,size(X,2));
            testCase.verifyFalse(template.Steps{1}.IsFitted);
            testCase.verifyFalse(template.Steps{2}.IsFitted);
        end

        function forwardsObservedTrainingResponsesToSupervisedOSC(testCase)
            [X,y,ids] = CrossValidationTest.example();
            template = patworks.Pipeline({ ...
                patworks.preprocessing.OSC( ...
                    NumComponents=1,Method="fearn"), ...
                patworks.regression.PLS(NumComponents=2)});
            expected = CrossValidationTest.manual(template,X,y(:,1),ids);

            result = patworks.modelSelection.crossValidate( ...
                template,X,y(:,1),FoldIDs=ids,ReturnModels=true,Scoring="model");

            testCase.verifyEqual(result.OutOfFoldPredictions,expected.Predictions,AbsTol=1e-10);
            testCase.verifyEqual(result.FoldScores,expected.Scores,AbsTol=1e-10);
            testCase.verifyEqual(result.FittedModels{1}.Steps{1}.MeanY, ...
                mean(y(ids ~= 10,1)),AbsTol=1e-12);
            testCase.verifyEqual(result.FittedModels{1}.Steps{1}.MeanX, ...
                mean(X(ids ~= 10,:),1),AbsTol=1e-12);
        end

        function slicesEverySampleMetadataFieldAndKeepsStaticDataWhole(testCase)
            [X,y,ids] = CrossValidationTest.example();
            n = size(X,1);
            static = struct('StaticOffset',0.7,'StaticRows',n,'XExternal',X+500);
            samples = struct('Offsets',sin((1:n).')/4,'SampleIDs',(1:n).', ...
                'XSource',2*X+3,'Tensor',reshape(1:n*4,n,2,2), ...
                'SampleLabels',"sample"+string((1:n).'));
            template = patworks.Pipeline({support.CrossValidationMetadataStep(), ...
                patworks.regression.PLS(NumComponents=2)});
            expected = CrossValidationTest.manualMetadata(template,X,y,ids,static,samples);

            result = patworks.modelSelection.crossValidate(template,X,y,FoldIDs=ids, ...
                Metadata=static,SampleMetadata=samples,ReturnModels=true,ReturnIndices=true, ...
                Scoring="model");

            testCase.verifyEqual(result.OutOfFoldPredictions,expected.Predictions,AbsTol=1e-12);
            testCase.verifyEqual(result.FoldScores,expected.Scores,AbsTol=1e-12);
            step = result.FittedModels{1}.Steps{1};
            training = ids ~= 10;
            testCase.verifyEqual(step.FitCount,1);
            testCase.verifyEqual(step.Responses,y(training,:));
            testCase.verifyEqual(step.FitMetadata.Offsets,samples.Offsets(training,:));
            testCase.verifyEqual(step.FitMetadata.SampleIDs,samples.SampleIDs(training,:));
            testCase.verifyEqual(step.FitMetadata.SampleLabels,samples.SampleLabels(training,:));
            testCase.verifyEqual(step.FitMetadata.XSource,samples.XSource(training,:));
            testCase.verifyEqual(step.FitMetadata.Tensor,samples.Tensor(training,:,:));
            testCase.verifyEqual(step.FitMetadata.XExternal,static.XExternal);
            testCase.verifyEqual(step.FitMetadata.StaticOffset,static.StaticOffset);
        end

        function modelScoreKeepsMetadataInsideNestedWorkflows(testCase)
            [X,y,ids] = CrossValidationTest.example();
            inner = patworks.Pipeline({support.CrossValidationMetadataStep(), ...
                patworks.regression.PLS(NumComponents=2)});
            ensemble = patworks.regression.PredictionEnsemble({inner,inner});
            samples = struct('Offsets',sin(X(:,1)));
            weights = X(:,1);
            expected = patworks.modelSelection.crossValidate(inner,X,y,FoldIDs=ids, ...
                SampleMetadata=samples,SampleWeights=weights,Scoring="r2",NJobs=1);
            direct = patworks.modelSelection.crossValidate(ensemble,X,y,FoldIDs=ids, ...
                SampleMetadata=samples,SampleWeights=weights,Scoring="model",NJobs=1);
            nested = patworks.modelSelection.crossValidate(patworks.Pipeline({inner}), ...
                X,y,FoldIDs=ids,SampleMetadata=samples,SampleWeights=weights, ...
                Scoring="model",NJobs=1);
            testCase.verifyEqual(direct.FoldScores,expected.FoldScores,AbsTol=1e-12);
            testCase.verifyEqual(nested.FoldScores,expected.FoldScores,AbsTol=1e-12);
        end

        function preservesClassificationPredictionTypesAndOriginalRowOrder(testCase,labelKind)
            [X,labels,ids] = CrossValidationTest.classificationExample(labelKind);
            template = patworks.classification.PLSDA(NumComponents=2);
            expected = CrossValidationTest.manual(template,X,labels,ids);

            result = patworks.modelSelection.crossValidate( ...
                template,X,labels,FoldIDs=ids,ReturnModels=true);

            testCase.verifyClass(result.OutOfFoldPredictions,class(labels));
            testCase.verifyEqual(result.OutOfFoldPredictions,expected.Predictions);
            testCase.verifyEqual(result.FoldScores,expected.Scores,AbsTol=1e-12);
            testCase.verifySize(result.OutOfFoldPredictions,[size(X,1) 1]);
            testCase.verifySize(result.FoldScores,[3 1]);
            testCase.verifyEqual(numel(result.FittedModels),3);
        end

        function defaultScoreIsPooledRmsecvForRegressors(testCase)
            [X,y,ids] = CrossValidationTest.example();
            template = patworks.regression.PLS(NumComponents=2);

            result = patworks.modelSelection.crossValidate(template,X,y(:,1),FoldIDs=ids,NJobs=1);

            residual = result.OutOfFoldPredictions-y(:,1);
            testCase.verifyEqual(result.Scoring,"rmse");
            testCase.verifyEqual(result.Aggregation,"pooled");
            testCase.verifyEqual(result.Score,sqrt(mean(residual.^2)),AbsTol=1e-12);
            testCase.verifyEqual(result.Score,result.PooledScore);
            folds = unique(ids);
            perFold = zeros(numel(folds),1);
            for index = 1:numel(folds)
                perFold(index) = sqrt(mean(residual(ids == folds(index)).^2));
            end
            testCase.verifyEqual(result.FoldScores,perFold,AbsTol=1e-12);
            testCase.verifyEqual(result.MeanScore,mean(perFold),AbsTol=1e-12);
        end

        function explicitModelScoringKeepsMeanFoldAggregation(testCase)
            [X,y,ids] = CrossValidationTest.example();
            template = patworks.regression.PLS(NumComponents=2);
            expected = CrossValidationTest.manual(template,X,y,ids);

            result = patworks.modelSelection.crossValidate(template,X,y,FoldIDs=ids, ...
                Scoring="model",NJobs=1);
            meanFold = patworks.modelSelection.crossValidate(template,X,y,FoldIDs=ids, ...
                Aggregation="mean-fold",NJobs=1);

            testCase.verifyEqual(result.Aggregation,"mean-fold");
            testCase.verifyEqual(result.Score,mean(expected.Scores),AbsTol=1e-12);
            testCase.verifyEqual(meanFold.Scoring,"rmse");
            testCase.verifyEqual(meanFold.Score,meanFold.MeanScore);
            testCase.verifyError(@() patworks.modelSelection.crossValidate(template,X,y, ...
                FoldIDs=ids,Scoring="model",Aggregation="pooled"), ...
                'patworks:modelSelection:PooledModelScore');
        end

        function defaultScoreIsPooledAccuracyForClassifiers(testCase)
            [X,labels,ids] = CrossValidationTest.classificationExample("numeric");
            factory = @() patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.classification.PLSDA(NumComponents=2)});

            result = patworks.modelSelection.crossValidate(factory,X,labels,FoldIDs=ids,NJobs=1);

            testCase.verifyEqual(result.Scoring,"accuracy");
            testCase.verifyEqual(result.Aggregation,"pooled");
            testCase.verifyEqual(result.Score,mean(result.OutOfFoldPredictions == labels), ...
                AbsTol=1e-12);
        end

        function defaultRetentionFlagsReturnEmptyCellArrays(testCase)
            [X,y,ids] = CrossValidationTest.example();

            result = patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=2),X,y,FoldIDs=ids,ReturnIndices=false);

            testCase.verifyEmpty(result.FittedModels);
            testCase.verifyEmpty(result.TrainIndices);
            testCase.verifyEmpty(result.TestIndices);
            testCase.verifyClass(result.FittedModels,'cell');
            testCase.verifyClass(result.TrainIndices,'cell');
            testCase.verifyClass(result.TestIndices,'cell');
        end

        function nestedUnfittedPreprocessingPrefixMatchesManualFits(testCase)
            [X,y,ids] = CrossValidationTest.example();
            prefix = patworks.Pipeline({patworks.preprocessing.StandardScaler()});
            template = patworks.Pipeline({prefix, ...
                patworks.regression.PLS(NumComponents=2)});
            expected = CrossValidationTest.manual(template,X,y,ids);

            result = patworks.modelSelection.crossValidate( ...
                template,X,y,FoldIDs=ids,ReturnModels=true,Scoring="model");

            testCase.verifyEqual(result.OutOfFoldPredictions,expected.Predictions,AbsTol=1e-12);
            testCase.verifyEqual(result.FoldScores,expected.Scores,AbsTol=1e-12);
            testCase.verifyTrue(result.FittedModels{1}.Steps{1}.IsFitted);
            testCase.verifyFalse(template.Steps{1}.Steps{1}.IsFitted);
        end

        function classifierPipelineRetainsStringLabelsAndFoldScores(testCase)
            [X,labels,ids] = CrossValidationTest.classificationExample("string");
            template = patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.classification.PLSDA(NumComponents=2)});
            expected = CrossValidationTest.manual(template,X,labels,ids);

            result = patworks.modelSelection.crossValidate(template,X,labels,FoldIDs=ids);

            testCase.verifyClass(result.OutOfFoldPredictions,'string');
            testCase.verifyEqual(result.OutOfFoldPredictions,expected.Predictions);
            testCase.verifyEqual(result.FoldScores,expected.Scores,AbsTol=1e-12);
        end

        function rejectsFittedModelOrAnyFittedNestedStep(testCase)
            [X,y,ids] = CrossValidationTest.example();
            model = fit(patworks.regression.PLS(NumComponents=2),X,y);
            fittedScaler = fit(patworks.preprocessing.StandardScaler(),X);
            nested = patworks.Pipeline({patworks.Pipeline({fittedScaler}), ...
                patworks.regression.PLS(NumComponents=2)});

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=ids),'patworks:modelSelection:FittedTemplate');
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                nested,X,y,FoldIDs=ids),'patworks:modelSelection:FittedTemplate');
        end

        function rejectsInvalidEstimatorTerminals(testCase)
            [X,y,ids] = CrossValidationTest.example();
            pipeline = patworks.Pipeline({support.ContextStep()});

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                patworks.decomposition.PCA(NumComponents=2),X,y,FoldIDs=ids), ...
                'patworks:modelSelection:InvalidEstimator');
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                pipeline,X,y,FoldIDs=ids),'patworks:modelSelection:InvalidEstimator');
        end

        function rejectsSelectorRetainingAnAlreadyFittedPLSModel(testCase)
            [X,y,ids] = CrossValidationTest.example();
            calibration = fit(patworks.regression.PLS(NumComponents=2),X,y);
            template = patworks.Pipeline({ ...
                patworks.featureSelection.VIPSelector(calibration), ...
                patworks.regression.PLS(NumComponents=2)});

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                template,X,y,FoldIDs=ids),'patworks:modelSelection:FittedTemplate');
        end

        function rejectsMissingWrongLengthOrSingleFoldDefinitions(testCase)
            [X,y,ids] = CrossValidationTest.example();
            model = patworks.regression.PLS(NumComponents=2);

            testCase.verifyError(@() patworks.modelSelection.crossValidate(model,X,y), ...
                'patworks:modelSelection:InvalidFolds');
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=ids(1:end-1)),'patworks:modelSelection:InvalidFolds');
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=ones(size(ids))),'patworks:modelSelection:InvalidFolds');
        end

        function rejectsZeroAndFractionalFoldLabels(testCase)
            [X,y,ids] = CrossValidationTest.example();
            model = patworks.regression.PLS(NumComponents=2);

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=ids-10),'patworks:modelSelection:InvalidFolds');
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=ids+0.5),'patworks:modelSelection:InvalidFolds');
        end

        function rejectsOverlappingStaticAndSampleMetadataFields(testCase)
            [X,y,ids] = CrossValidationTest.example();

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(),X,y,FoldIDs=ids, ...
                Metadata=struct('Shared',7),SampleMetadata=struct('Shared',ones(size(X,1),1))), ...
                'patworks:modelSelection:MetadataOverlap');
        end

        function rejectsIncorrectSampleMetadataFirstDimensions(testCase)
            [X,y,ids] = CrossValidationTest.example();
            model = patworks.regression.PLS();

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=ids,SampleMetadata=struct('Rows',ones(size(X,1)-1,1))), ...
                'patworks:modelSelection:SampleMetadataSize');
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=ids,SampleMetadata=struct('Rows',1:size(X,1))), ...
                'patworks:modelSelection:SampleMetadataSize');
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=ids,SampleMetadata=struct('Rows',7)), ...
                'patworks:modelSelection:SampleMetadataSize');
        end

        function rejectsResponseRowMismatch(testCase)
            [X,y,ids] = CrossValidationTest.example();

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(),X,y(1:end-1,:),FoldIDs=ids), ...
                'patworks:modelSelection:ResponseSize');
        end
    end

    methods (Static, Access = private)
        function [X,y,ids] = example()
            sample = (1:12).';
            X = [sample sin(sample/2) cos(sample/3) sample.^2/20];
            y = [2*X(:,2)-0.1*sample+0.03*cos(sample), ...
                X(:,3)+0.05*sample+0.02*sin(sample)];
            ids = [30;10;20;10;30;20;20;30;10;20;10;20];
        end

        function [X,labels,ids] = classificationExample(kind)
            [~,~,ids] = CrossValidationTest.example();
            sample = (1:12).';
            classes = mod(sample-1,3)+1;
            X = [classes double(classes == 2) 0.01*sin(sample) 0.01*cos(sample)];
            names = ["amber";"blue";"crimson"];
            switch kind
                case "numeric"
                    labels = 10*classes;
                case "integer"
                    labels = int32(10*classes);
                case "logical"
                    labels = classes == 2;
                case "string"
                    labels = names(classes);
                case "cellstr"
                    labels = cellstr(names(classes));
                case "categorical"
                    labels = categorical(names(classes));
            end
        end

        function expected = manual(template,X,y,ids)
            folds = unique(ids);
            expected = struct('Predictions',[],'Scores',zeros(numel(folds),1), ...
                'TrainIndices',{cell(numel(folds),1)},'TestIndices',{cell(numel(folds),1)});
            for index = 1:numel(folds)
                training = ids ~= folds(index);
                testing = ids == folds(index);
                fitted = template.fit(X(training,:),y(training,:));
                predictions = fitted.predict(X(testing,:));
                if index == 1
                    if isnumeric(predictions) || islogical(predictions)
                        expected.Predictions = zeros(size(X,1),size(predictions,2),'like',predictions);
                    elseif isstring(predictions)
                        expected.Predictions = strings(size(X,1),1);
                    elseif iscell(predictions)
                        expected.Predictions = cell(size(X,1),1);
                    else
                        expected.Predictions = repmat(predictions(1),size(X,1),1);
                    end
                end
                expected.Predictions(testing,:) = predictions;
                expected.Scores(index) = fitted.score(X(testing,:),y(testing,:));
                expected.TrainIndices{index} = find(training);
                expected.TestIndices{index} = find(testing);
            end
        end

        function expected = manualMetadata(template,X,y,ids,static,samples)
            folds = unique(ids);
            expected = struct('Predictions',zeros(size(y)), ...
                'Scores',zeros(numel(folds),1));
            names = fieldnames(samples);
            for index = 1:numel(folds)
                training = ids ~= folds(index);
                testing = ids == folds(index);
                trainMetadata = static;
                testMetadata = static;
                for field = 1:numel(names)
                    value = samples.(names{field});
                    dimensions = repmat({':'},1,ndims(value));
                    dimensions{1} = training;
                    trainMetadata.(names{field}) = value(dimensions{:});
                    dimensions{1} = testing;
                    testMetadata.(names{field}) = value(dimensions{:});
                end
                fitted = template.fit(X(training,:),y(training,:),Metadata=trainMetadata);
                expected.Predictions(testing,:) = fitted.predict(X(testing,:),Metadata=testMetadata);
                expected.Scores(index) = fitted.score(X(testing,:),y(testing,:),Metadata=testMetadata);
            end
        end
    end
end
