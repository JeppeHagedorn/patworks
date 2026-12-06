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
            options = chemotoolsPositions(referenceCase.matlabClass, referenceCase.options);
            optionArguments = namedargs2cell(options);
            template = constructor(optionArguments{:});
            [actualTrain, fitted] = template.fitTransform(referenceCase.Xtrain, ...
                referenceCase.trainResponse,Metadata=externalLabels(referenceCase.matlabMetadata));
            actualTest = fitted.transform(referenceCase.Xtest, ...
                Metadata=externalLabels(referenceCase.predictionMetadata));

            testCase.verifyEqual(actualTrain, referenceCase.expectedTrain, ...
                AbsTol=referenceCase.tolerance, RelTol=1e-8);
            testCase.verifyEqual(actualTest, referenceCase.expectedTest, ...
                AbsTol=referenceCase.tolerance, RelTol=1e-8);
            testCase.verifyFalse(template.IsFitted);
        end
    end
end

function metadata = externalLabels(metadata)
    % The fixtures label the external rows of EPO/GLSW with SampleIDs. Since
    % 0.19 SampleIDs with one entry per fitted spectrum describe those
    % spectra, so the labels are passed as ExternalSampleIDs.
    if isstruct(metadata) && isfield(metadata, 'XExternal') && ...
            isfield(metadata, 'SampleIDs') && ~isfield(metadata, 'ExternalSampleIDs')
        metadata.ExternalSampleIDs = metadata.SampleIDs;
        metadata = rmfield(metadata, 'SampleIDs');
    end
end

function options = chemotoolsPositions(className, options)
    % chemotools maps axis positions to the nearest variable and then applies
    % its index rules. PATworks reads axis positions as an inclusive value
    % interval (and rejects positions off the axis), so the parity cases pass
    % the nearest variables as indices; the fixture numbers are unchanged.
    steps = "patworks.preprocessing." + ["RangeSelector", "BandNormalizer", ...
        "PeakNormalizer", "ConstantBaseline", "ReferenceBaseline"];
    if ~any(string(className) == steps)
        return
    end
    if ~isfield(options, 'XAxis')
        % chemotools index positions, clipped at the end (index rules).
        options.PositionUnits = "index";
        return
    end
    coordinates = reshape(double(options.XAxis), 1, []);
    for field = ["Start", "End", "Point"]
        if isfield(options, field) && ~isempty(options.(field))
            [~, nearest] = min(abs(coordinates - options.(field)));
            options.(field) = nearest;
        end
    end
    options.PositionUnits = "index";
end
