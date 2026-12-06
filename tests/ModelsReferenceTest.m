classdef ModelsReferenceTest < matlab.unittest.TestCase
    %ModelsReferenceTest - Check native models against complete Python output

    properties (TestParameter)
        modelCase
    end

    methods (TestParameterDefinition, Static)
        function modelCase = modelCases()
            fixtureFile = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','models_reference.json');
            if ~isfile(fixtureFile)
                modelCase = struct('fixtureMissing',struct('available',false));
                return
            end
            fixture = jsondecode(fileread(fixtureFile));
            modelCase = struct();
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.available = true;
                entry.metadata = fixture.metadata;
                modelCase.(entry.name) = entry;
            end
        end
    end

    methods (Test, TestTags = {'Reference','Models'})
        function matchesCompleteUpstreamModelOutputs(testCase, modelCase)
            testCase.assumeTrue(modelCase.available, ...
                'Run tools/reference_models.py to generate model fixtures.');
            testCase.verifyModelCase(modelCase);
        end
    end

    methods (Access = private)
        function verifyModelCase(testCase, entry)
            testCase.verifyEqual(entry.metadata.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            testCase.verifyEqual(entry.metadata.ikplsVersion,'6.1.2');
            settings = jsondecode(entry.optionsJson);
            if ~isfield(settings,'Scale')
                settings.Scale = true; % fixtures were generated with autoscaling
            end
            if isfield(settings,'Copy')
                % The reference library's copy flag has no PATworks
                % counterpart (value classes never modify their inputs);
                % the Copy option was removed in 0.20.
                settings = rmfield(settings,'Copy');
            end
            optionArguments = namedargs2cell(settings);
            if strcmp(entry.kind,'regression')
                template = patworks.regression.PLS(optionArguments{:});
            else
                template = patworks.classification.PLSDA(optionArguments{:});
            end
            absoluteTolerance = 2e-10;
            relativeTolerance = 2e-9;
            expectedType = 'double';
            if isfield(settings,'DType') && strcmp(settings.DType,'single')
                absoluteTolerance = 3e-5;
                relativeTolerance = 3e-5;
                expectedType = 'single';
            end
            Xtrain = ModelsReferenceTest.unpack(entry.Xtrain);
            ytrain = ModelsReferenceTest.unpack(entry.Ytrain);
            Xtest = ModelsReferenceTest.unpack(entry.Xtest);
            model = template.fit(Xtrain,ytrain);
            expectedWeights = ModelsReferenceTest.unpack(entry.xWeights);
            signs = sign(sum(double(model.XWeights).*expectedWeights,1));
            signs(signs == 0) = 1;
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(model.NumFeaturesIn,size(Xtrain,2));
            testCase.verifyEqual(model.NumFeaturesOut,model.NumComponents);
            testCase.verifyEqual(model.NumResponses,size(model.YLoadings,1));
            testCase.verifyEqual(model.MaxStableComponents,entry.maxStableComponents);
            testCase.verifyClass(model.XScores,expectedType);
            testCase.verifyClass(model.Coef,expectedType);
            testCase.verifyEqual(model.getFeatureNamesOut().', ...
                ModelsReferenceTest.unpack(entry.featureNames));

            testCase.compare(model.XWeights.*signs,entry.xWeights, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.XLoadings.*signs,entry.xLoadings, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.XRotations.*signs,entry.xRotations, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.YWeights.*signs,entry.yWeights, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.YLoadings.*signs,entry.yLoadings, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.YRotations.*signs,entry.yRotations, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.XScores.*signs,entry.trainXScores, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.transform(Xtest).*signs,entry.testXScores, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.Coef,entry.coef,absoluteTolerance,relativeTolerance);
            % scikit-learn's intercept_ is the response mean; PATworks'
            % Intercept is the true intercept, YMean - XMean*Coef.'.
            testCase.compare(model.YMean(:),entry.intercept, ...
                absoluteTolerance,relativeTolerance);
            testCase.verifyEqual(double(model.Intercept), ...
                double(model.YMean - model.XMean*model.Coef.'), ...
                AbsTol=max(absoluteTolerance,1e-5*double(max(abs(model.YMean)))));
            testCase.compare(model.XMean,entry.xMean,absoluteTolerance,relativeTolerance);
            testCase.compare(model.YMean,entry.yMean,absoluteTolerance,relativeTolerance);
            testCase.compare(model.XStd,entry.xStd,absoluteTolerance,relativeTolerance);
            testCase.compare(model.YStd,entry.yStd,absoluteTolerance,relativeTolerance);
            testCase.compare(model.ComponentCoefficients,entry.componentCoefficients, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.ExplainedXVarianceRatio(:),entry.explainedX, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.ExplainedYVarianceRatio(:),entry.explainedY, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.predict(Xtest),entry.prediction, ...
                absoluteTolerance,relativeTolerance);
            testCase.compare(model.predictAllComponents(Xtest),entry.allPredictions, ...
                absoluteTolerance,relativeTolerance);
            testCase.verifyEqual(model.score(Xtrain,ytrain),entry.score, ...
                AbsTol=absoluteTolerance,RelTol=relativeTolerance);
            testCase.verifyEqual(model.score(Xtrain,ytrain, ...
                SampleWeights=ModelsReferenceTest.unpack(entry.scoreWeights)), ...
                entry.weightedScore,AbsTol=absoluteTolerance,RelTol=relativeTolerance);

            if strcmp(entry.kind,'regression')
                ytest = ModelsReferenceTest.unpack(entry.Ytest);
                [T,U] = model.transform(Xtest,ytest);
                testCase.compare(U.*signs,entry.testYScores, ...
                    absoluteTolerance,relativeTolerance);
                [Xreconstructed,Yreconstructed] = model.inverseTransform(T,U);
                testCase.compare(Yreconstructed,entry.reconstructedY, ...
                    absoluteTolerance,relativeTolerance);
                [Tfit,fitted,Ufit] = template.fitTransform(Xtrain,ytrain);
                testCase.verifyEqual(double(Tfit),double(fitted.XScores), ...
                    AbsTol=absoluteTolerance,RelTol=relativeTolerance);
                testCase.verifySize(Ufit,[size(Xtrain,1) model.NumComponents]);
            else
                Xreconstructed = model.inverseTransform(model.transform(Xtest));
                testCase.compare(model.Classes,entry.classes, ...
                    absoluteTolerance,relativeTolerance);
                testCase.compare(model.Centroids.*signs,entry.centroids, ...
                    absoluteTolerance,relativeTolerance);
                testCase.compare(model.predictProba(Xtest),entry.probabilities, ...
                    absoluteTolerance,relativeTolerance);
                testCase.compare(model.decisionFunction(Xtest),entry.decision, ...
                    absoluteTolerance,relativeTolerance);
                [Tfit,fitted] = template.fitTransform(Xtrain,ytrain);
                testCase.verifyEqual(double(Tfit),double(fitted.XScores), ...
                    AbsTol=absoluteTolerance,RelTol=relativeTolerance);
            end
            testCase.compare(Xreconstructed,entry.reconstructedX, ...
                absoluteTolerance,relativeTolerance);
        end

        function compare(testCase, actual, packed, absoluteTolerance, relativeTolerance)
            expected = ModelsReferenceTest.unpack(packed);
            testCase.verifyEqual(size(actual),size(expected));
            if packed.text
                testCase.verifyEqual(string(actual),expected);
            else
                testCase.verifyEqual(double(actual),expected, ...
                    AbsTol=absoluteTolerance,RelTol=relativeTolerance);
            end
        end
    end

    methods (Static, Access = private)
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
