classdef PreprocessingInspectorTest < matlab.unittest.TestCase
    %PreprocessingInspectorTest - Verify cumulative fitted preprocessing

    methods (Test)
        function excludesFinalModelAndSummarizesAllSplits(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();

            inspector = patworks.inspector.PreprocessingInspector( ...
                pipeline,X,(1:6).',XTest=X(1:2,:),XValidation=X(3:5,:));
            result = inspector.summary();

            testCase.verifyEqual(result.TotalSteps,3);
            testCase.verifyEqual(result.NumPreprocessingSteps,2);
            testCase.verifyEqual(result.NumExcludedSteps,1);
            testCase.verifyEqual(result.NumFeatures,4);
            testCase.verifyEqual(result.NumSamples,struct('train',6,'test',2,'val',3));
            testCase.verifyEqual([result.Steps.Type],["StandardScaler","IndexSelector"]);
            testCase.verifyEqual(result.Excluded.Type,"PCA");
            testCase.verifyEqual(inspector.NumFeatures,inspector.NumFeaturesIn);
            testCase.verifyEqual(inspector.Model.Steps,pipeline.Steps);
        end

        function returnsCumulativeDataWithoutRefittingTheScaler(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            future = X(1:3,:)+10;
            inspector = patworks.inspector.PreprocessingInspector( ...
                pipeline,X,XTest=future);
            expected = pipeline.Steps{1}.transform(future);

            states = inspector.getStepData("test");

            testCase.verifyEqual(numel(states),3);
            testCase.verifyEqual(states(1).X,future);
            testCase.verifyEqual(states(2).X,expected,AbsTol=1e-12);
            testCase.verifyEqual(states(3).X,expected(:,[1 3]),AbsTol=1e-12);
            testCase.verifyEqual(inspector.Pipeline.Steps{1}.Mean, ...
                pipeline.Steps{1}.Mean);
            testCase.verifyEqual(inspector.getPreprocessedData("test"), ...
                expected(:,[1 3]),AbsTol=1e-12);
        end

        function implicitAxesRestartAtOneAfterSelection(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            inspector = patworks.inspector.PreprocessingInspector(pipeline,X);

            states = inspector.getStepData();

            testCase.verifyEqual(inspector.Axis,1:4);
            testCase.verifyEqual(states(2).XAxis,1:4);
            testCase.verifyEqual(inspector.getPreprocessedXAxis(),[1 2]);
        end

        function explicitAxesAndMetadataFollowSelectorMasks(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            inspector = patworks.inspector.PreprocessingInspector( ...
                pipeline,X,Axis=[100 200 300 400],Metadata=struct('Batch',7));

            states = inspector.getStepData();

            testCase.verifyEqual(inspector.FeatureNames,[100 200 300 400]);
            testCase.verifyEqual(states(end).XAxis,[100 300]);
            testCase.verifyEqual(states(end).Metadata.XAxis,[100 300]);
            testCase.verifyEqual(states(end).Metadata.Batch,7);
        end

        function preprocessingTransformerRetainsFittedValues(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            inspector = patworks.inspector.PreprocessingInspector(pipeline,X);

            transformer = inspector.Transformer;

            testCase.verifyTrue(transformer.IsFitted);
            testCase.verifyEqual(transformer.transform(X), ...
                inspector.getPreprocessedData(),AbsTol=1e-12);
            testCase.verifyEqual(transformer.NumFeaturesIn,4);
            testCase.verifyEqual(transformer.NumFeaturesOut,2);
        end

        function acceptsOptionalMissingResponsesAndTextTargets(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            labels = ["a";"b";"c";"d";"e";"f"];

            inspector = patworks.inspector.PreprocessingInspector( ...
                pipeline,X,labels,XTest=X(1:2,:),YValidation=[8;9]);

            testCase.verifyEqual(inspector.Datasets.train.Y,labels);
            testCase.verifyEmpty(inspector.Datasets.test.Y);
            testCase.verifyFalse(isfield(inspector.Datasets,'val'));
        end

        function customStepNamesAreUsedInStepKeys(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            inspector = patworks.inspector.PreprocessingInspector( ...
                pipeline,X,StepNames=["center","keep","model"]);

            states = inspector.getStepData();

            testCase.verifyEqual([states.Name], ...
                ["raw","step_1_center","step_2_keep"]);
        end

        function permitsPipelineContainingOnlyPreprocessing(testCase)
            X = [1 3 2;2 2 5;3 8 1;4 5 3];
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler()}),X);

            inspector = patworks.inspector.PreprocessingInspector(pipeline,X);
            result = inspector.summary();

            testCase.verifyEqual(result.NumExcludedSteps,0);
            testCase.verifyEmpty(result.Excluded);
            testCase.verifyEqual(result.NumPreprocessingSteps,1);
        end

        function rejectsUnfittedAndModelOnlyPipelines(testCase)
            X = [1 2;3 4;5 6];
            unfitted = patworks.Pipeline({patworks.preprocessing.StandardScaler()});
            fitted = fit(patworks.Pipeline({ ...
                patworks.decomposition.PCA(NumComponents=1)}),X);

            testCase.verifyError(@() patworks.inspector.PreprocessingInspector( ...
                unfitted,X),'patworks:inspector:PipelineNotFitted');
            testCase.verifyError(@() patworks.inspector.PreprocessingInspector( ...
                fitted,X),'patworks:inspector:NoPreprocessingSteps');
        end

        function rejectsInconsistentDatasetsAndResponses(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();

            testCase.verifyError(@() patworks.inspector.PreprocessingInspector( ...
                pipeline,X,XTest=ones(2,3)), ...
                'patworks:inspector:FeatureMismatch');
            testCase.verifyError(@() patworks.inspector.PreprocessingInspector( ...
                pipeline,X,[1;2]),'patworks:inspector:TargetSize');
            testCase.verifyError(@() patworks.inspector.PreprocessingInspector( ...
                pipeline,X,Axis=[100 200]),'patworks:inspector:AxisSize');
        end

        function distinguishesMissingAndUnknownDatasets(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            inspector = patworks.inspector.PreprocessingInspector(pipeline,X);

            testCase.verifyError(@() inspector.getPreprocessedData("test"), ...
                'patworks:inspector:MissingDataset');
            testCase.verifyError(@() inspector.getStepData("unknown"), ...
                'patworks:inspector:InvalidDataset');
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function inspectClosesPreviousFiguresAndReturnsEveryStep(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            inspector = patworks.inspector.PreprocessingInspector(pipeline,X);
            testCase.addTeardown(@() inspector.closeFigures());

            previous = inspector.inspect(Visible="off",ColorBy=[]);
            figures = inspector.inspect(Visible="off",ColorBy="sample_index");

            testCase.verifyFalse(isgraphics(previous.raw));
            testCase.verifyTrue(isgraphics(figures.raw,'figure'));
            testCase.verifyTrue(isgraphics(figures.step_1_standardscaler,'figure'));
            testCase.verifyTrue(isgraphics(figures.step_2_indexselector,'figure'));
        end

        function theColourBarNamesWhatTheColoursShow(testCase)
            % It read "Reference Value" for a named response with a unit,
            % and also for the row number.
            [pipeline,X] = PreprocessingInspectorTest.example();
            y = (1:6).';
            named = struct('ResponseNames',["extract" "other"],'ResponseUnits',["% Plato" "g/L"]);
            cases = {named,"y","extract (% Plato)"
                struct('ResponseUnits',"% Plato"),"y","Reference Value (% Plato)"
                struct('ResponseNames',"extract",'ResponseUnits',""),"y","extract"
                struct(),"y","Reference Value"
                named,"sample_index","Sample index"
                named,struct('train',y),"Reference Value"};
            for k = 1:size(cases,1)
                inspector = patworks.inspector.PreprocessingInspector(pipeline,X,y,Metadata=cases{k,1});
                testCase.addTeardown(@() inspector.closeFigures());
                figures = inspector.inspectSpectra("train",Visible="off",ColorBy=cases{k,2});
                bar = findall(figures.raw_spectra,'Type','colorbar');
                testCase.assertNumElements(bar,1);
                testCase.verifyEqual(string(bar.Label.String),cases{k,3});
                inspector.closeFigures();
            end
        end

        function spectraComparisonTracksBothFigures(testCase)
            [pipeline,X] = PreprocessingInspectorTest.example();
            inspector = patworks.inspector.PreprocessingInspector( ...
                pipeline,X,XTest=X(1:2,:));
            testCase.addTeardown(@() inspector.closeFigures());

            figures = inspector.inspectSpectra(["train","test"],Visible="off");
            inspector.closeFigures();

            testCase.verifyFalse(isgraphics(figures.raw_spectra));
            testCase.verifyFalse(isgraphics(figures.preprocessed_spectra));
        end
    end

    methods (Static, Access = private)
        function [pipeline,X] = example()
            X = [1 3 5 2;2 2 3 5;3 8 4 1;4 5 1 3;5 2 7 6;6 7 2 4];
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(), ...
                patworks.preprocessing.IndexSelector(Features=[1 3]), ...
                patworks.decomposition.PCA(NumComponents=1)}),X);
        end
    end
end
