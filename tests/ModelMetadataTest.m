classdef ModelMetadataTest < matlab.unittest.TestCase
    %ModelMetadataTest - Metadata reach the models that take them, and no error is hidden
    %   patworks.internal.callWithMetadata calls a model again without
    %   Metadata only when the option was refused.
    %   patworks.internal.methodInputs reads what a method declares.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function methodInputsReadsTheDeclaration(testCase)
            declared = @patworks.internal.methodInputs;

            % diagnostics(obj,X,y,Metadata=,MissingX=)
            pls = declared(patworks.regression.PLS(), "diagnostics");
            testCase.verifyEqual(pls.NumPositional, 3);
            testCase.verifyEqual(sort(pls.Options), ["Metadata", "MissingX"]);
            testCase.verifyFalse(pls.IsOpen);

            % diagnostics(obj,X,MissingX=)
            pca = declared(patworks.decomposition.PCA(), "diagnostics");
            testCase.verifyEqual(pca.NumPositional, 2);
            testCase.verifyEqual(pca.Options, "MissingX");
            testCase.verifyFalse(pca.IsOpen);

            % diagnostics(obj,X,Y), inherited, with an arguments block
            mlr = declared(patworks.regression.MLR(), "diagnostics");
            testCase.verifyEqual(mlr.NumPositional, 3);
            testCase.verifyEmpty(mlr.Options);
            testCase.verifyFalse(mlr.IsOpen);

            % diagnostics(obj,X) without an arguments block
            mcr = declared(patworks.decomposition.MCR(), "diagnostics");
            testCase.verifyEqual(mcr.NumPositional, 2);
            testCase.verifyEmpty(mcr.Options);
            testCase.verifyFalse(mcr.IsOpen);

            plain = testSupport.PlainModel(@(X) X, 3);
            flexible = declared(plain, "decisionFunction");
            testCase.verifyTrue(flexible.IsOpen);
            absent = declared(plain, "noSuchMethod");
            testCase.verifyTrue(absent.IsOpen);
        end

        function metadataArePassedToAModelThatTakesThem(testCase)
            model = testSupport.MetadataModel(@(X, M) numel(fieldnames(M)) + sum(X, 2), 2);
            predictWith = @(M) patworks.internal.callWithMetadata(model, 'predict', {[1 2; 3 4]}, M);
            testCase.verifyEqual(predictWith(struct('XAxis', 1:2, 'XAxisUnits', "nm")), [5; 9]);
            testCase.verifyEqual(predictWith(struct()), [3; 7]);
        end

        function aModelWithoutOptionsIsCalledWithoutMetadata(testCase)
            model = testSupport.PlainModel(@(X) sum(X, 2), 2);
            metadata = struct('XAxis', 1:2);
            for name = {'predict', 'predictProba', 'decisionFunction'}
                value = patworks.internal.callWithMetadata( ...
                    model, name{1}, {[1 2; 3 4]}, metadata);
                testCase.verifyEqual(value, [3; 7], name{1});
            end
        end

        function simulationsPassMetadataOnlyToAModelThatTakesThem(testCase)
            X = [1 2 3; 2 4 1; 5 1 2; 3 3 3];
            offset = [10; 20; 30; 40];      % one value per row
            metadata = struct('XAxis', 1:3, 'Offset', offset);
            plain = testSupport.PlainModel(@(Z) sum(Z, 2), 3);
            aware = testSupport.MetadataModel(@(Z, M) M.Offset + sum(Z, 2), 3);

            challenge = @(model, varargin) patworks.validation.challengeModel( ...
                model, X, "gain", [0 0.1], varargin{:}, Limit=1);
            result = challenge(plain, Metadata=metadata);
            testCase.verifyEqual(result.ChallengedPrediction, sum(X, 2).*[1 1.1], AbsTol=1e-12);
            testCase.verifyEqual(result.Summary, challenge(plain).Summary);
            result = challenge(aware, Metadata=metadata);
            testCase.verifyEqual(result.ChallengedPrediction, ...
                offset + sum(X, 2).*[1 1.1], AbsTol=1e-12);

            simulate = @(model, varargin) patworks.validation.propagateSpectralUncertainty( ...
                model, X, varargin{:}, NoiseSD=0.01, NumSimulations=40);
            report = simulate(plain, Metadata=metadata);
            testCase.verifyEqual(report.NominalPrediction, sum(X, 2));
            testCase.verifyEqual(report.IntervalUpper, simulate(plain).IntervalUpper);
            withOffset = simulate(aware, Metadata=metadata);
            testCase.verifyEqual(withOffset.NominalPrediction, offset + sum(X, 2));
            testCase.verifyEqual(withOffset.MonteCarloMean, ...
                offset + report.MonteCarloMean, AbsTol=1e-10);
        end

        function anErrorInsideAModelWithMetadataIsNotHidden(testCase)
            % The model fails only because of the metadata. The first and
            % second identifiers are also those of a refused option: the
            % call used to be repeated without Metadata and succeeded.
            identifiers = {'MATLAB:TooManyInputs', 'lab:InvalidParameter', 'lab:AxisRange'};
            for k = 1:numel(identifiers)
                model = testSupport.MetadataModel( ...
                    @(X, M) failOnAxis(X, M, identifiers{k}), 2);
                testCase.verifyError(@() patworks.internal.callWithMetadata( ...
                    model, 'predict', {[1 2]}, struct('XAxis', 1:2)), identifiers{k});
                testCase.verifyEqual(patworks.internal.callWithMetadata( ...
                    model, 'predict', {[1 2]}, struct('Batch', 1)), 3);
            end
        end

        function anErrorInsideAModelWithoutOptionsIsNotHidden(testCase)
            identifiers = {'MATLAB:TooManyInputs', 'lab:AxisRange'};
            for k = 1:numel(identifiers)
                model = testSupport.PlainModel(@(X) raise(identifiers{k}), 2);
                testCase.verifyError(@() patworks.internal.callWithMetadata( ...
                    model, 'predict', {[1 2]}, struct('XAxis', 1:2)), identifiers{k});
            end
        end
    end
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
