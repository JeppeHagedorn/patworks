classdef PreprocessingInspectorReferenceTest < matlab.unittest.TestCase
    %PreprocessingInspectorReferenceTest - Check actual source plot payloads

    properties (TestParameter)
        inspectorCase
    end

    methods (TestParameterDefinition, Static)
        function inspectorCase = inspectorCases()
            fixtureFile = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','preprocessing_inspector_reference.json');
            if ~isfile(fixtureFile)
                inspectorCase = struct('fixtureMissing',struct('available',false));
                return
            end
            fixture = jsondecode(fileread(fixtureFile));
            inspectorCase = struct();
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.available = true;
                entry.metadata = fixture.metadata;
                inspectorCase.(entry.name) = entry;
            end
        end
    end

    methods (Test, TestTags = {'Reference','Inspectors'})
        function matchesActualSourceInspectorData(testCase, inspectorCase)
            testCase.assumeTrue(inspectorCase.available, ...
                'Run tools/reference_preprocessing_inspector.py for fixtures.');
            testCase.verifyInspectorCase(inspectorCase);
        end
    end

    methods (Access = private)
        function verifyInspectorCase(testCase, entry)
            testCase.verifyEqual(entry.metadata.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            [pipeline,names] = ...
                PreprocessingInspectorReferenceTest.makePipeline(entry);
            train = entry.datasets(1);
            Xtrain = PreprocessingInspectorReferenceTest.unpack(train.X);
            Ytrain = PreprocessingInspectorReferenceTest.unpack(train.Y);
            pipeline = pipeline.fit(Xtrain,Ytrain);
            options = struct('StepNames',names, ...
                'XAxis',PreprocessingInspectorReferenceTest.unpack(entry.XAxis));
            for index = 2:numel(entry.datasets)
                dataset = entry.datasets(index);
                if strcmp(dataset.name,'test')
                    options.XTest = PreprocessingInspectorReferenceTest.unpack(dataset.X);
                    options.YTest = PreprocessingInspectorReferenceTest.unpack(dataset.Y);
                else
                    options.XValidation = PreprocessingInspectorReferenceTest.unpack(dataset.X);
                    options.YValidation = PreprocessingInspectorReferenceTest.unpack(dataset.Y);
                end
            end
            optionArguments = namedargs2cell(options);
            inspector = patworks.inspector.PreprocessingInspector( ...
                pipeline,Xtrain,Ytrain,optionArguments{:});
            implicitAxis = isempty(options.XAxis);
            if implicitAxis
                testCase.verifyEqual(double(inspector.XAxis(:)), ...
                    PreprocessingInspectorReferenceTest.unpack(entry.displayXAxis)+1, ...
                    AbsTol=2e-10,RelTol=2e-9);
                testCase.verifyEqual(double(inspector.getPreprocessedXAxis().'), ...
                    PreprocessingInspectorReferenceTest.unpack(entry.preprocessedXAxis)+1, ...
                    AbsTol=2e-10,RelTol=2e-9);
            else
                testCase.compare(inspector.XAxis(:),entry.displayXAxis);
                testCase.compare(inspector.getPreprocessedXAxis().',entry.preprocessedXAxis);
            end
            testCase.verifySummary(inspector.summary(),jsondecode(entry.summaryJson));
            for index = 1:numel(entry.datasets)
                dataset = entry.datasets(index);
                states = inspector.getStepData(dataset.name);
                testCase.verifyEqual(numel(states),numel(dataset.states));
                for step = 1:numel(states)
                    testCase.verifyEqual(states(step).Name,string(dataset.states(step).name));
                    testCase.compare(states(step).X,dataset.states(step).X);
                    if implicitAxis
                        testCase.verifyEqual(double(states(step).XAxis(:)), ...
                            PreprocessingInspectorReferenceTest.unpack(dataset.states(step).XAxis)+1, ...
                            AbsTol=2e-10,RelTol=2e-9);
                    else
                        testCase.compare(states(step).XAxis(:),dataset.states(step).XAxis);
                    end
                end
                testCase.compare(inspector.getPreprocessedData(dataset.name), ...
                    dataset.preprocessed);
                testCase.compare(inspector.Transformer.transform( ...
                    PreprocessingInspectorReferenceTest.unpack(dataset.X)), ...
                    dataset.preprocessed);
            end
        end

        function verifySummary(testCase, actual, expected)
            testCase.verifyEqual(actual.PipelineType,string(expected.PipelineType));
            testCase.verifyEqual(actual.TotalSteps,expected.TotalSteps);
            testCase.verifyEqual(actual.NumPreprocessingSteps,expected.NumPreprocessingSteps);
            testCase.verifyEqual(actual.NumExcludedSteps,expected.NumExcludedSteps);
            testCase.verifyEqual(actual.NumFeatures,expected.NumFeatures);
            testCase.verifyEqual(actual.NumSamples,expected.NumSamples);
            testCase.verifyEqual([actual.Steps.Step],[expected.Steps.Step]);
            testCase.verifyEqual(string({actual.Steps.Name}),string({expected.Steps.Name}));
            testCase.verifyEqual(string({actual.Steps.Type}),string({expected.Steps.Type}));
            if ~isempty(actual.Excluded)
                testCase.verifyEqual(string({actual.Excluded.Name}), ...
                    string({expected.Excluded.Name}));
                testCase.verifyEqual(string({actual.Excluded.Type}), ...
                    string({expected.Excluded.Type}));
            end
        end

        function compare(testCase, actual, packed)
            expected = PreprocessingInspectorReferenceTest.unpack(packed);
            testCase.verifyEqual(size(actual),size(expected));
            testCase.verifyEqual(double(actual),expected,AbsTol=2e-10,RelTol=2e-9);
        end
    end

    methods (Static, Access = private)
        function [pipeline,names] = makePipeline(entry)
            configs = jsondecode(entry.stepsJson);
            steps = cell(1,numel(configs));
            names = strings(1,numel(configs));
            for index = 1:numel(configs)
                if iscell(configs)
                    config = configs{index};
                else
                    config = configs(index);
                end
                names(index) = string(config.Name);
                switch config.Kind
                    case 'StandardScaler'
                        options = struct();
                        if isfield(config,'WithMean')
                            options.WithMean = config.WithMean;
                        end
                        if isfield(config,'WithStd')
                            options.WithStd = config.WithStd;
                        end
                        args = namedargs2cell(options);
                        steps{index} = patworks.preprocessing.StandardScaler(args{:});
                    case 'SNV'
                        steps{index} = patworks.preprocessing.SNV();
                    case 'IndexSelector'
                        steps{index} = patworks.preprocessing.IndexSelector( ...
                            Features=config.Features);
                    case 'PCA'
                        steps{index} = patworks.decomposition.PCA( ...
                            NumComponents=config.NumComponents);
                    case 'PLS'
                        steps{index} = patworks.regression.PLS( ...
                            NumComponents=config.NumComponents, Scale=true);
                end
            end
            pipeline = patworks.Pipeline(steps);
        end

        function value = unpack(packed)
            dimensions = double(packed.shape(:).');
            if isempty(dimensions)
                dimensions = [1 1];
            elseif isscalar(dimensions)
                dimensions = [dimensions 1];
            end
            if packed.text
                values = string(packed.data);
            else
                values = double(packed.data);
                values(packed.nanIndices) = NaN;
                values(packed.positiveInfIndices) = Inf;
                values(packed.negativeInfIndices) = -Inf;
            end
            value = reshape(values,dimensions);
        end
    end
end
