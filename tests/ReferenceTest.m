classdef ReferenceTest < matlab.unittest.TestCase
    %ReferenceTest - Compare MATLAB output with pinned Python reference data

    properties (TestParameter)
        referenceCase
    end

    methods (TestParameterDefinition, Static)
        function referenceCase = parameterCases
            fixtureFile = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures', 'upstream_reference.json');
            if ~isfile(fixtureFile)
                referenceCase = struct('fixtureMissing', struct('available',false));
                return
            end
            fixture = jsondecode(fileread(fixtureFile));
            referenceCase = struct;
            for k = 1:numel(fixture.cases)
                entry = fixture.cases(k);
                entry.available = true;
                if ~isfield(entry,'Xtrain')
                    entry.Xtrain = fixture.Xtrain;
                    entry.Xtest = fixture.Xtest;
                end
                entry.sourceCommit = fixture.metadata.sourceCommit;
                entry.tolerance = 1e-10;
                if isfield(entry,'absoluteTolerance')
                    entry.tolerance = entry.absoluteTolerance;
                end
                if contains(entry.matlabClass, 'AirPLS')
                    entry.tolerance = 1e-6;
                end
                referenceCase.(entry.name) = entry;
            end
        end
    end

    methods (Test, TestTags = {'Reference'})
        function matchesUpstreamCalibrationAndPrediction(testCase, referenceCase)
            testCase.assumeTrue(referenceCase.available, ...
                'Generate tests/fixtures/upstream_reference.json first.');
            testCase.verifyEqual(referenceCase.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            constructor = str2func(referenceCase.matlabClass);
            optionArguments = namedargs2cell(referenceCase.options);
            template = constructor(optionArguments{:});
            [actualTrain, fitted] = template.fitTransform(referenceCase.Xtrain, ...
                referenceCase.trainResponse,Metadata=referenceCase.matlabMetadata);
            actualTest = fitted.transform(referenceCase.Xtest, ...
                Metadata=referenceCase.predictionMetadata);

            testCase.verifyEqual(actualTrain, referenceCase.expectedTrain, ...
                AbsTol=referenceCase.tolerance, RelTol=1e-8);
            testCase.verifyEqual(actualTest, referenceCase.expectedTest, ...
                AbsTol=referenceCase.tolerance, RelTol=1e-8);
            testCase.verifyFalse(template.IsFitted);
        end
    end
end
