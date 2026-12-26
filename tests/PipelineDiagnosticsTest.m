classdef PipelineDiagnosticsTest < matlab.unittest.TestCase
    %PipelineDiagnosticsTest - Pipeline.diagnostics for every kind of final model
    %   A SpectralData always carries metadata, and often responses. Each
    %   final model gets what its own diagnostics declares, so the pipeline
    %   returns what the model returns for the preprocessed spectra, and an
    %   error raised inside the model reaches the caller.

    properties (TestParameter)
        FinalModel = struct( ...
            'MLR', @(~) patworks.regression.MLR(), ...
            'PCR', @(~) patworks.regression.PCR(NumComponents=3), ...
            'RobustPLS', @(~) patworks.regression.RobustPLS(NumComponents=2, NumTrials=30), ...
            'NPLS', @(p) patworks.multiway.NPLS(NumComponents=1, FeatureShape=[3 p/3]), ...
            'PLS', @(~) patworks.regression.PLS(NumComponents=2), ...
            'NestedPipeline', @(~) patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.MLR()}), ...
            'SBC', @(p) patworks.regression.SBC(AnalyteSpectrum=exp(-((1:p) - 4).^2/8)), ...
            'PCA', @(~) patworks.decomposition.PCA(NumComponents=2), ...
            'RotatedPCA', @(~) patworks.decomposition.RotatedPCA(NumComponents=2), ...
            'SparsePCA', @(~) patworks.decomposition.SparsePCA(NumComponents=2), ...
            'RobustPCA', @(~) patworks.decomposition.RobustPCA(NumComponents=2, NumTrials=30), ...
            'MCR', @(~) patworks.decomposition.MCR(NumComponents=2, NJobs=1), ...
            'VSN', @(~) patworks.preprocessing.VSN(NumCouples=50, NumIterations=50, NJobs=1))
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function diagnosticsEqualThoseOfTheModel(testCase, FinalModel)
            [X, y, axis] = mixtureData();
            model = FinalModel(size(X, 2));
            template = patworks.Pipeline({patworks.preprocessing.VectorNormalizer(), model});
            blockX = isa(model, 'patworks.decomposition.PCA') || ...
                isa(model, 'patworks.decomposition.RotatedPCA') || ...
                isa(model, 'patworks.decomposition.SparsePCA') || ...
                isa(model, 'patworks.decomposition.RobustPCA') || ...
                isa(model, 'patworks.decomposition.MCR') || ...
                isa(model, 'patworks.preprocessing.VSN');
            if blockX || isa(model, 'patworks.regression.SBC')
                fitted = fit(template, X);
            else
                fitted = fit(template, X, y);
            end
            final = fitted.Steps{end};
            metadata = struct('XAxis', axis, 'XAxisUnits', "nm");

            n = size(X, 1);
            for rows = {1:n, n}
                Xr = X(rows{1}, :);
                yr = y(rows{1}, :);
                Z = transform(fitted.Steps{1}, Xr);
                plain = diagnostics(final, Z);
                withResponses = plain;     % a model of the X block ignores them
                if ~blockX
                    withResponses = diagnostics(final, Z, yr);
                    testCase.assertFalse(isequaln(withResponses, plain));
                end
                unassayed = patworks.SpectralData(Xr, Axis=axis, AxisUnits="nm");
                assayed = patworks.SpectralData(Xr, Axis=axis, AxisUnits="nm", Y=yr);

                check = @(actual, expected, label) testCase.verifyTrue( ...
                    isequaln(actual, expected), sprintf('%s, %d rows', label, numel(rows{1})));
                check(diagnostics(fitted, Xr), plain, 'matrix');
                check(diagnostics(fitted, Xr, Metadata=metadata), plain, 'matrix, Metadata');
                check(diagnostics(fitted, Xr, yr), withResponses, 'matrix, Y');
                check(diagnostics(fitted, Xr, yr, Metadata=metadata), withResponses, ...
                    'matrix, Y, Metadata');
                check(diagnostics(fitted, unassayed), plain, 'SpectralData');
                check(diagnostics(fitted, unassayed, yr), withResponses, 'SpectralData, Y');
                check(diagnostics(fitted, assayed), withResponses, 'SpectralData with responses');
            end
        end

        function storedResponsesOfAnotherWidthAreNotUsedForSBC(testCase)
            % SBC predicts one response: two stored ones are not its own.
            [X, y, axis] = mixtureData();
            p = size(X, 2);
            fitted = fit(patworks.Pipeline({patworks.preprocessing.VectorNormalizer(), ...
                patworks.regression.SBC(AnalyteSpectrum=exp(-((1:p) - 4).^2/8))}), X);
            two = patworks.SpectralData(X, Axis=axis, Y=[y, y.^2]);
            data = diagnostics(fitted, two);
            testCase.verifyEqual(data.Prediction, predict(fitted, X));
            testCase.verifyEmpty(data.Residuals);
            testCase.verifyError(@() score(fitted, two), 'patworks:estimator:MissingResponses');
        end

        function storedResponsesOfAnotherWidthAreNotUsedForOneResponse(testCase)
            % Models of one response that have no NumResponses property, and
            % a nested pipeline, whose last step tells the count.
            [X, y, axis] = mixtureData();
            nested = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.MLR()});
            paired = patworks.regression.ConsistencyRegressor();
            models = {fit(nested, X, y), ...
                fit(patworks.regression.PredictorEnvelope(Dimension=2), X, y), ...
                fitPaired(paired, X, X + 0.01, y)};
            one = patworks.SpectralData(X, Axis=axis, Y=y);
            two = patworks.SpectralData(X, Axis=axis, Y=[y, y.^2]);
            for k = 1:numel(models)
                pipe = fixedPipeline(models{k});
                label = class(models{k});
                expected = predict(models{k}, X);
                data = diagnostics(pipe, two);
                testCase.verifyEqual(data.Predictions, expected, label);
                testCase.verifyEmpty(data.Residuals, label);
                data = diagnostics(pipe, one);
                testCase.verifyEqual(data.Predictions, expected, label);
                testCase.verifyEqual(data.Residuals, y - expected, label);
            end
            pipe = fixedPipeline(models{1});
            testCase.verifyError(@() score(pipe, two), 'patworks:estimator:MissingResponses');
            testCase.verifyEqual(score(pipe, one), score(pipe, X, y));
        end

        function aModelWithoutOptionsWorksInEveryMethod(testCase)
            [X, y, axis] = mixtureData();
            expected = sum(X, 2);
            pipe = fixedPipeline(testSupport.PlainModel(@(Z) sum(Z, 2), size(X, 2)));
            assayed = patworks.SpectralData(X, Axis=axis, Y=y);
            testCase.verifyEqual(predict(pipe, assayed), expected);
            testCase.verifyEqual(predictProba(pipe, assayed), expected);
            testCase.verifyEqual(decisionFunction(pipe, assayed), expected);
            testCase.verifyEqual(diagnostics(pipe, assayed).Value, expected);

            % Without a diagnostics method the pipeline uses predict.
            other = fixedPipeline(testSupport.PredictOnlyModel(@(Z) sum(Z, 2), size(X, 2)));
            data = diagnostics(other, assayed);
            testCase.verifyEqual(data.Predictions, expected);
            testCase.verifyEqual(data.Residuals, y - expected);
        end

        function metadataStillReachAModelThatTakesThem(testCase)
            [X, y, axis] = mixtureData();
            pipe = fixedPipeline(testSupport.MetadataModel( ...
                @(Z, M) M.XAxis(1) + sum(Z, 2), size(X, 2)));
            assayed = patworks.SpectralData(X, Axis=axis, Y=y);
            expected = axis(1) + sum(X, 2);
            testCase.verifyEqual(predict(pipe, assayed), expected);
            data = diagnostics(pipe, assayed);
            testCase.verifyEqual(data.Value, expected);
            testCase.verifyEqual(data.Responses, y);
            data = diagnostics(pipe, patworks.SpectralData(X, Axis=axis));
            testCase.verifyEqual(data.Value, expected);
            testCase.verifyEmpty(data.Responses);
        end

        function anErrorInsideTheModelReachesTheUser(testCase)
            % The first identifier is also that of a refused option.
            [X, y, axis] = mixtureData();
            p = size(X, 2);
            unassayed = patworks.SpectralData(X, Axis=axis);
            for identifier = {'MATLAB:TooManyInputs', 'lab:AxisRange'}
                id = identifier{1};
                models = {testSupport.MetadataModel(@(Z, M) failOnAxis(Z, M, id), p), ...
                    testSupport.PlainModel(@(Z) raise(id), p)};
                for k = 1:numel(models)
                    pipe = fixedPipeline(models{k});
                    testCase.verifyError(@() diagnostics(pipe, unassayed), id);
                    testCase.verifyError(@() diagnostics(pipe, unassayed, y), id);
                    testCase.verifyError(@() predict(pipe, unassayed), id);
                end
                % Without the axis the first model works.
                pipe = fixedPipeline(models{1});
                testCase.verifyEqual(diagnostics(pipe, X).Value, sum(X, 2));
            end
        end
    end
end

function pipe = fixedPipeline(model)
    % MODEL behind a step that leaves positive spectra as they are.
    step = fit(patworks.preprocessing.NonNegativeClip(), ones(2, model.NumFeaturesIn));
    pipe = patworks.Pipeline.fromFittedSteps({step, model});
end

function [X, y, axis] = mixtureData()
    % 24 positive spectra of two overlapping bands with small noise in 12
    % variables, and the amount of the first band.
    stream = RandStream('mt19937ar', 'Seed', 1311);
    axis = 1100 + 10*(1:12);
    bands = [exp(-((1:12) - 4).^2/8); exp(-((1:12) - 8).^2/10)];
    amounts = 0.5 + rand(stream, 24, 2);
    X = amounts*bands + 0.05 + 0.01*rand(stream, 24, 12);
    y = amounts(:, 1);
end

function value = failOnAxis(X, metadata, identifier)
    if isfield(metadata, 'XAxis')
        raise(identifier);
    end
    value = sum(X, 2);
end

function value = raise(identifier) %#ok<STOUT>
    error(identifier, '%s', 'Raised inside the model.');
end
