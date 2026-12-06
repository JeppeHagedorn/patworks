classdef FeatureNamesReferenceTest < matlab.unittest.TestCase
    %FeatureNamesReferenceTest - Check actual source feature-name behavior

    properties (TestParameter)
        featureCase
    end

    methods (TestParameterDefinition, Static)
        function featureCase = featureCases()
            fixtureFile = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','feature_names_reference.json');
            if ~isfile(fixtureFile)
                featureCase = struct('fixtureMissing',struct('available',false));
                return
            end
            fixture = jsondecode(fileread(fixtureFile));
            featureCase = struct();
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.available = true;
                entry.metadata = fixture.metadata;
                featureCase.(entry.name) = entry;
            end
        end
    end

    methods (Test, TestTags = {'Reference','FeatureNames'})
        function matchesActualSourceNamesAndValidation(testCase, featureCase)
            testCase.assumeTrue(featureCase.available, ...
                'Run tools/reference_feature_names.py for fixtures.');
            testCase.verifyFeatureCase(featureCase);
        end
    end

    methods (Access = private)
        function verifyFeatureCase(testCase, entry)
            testCase.verifyEqual(entry.metadata.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            template = FeatureNamesReferenceTest.makeModel(entry.name);
            X = FeatureNamesReferenceTest.unpack(entry.X);
            Y = FeatureNamesReferenceTest.unpack(entry.Y);
            if entry.beforeFitRaises
                testCase.verifyError(@() template.getFeatureNamesOut(), ...
                    'patworks:estimator:NotFitted');
            end
            metadata = struct();
            if strcmp(entry.name,'pds')
                metadata.XSource = FeatureNamesReferenceTest.unpack(entry.source);
            end
            model = template.fit(X,Y,Metadata=metadata);
            custom = FeatureNamesReferenceTest.unpack(entry.inputNames);
            testCase.verifyEqual(model.getFeatureNamesOut().', ...
                FeatureNamesReferenceTest.unpack(entry.defaultNames));
            testCase.verifyEqual(model.getFeatureNamesOut(custom).', ...
                FeatureNamesReferenceTest.unpack(entry.customNames));
            if entry.wrongCountRaises
                testCase.verifyError(@() model.getFeatureNamesOut(custom(1:4)), ...
                    'patworks:estimator:FeatureMismatch');
            else
                testCase.verifyEqual(model.getFeatureNamesOut(custom(1:4)).', ...
                    FeatureNamesReferenceTest.unpack(entry.wrongNames));
            end
            if strcmp(entry.name,'interpolator')
                metadata.XAxis = 0:size(X,2)-1;
            end
            transformed = model.transform(X,Metadata=metadata);
            testCase.verifyEqual(size(transformed,2),entry.outputWidth);
        end
    end

    methods (Static, Access = private)
        function model = makeModel(kind)
            switch kind
                case 'snv'
                    model = patworks.preprocessing.SNV();
                case 'pareto'
                    model = patworks.preprocessing.ParetoScaler();
                case 'standard'
                    model = patworks.preprocessing.StandardScaler();
                case 'linear'
                    model = patworks.preprocessing.LinearBaseline();
                case 'pds'
                    model = patworks.adaptation.PiecewiseDirectStandardization( ...
                        WindowLength=1,NumComponents=1,Scale=true);
                case 'pca'
                    model = patworks.decomposition.PCA(NumComponents=2);
                case 'pls'
                    model = patworks.regression.PLS(NumComponents=2,Scale=true);
                case 'plsda'
                    model = patworks.classification.PLSDA(NumComponents=2,Scale=true);
                case 'interpolator'
                    model = patworks.adaptation.XAxisInterpolator( ...
                        CommonXAxis=[-1 0 0.5 1 2 4 5]);
                case {'pipeline_pca','pipeline_pls'}
                    final = patworks.decomposition.PCA(NumComponents=2);
                    if strcmp(kind,'pipeline_pls')
                        final = patworks.regression.PLS(NumComponents=2,Scale=true);
                    end
                    model = patworks.Pipeline({ ...
                        patworks.preprocessing.IndexSelector(Features=[1 3 5]), ...
                        patworks.preprocessing.StandardScaler(),final});
            end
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
