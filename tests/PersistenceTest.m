classdef PersistenceTest < matlab.unittest.TestCase
    %PersistenceTest - Verify fitted solver caches survive MAT-file storage

    properties (TestParameter)
        persistenceCase = struct( ...
            'whittakerBanded', struct('kind', "whittaker", 'solver', "banded"), ...
            'whittakerSparse', struct('kind', "whittaker", 'solver', "sparse"), ...
            'airPlsBanded', struct('kind', "airpls", 'solver', "banded"), ...
            'airPlsSparse', struct('kind', "airpls", 'solver', "sparse"));
    end

    properties (Access = private)
        ArtifactFolder
    end

    methods (TestClassSetup)
        function prepareArtifactFolder(testCase)
            repositoryRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.ArtifactFolder = fullfile(repositoryRoot, 'artifacts');
            if ~isfolder(testCase.ArtifactFolder)
                mkdir(testCase.ArtifactFolder);
            end
        end
    end

    methods (Test)
        function fittedPredictionsSurviveSaveAndLoad(testCase, persistenceCase)
            Xtrain = positiveSpectra(3, 17, 0);
            Xtest = positiveSpectra(2, 17, 3);
            step = makeTransformer(persistenceCase);
            fitted = step.fit(Xtrain);
            expected = fitted.transform(Xtest);
            temporaryFile = [tempname(testCase.ArtifactFolder), '.mat'];
            testCase.addTeardown(@() deleteTemporaryFile(temporaryFile));

            save(temporaryFile, 'fitted');
            restored = load(temporaryFile, 'fitted');
            actual = restored.fitted.transform(Xtest);

            testCase.verifyTrue(all(isfinite(expected), 'all'));
            testCase.verifyEqual(actual, expected, AbsTol=1e-10);
            testCase.verifyEqual(restored.fitted.NumFeaturesIn, 17);
            testCase.verifyTrue(restored.fitted.IsFitted);
        end
    end
end

function transformer = makeTransformer(persistenceCase)
    switch persistenceCase.kind
        case "whittaker"
            transformer = patworks.preprocessing.WhittakerFilter( ...
                Lambda=100, SolverType=persistenceCase.solver);
        case "airpls"
            transformer = patworks.preprocessing.AirPLS( ...
                Lambda=100, MaxIterations=12, MaxIterAfterWarmstart=6, ...
                SolverType=persistenceCase.solver);
    end
end

function X = positiveSpectra(nSamples, nFeatures, sampleOffset)
    grid = linspace(-1, 1, nFeatures);
    sampleIndices = (1:nSamples).' + sampleOffset;
    X = 2 + 0.1*sampleIndices + ...
        (0.8 + 0.05*sampleIndices).*exp(-((grid + 0.2)/0.3).^2) + ...
        0.1*grid + 0.02*cos((5 + sampleIndices).*grid);
end

function deleteTemporaryFile(temporaryFile)
    if isfile(temporaryFile)
        delete(temporaryFile);
    end
end
