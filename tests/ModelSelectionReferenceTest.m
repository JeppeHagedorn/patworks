classdef ModelSelectionReferenceTest < matlab.unittest.TestCase
    %ModelSelectionReferenceTest - Compare PLS selectors with pinned Python

    properties (TestParameter)
        selectionCase
    end

    methods (TestParameterDefinition, Static)
        function selectionCase = selectionCases()
            fixtureFile = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','model_selection_reference.json');
            if ~isfile(fixtureFile)
                selectionCase = struct('fixtureMissing',struct('available',false));
                return
            end
            fixture = jsondecode(fileread(fixtureFile));
            selectionCase = struct;
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.available = true;
                entry.sourceCommit = fixture.metadata.sourceCommit;
                selectionCase.(entry.name) = entry;
            end
        end
    end

    methods (Test, TestTags={'Reference','Models'})
        function matchesUpstreamScoresAndSelection(testCase,selectionCase)
            testCase.assumeTrue(selectionCase.available, ...
                'Run tools/reference_model_selection.py to generate fixtures.');
            testCase.verifyCase(selectionCase);
        end
    end

    methods (Access=private)
        function verifyCase(testCase,entry)
            testCase.verifyEqual(entry.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            modelOptions = namedargs2cell(jsondecode(entry.modelOptionsJson));
            if strcmp(entry.modelKind,'regression')
                model = patworks.regression.PLS(modelOptions{:});
            else
                model = patworks.classification.PLSDA(modelOptions{:});
            end
            if strcmp(entry.pipelinePrefix,'standardScaler')
                model = patworks.Pipeline({patworks.preprocessing.StandardScaler,model});
            end
            Xtrain = ModelSelectionReferenceTest.unpack(entry.Xtrain);
            Ytrain = ModelSelectionReferenceTest.unpack(entry.Ytrain);
            Xselector = ModelSelectionReferenceTest.unpack(entry.Xselector);
            Xtest = ModelSelectionReferenceTest.unpack(entry.Xtest);
            model = model.fit(Xtrain,Ytrain);
            constructor = str2func("patworks.featureSelection."+entry.selector);
            if entry.selector == "SRSelector"
                % The upstream reference computes the ratio on X as given.
                template = constructor(model,Threshold=entry.threshold,Center=false);
            else
                template = constructor(model,Threshold=entry.threshold);
            end
            [selectedTrain,fitted] = template.fitTransform(Xselector);
            selectedTest = fitted.transform(Xtest);
            expectedScores = ModelSelectionReferenceTest.unpack(entry.featureScores).';
            expectedMask = logical(ModelSelectionReferenceTest.unpack(entry.supportMask).');
            expectedIndices = ModelSelectionReferenceTest.unpack(entry.supportIndices).';
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fitted.FeatureScores,expectedScores, ...
                AbsTol=1e-8,RelTol=1e-8);
            testCase.verifyEqual(fitted.getSupport(),expectedMask);
            testCase.verifyEqual(fitted.getSupport(Indices=true),expectedIndices);
            testCase.verifyEqual(fitted.NumFeaturesIn,size(Xselector,2));
            testCase.verifyEqual(fitted.NumFeaturesOut,nnz(expectedMask));
            testCase.verifyEqual(selectedTrain, ...
                ModelSelectionReferenceTest.unpack(entry.selectedTrain));
            testCase.verifyEqual(selectedTest, ...
                ModelSelectionReferenceTest.unpack(entry.selectedTest));
            testCase.verifyEqual(fitted.inverseTransform(selectedTest), ...
                ModelSelectionReferenceTest.unpack(entry.inverseTest));
            testCase.verifyEqual(double(fitted.Estimator.Coef), ...
                ModelSelectionReferenceTest.unpack(entry.modelCoef), ...
                AbsTol=2e-10,RelTol=2e-9);
        end
    end

    methods (Static, Access=private)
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
