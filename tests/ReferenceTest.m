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
            departure = knownDeparture(referenceCase.name);
            if ~isempty(departure)
                % chemotools returns numbers here; PATworks rejects the
                % options (see knownDeparture), so the pinned numbers are
                % not compared.
                testCase.verifyError(@() constructor(optionArguments{:}), departure);
                return
            end
            template = constructor(optionArguments{:});
            [actualTrain, fitted] = template.fitTransform(referenceCase.Xtrain, ...
                referenceCase.trainResponse,Metadata=externalLabels(referenceCase.matlabMetadata));
            actualTest = fitted.transform(referenceCase.Xtest, ...
                Metadata=externalLabels(referenceCase.predictionMetadata));
            if startsWith(string(referenceCase.name), ["airpls_", "arpls_", "asls_"])
                % chemotools starts every spectrum from the weights fitted
                % on the first calibration spectrum; PATworks (since 1.0)
                % corrects each spectrum on its own from unit weights, so
                % the pinned numbers no longer apply. Check that each row
                % depends only on itself (RemainingBaselineTest checks the
                % published AsLS iteration).
                testCase.verifySize(actualTest, size(referenceCase.Xtest));
                Xtest = referenceCase.Xtest;
                alone = zeros(size(Xtest));
                for row = 1:size(Xtest, 1)
                    alone(row, :) = fitted.transform(Xtest(row, :));
                end
                testCase.verifyEqual(actualTest, alone, AbsTol=1e-12);
                refitted = template.fit(Xtest(end:-1:1, :));
                testCase.verifyEqual(refitted.transform(Xtest), actualTest, AbsTol=1e-12);
                testCase.verifyFalse(template.IsFitted);
                return
            end
            if string(referenceCase.name) == "projection_opls_multivariate_two"
                % chemotools makes the OPLS loading orthogonal to the first
                % weight of X'Y only, so with several responses it removes
                % variation correlated with them. PATworks follows Trygg and
                % Wold (2002) and uses the weights of every response, so the
                % pinned numbers no longer apply. Check that transform
                % repeats the fit's own deflation and that the removed
                % scores are orthogonal to both responses.
                Xtrain = referenceCase.Xtrain;
                Y = referenceCase.trainResponse;
                Yc = Y - mean(Y, 1);
                expected = Xtrain - fitted.XScoresOrth * fitted.XLoadingsOrth.';
                testCase.verifyEqual(actualTrain, expected, ...
                    AbsTol=1e-10 * max(abs(Xtrain), [], 'all'));
                testCase.verifySize(Yc, [size(Xtrain, 1) 2]);
                testCase.verifyEqual(fitted.XScoresOrth.' * Yc, zeros(2), ...
                    AbsTol=1e-10 * norm(fitted.XScoresOrth) * norm(Yc));
                testCase.verifySize(actualTest, size(referenceCase.Xtest));
                testCase.verifyFalse(template.IsFitted);
                return
            end
            if any(string(referenceCase.name) == replacedByPublishedMethod())
                % chemotools Wold OSC deflates the calibration with t* but
                % transforms with X*w for a one-component weight, which is
                % not orthogonal to y. PATworks follows Wold et al. (1998):
                % the component is t = X*w for both, so the pinned numbers
                % no longer apply. Check instead that transform repeats
                % the fit's own deflation (ProjectionTest checks X'y).
                Xtrain = referenceCase.Xtrain;
                expected = Xtrain - fitted.Scores * fitted.Loadings.';
                testCase.verifyEqual(actualTrain, expected, ...
                    AbsTol=1e-10 * max(abs(Xtrain), [], 'all'));
                testCase.verifySize(actualTest, size(referenceCase.Xtest));
                testCase.verifyFalse(template.IsFitted);
                return
            end

            testCase.verifyEqual(actualTrain, referenceCase.expectedTrain, ...
                AbsTol=referenceCase.tolerance, RelTol=1e-8);
            testCase.verifyEqual(actualTest, referenceCase.expectedTest, ...
                AbsTol=referenceCase.tolerance, RelTol=1e-8);
            testCase.verifyFalse(template.IsFitted);
        end
    end
end

function identifier = knownDeparture(name)
    % Reference cases whose options PATworks rejects on purpose, with the
    % error it raises. chemotools builds the second-derivative gap kernel as
    % [1 ... -2 ... 1]/g with the -2 at position floor((g-1)/2)+1. For g = 1
    % that is -2 times the smoothed spectrum, for g = 2 the weights do not
    % sum to zero (an offset passes), and for an even g >= 4 they are not
    % symmetric (a slope passes): none is a second derivative.
    identifier = '';
    rejected = "norris_width" + ["4_gap2", "3_gap1", "3_gap4"] + "_deriv2";
    if any(string(name) == rejected)
        identifier = 'patworks:preprocessing:InvalidGapSize';
    end
end

function names = replacedByPublishedMethod()
    % Reference cases whose chemotools numbers PATworks no longer matches on
    % purpose (see CHANGELOG and third_party/CHEMOTOOLS_LICENSE.txt), checked
    % through Scores and Loadings. OPLS with several responses has its own
    % check above.
    names = ["projection_osc_default", "projection_osc_wold_multivariate"];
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
    if ~isfield(options, 'Axis')
        % chemotools index positions, clipped at the end (index rules).
        options.PositionUnits = "index";
        return
    end
    coordinates = reshape(double(options.Axis), 1, []);
    for field = ["Start", "End", "Point"]
        if isfield(options, field) && ~isempty(options.(field))
            [~, nearest] = min(abs(coordinates - options.(field)));
            options.(field) = nearest;
        end
    end
    options.PositionUnits = "index";
end
