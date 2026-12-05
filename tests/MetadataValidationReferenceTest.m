classdef MetadataValidationReferenceTest < matlab.unittest.TestCase
    %MetadataValidationReferenceTest - Check actual source validator outcomes
    %   Tests compare public output contracts and callable side effects using
    %   native metadata structures in place of Python keyword arguments.

    properties (TestParameter)
        validatorCase % Actual pinned Python validator inputs and outcomes
    end

    methods (TestParameterDefinition, Static)
        function validatorCase = validatorCases()
            fixtureFile = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','metadata_validation_reference.json');
            fixture = jsondecode(fileread(fixtureFile));
            validatorCase = struct();
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.provenance = fixture.metadata;
                validatorCase.(entry.name) = entry;
            end
        end
    end

    methods (TestClassSetup)
        function addSourcePath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Reference','Adaptation','MetadataValidation'})
        function matchesActualSourceContract(testCase, validatorCase)
            testCase.verifySourceCase(validatorCase);
        end
    end

    methods (Access = private)
        function verifySourceCase(testCase, entry)
            testCase.verifyEqual(entry.provenance.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            testCase.verifyEqual(entry.provenance.sourceFunction, ...
                'chemotools.adaptation.validation.check_metadata_function');
            [actual, calls] = MetadataValidationReferenceTest.evaluateCase(entry);
            testCase.verifyEqual(actual.status, entry.status);
            testCase.verifyEqual(calls, entry.calls, AbsTol=0);
            if strcmp(entry.status,'success')
                expected = MetadataValidationReferenceTest.unpack(entry.output);
                testCase.verifyEqual(actual.output, expected, AbsTol=1e-13);
            else
                testCase.verifyEqual(actual.errorIdentifier, ...
                    entry.nativeErrorIdentifier);
            end
            if strcmp(entry.name,'callable_error')
                testCase.verifyTrue(entry.callableExceptionPreserved);
                testCase.verifyEqual(actual.errorMessage, entry.errorMessage);
            end
        end
    end

    methods (Static, Access = private)
        function [actual, calls] = evaluateCase(entry)
            [func, getCount] = countedCallable(entry.name);
            X = MetadataValidationReferenceTest.unpack(entry.X);
            metadata = struct();
            names = fieldnames(entry.metadata);
            for index = 1:numel(names)
                name = names{index};
                metadata.(name) = ...
                    MetadataValidationReferenceTest.unpack(entry.metadata.(name));
            end
            actual = struct('status','success','output',[], ...
                'errorIdentifier','','errorMessage','');
            try
                actual.output = ...
                    patworks.adaptation.checkMetadataFunction( ...
                    func, X, Metadata=metadata, ...
                    PreserveFeatures=entry.preserveFeatures);
            catch exception
                actual.status = 'error';
                actual.errorIdentifier = exception.identifier;
                actual.errorMessage = exception.message;
            end
            calls = getCount();
        end

        function value = unpack(packed)
            value = reshape(double(packed.data), double(packed.shape(:).'));
        end
    end
end

function [func, getCount] = countedCallable(name)
    %countedCallable - Build an observable native counterpart for each case
    count = 0;
    func = @invoke;
    getCount = @readCount;

    function value = readCount()
        value = count;
    end

    function Y = invoke(X, varargin)
        count = count+1;
        switch name
            case {'identity','reserved_X','reserved_y'}
                Y = X;
            case 'array_metadata'
                metadata = varargin{1};
                Y = (X-metadata.reference).*metadata.factor;
            case 'execute_once'
                Y = X+1;
            case {'feature_change_allowed','feature_change_rejected'}
                Y = X(:,1);
            case 'row_change_rejected'
                Y = X(1,:);
            case 'nan_output'
                Y = NaN(size(X));
            case 'inf_output'
                Y = Inf(size(X));
            case 'complex_output'
                Y = X+1i;
            case 'non_numeric_output'
                Y = repmat("text",size(X));
            case 'callable_error'
                throw(MException('patworks:test:MetadataCallable', ...
                    'metadata callable sentinel'));
            otherwise
                error('patworks:test:UnknownMetadataCase', ...
                    'Unknown reference case %s.',name);
        end
    end
end
