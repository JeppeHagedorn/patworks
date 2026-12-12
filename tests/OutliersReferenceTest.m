classdef OutliersReferenceTest < matlab.unittest.TestCase
    %OutliersReferenceTest - Compare complete pinned Python detector output

    properties (TestParameter)
        outlierCase
    end

    methods (TestParameterDefinition, Static)
        function outlierCase = outlierCases()
            fixtureFile = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','outliers_reference.json');
            if ~isfile(fixtureFile)
                outlierCase = struct('fixtureMissing',struct('available',false));
                return
            end
            fixture = jsondecode(fileread(fixtureFile));
            outlierCase = struct();
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.available = true;
                entry.metadata = fixture.metadata;
                outlierCase.(entry.name) = entry;
            end
        end
    end

    methods (Test, TestTags = {'Reference','Outliers'})
        function matchesCompleteUpstreamDetectorOutputs(testCase, outlierCase)
            testCase.assumeTrue(outlierCase.available, ...
                'Run tools/reference_outliers.py to generate fixtures.');
            testCase.verifyDetectorCase(outlierCase);
        end
    end

    methods (Access = private)
        function verifyDetectorCase(testCase, entry)
            testCase.verifyEqual(entry.metadata.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            testCase.verifyEqual(entry.metadata.ikplsVersion,'6.1.2');
            testCase.verifyEqual(entry.metadata.pcaSolver,'full');
            Xtrain = OutliersReferenceTest.unpack(entry.Xtrain);
            ytrain = OutliersReferenceTest.unpack(entry.Ytrain);
            Xcal = OutliersReferenceTest.unpack(entry.Xcal);
            ycal = OutliersReferenceTest.unpack(entry.Ycal);
            Xtest = OutliersReferenceTest.unpack(entry.Xtest);
            ytest = OutliersReferenceTest.unpack(entry.Ytest);
            model = OutliersReferenceTest.makeModel(entry);
            model = model.fit(Xtrain,ytrain);
            settings = jsondecode(entry.detectorOptionsJson);
            optionArguments = namedargs2cell(settings);
            constructor = str2func(['patworks.outliers.' entry.detectorKind]);
            template = constructor(model,optionArguments{:});
            detector = template.fit(Xcal,ycal);

            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(detector.IsFitted);
            testCase.verifyEqual(detector.NumFeaturesIn,entry.numFeaturesIn);
            testCase.verifyEqual(detector.NumModelFeatures,entry.numModelFeatures);
            testCase.verifyEqual(detector.NumComponents,entry.numComponents);
            testCase.verifyEqual(detector.NumSamples,entry.numSamples);
            if strcmp(entry.detectorKind,'DModX') && ...
                    (strcmp(entry.name,'selected_pca_dmodx_raw_width_dof') || ...
                    size(Xcal,1) ~= entry.numSamples)
                % Upstream sets the DModX F limit with the raw width; PATworks
                % uses the model-input width, where the residual lives. The
                % statistics do not depend on the width (it cancels).
                % Upstream also divides the SSE of the Xcal rows by the
                % model's sample count; PATworks (since 1.0) uses the
                % rows of Xcal, so its values are the upstream ones times
                % sqrt((Ncal-A-A0)/(Nmodel-A-A0)).
                testCase.verifyDModXDepartures(detector,entry,Xcal,Xtest);
                return
            end
            if strcmp(entry.detectorKind,'HotellingT2')
                testCase.verifyHotellingDepartures(template,detector,entry,Xcal,Xtest);
                return
            end
            if strcmp(entry.detectorKind,'StudentizedResiduals')
                testCase.verifyStudentizedDepartures(template,detector,entry, ...
                    Xcal,ycal,Xtest,ytest);
                return
            end
            testCase.compare(detector.CriticalValue,entry.criticalValue);
            testCase.compare(detector.predictResiduals(Xcal,ycal),entry.calStats);
            testCase.compare(detector.predictResiduals(Xtest,ytest),entry.testStats);
            testCase.compare(detector.predictResiduals(Xtest,ytest,Validate=false), ...
                entry.uncheckedStats);
            testCase.compare(detector.predict(Xcal,ycal),entry.calLabels);
            testCase.compare(detector.predict(Xtest,ytest),entry.testLabels);
            [statistics,fitted] = template.fitPredictResiduals(Xcal,ycal);
            testCase.compare(fitted.CriticalValue,entry.criticalValue);
            testCase.compare(detector.scoreSamples(Xtest),entry.scoreSamples);
            [labels,labelModel] = template.fitPredict(Xcal,ycal);
            testCase.compare(labelModel.CriticalValue,entry.criticalValue);
            if strcmp(entry.detectorKind,'DModX')
                % Since 1.0 fitPredict and fitPredictResiduals treat XCAL
                % as the workset and apply the SIMCA correction
                % sqrt(N/(N-A-A0)); upstream does not.
                rows = size(Xcal,1);
                factor = sqrt(rows/(rows-entry.numComponents-detector.A0));
                expected = factor*OutliersReferenceTest.unpack(entry.fitStats);
                testCase.verifyEqual(statistics,expected,AbsTol=2e-9,RelTol=5e-9);
                testCase.verifyEqual(detector.predictResiduals(Xcal,Workset=true), ...
                    expected,AbsTol=2e-9,RelTol=5e-9);
                expectedLabels = ones(size(expected));
                expectedLabels(statistics > detector.CriticalValue) = -1;
                testCase.verifyEqual(labels,expectedLabels);
            else
                testCase.compare(statistics,entry.fitStats);
                testCase.compare(labels,entry.fitLabels);
            end
            if strcmp(entry.detectorKind,'DModX')
                testCase.compare(detector.TrainSSE,entry.trainSSE);
                testCase.compare(detector.A0,entry.meanAdjustment);
            end
            if strcmp(entry.modelKind,'pca')
                testCase.verifyPCA(detector.Estimator,entry);
            end
        end

        function verifyHotellingDepartures(testCase, template, detector, entry, Xcal, Xtest)
            % Upstream divides PLS scores by N-divisor variances and uses
            % the limit A(N-1)/(N-A)*F. PATworks (since 1.0) uses N-1
            % score variances for every model, so PLS T² is the upstream
            % value times (N-1)/N (PCA is unchanged), and CriticalValue is
            % the exact new-row limit A(N^2-1)/(N(N-A))*F, the upstream
            % limit times (N+1)/N (Tracy, Young & Mason 1992). Labels
            % follow from those two.
            n = entry.numSamples;
            statScale = 1;
            if ~strcmp(entry.modelKind,'pca')
                statScale = (n-1)/n;
            end
            unpack = @OutliersReferenceTest.unpack;
            tol = {'AbsTol',2e-9,'RelTol',5e-9};
            critical = unpack(entry.criticalValue)*(n+1)/n;
            testCase.verifyEqual(detector.CriticalValue,critical,tol{:});
            testCase.verifyEqual(detector.PredictionLimit,critical,tol{:});
            calStats = statScale*unpack(entry.calStats);
            testStats = statScale*unpack(entry.testStats);
            testCase.verifyEqual(detector.predictResiduals(Xcal),calStats,tol{:});
            testCase.verifyEqual(detector.predictResiduals(Xtest),testStats,tol{:});
            testCase.verifyEqual(detector.predictResiduals(Xtest,Validate=false), ...
                statScale*unpack(entry.uncheckedStats),tol{:});
            testCase.verifyEqual(detector.scoreSamples(Xtest),statScale*unpack(entry.scoreSamples),tol{:});
            labels = @(values) 1 - 2*(values > critical);
            testCase.verifyEqual(detector.predict(Xcal),labels(calStats));
            testCase.verifyEqual(detector.predict(Xtest),labels(testStats));
            [statistics,fitted] = template.fitPredictResiduals(Xcal);
            testCase.verifyEqual(fitted.CriticalValue,critical,tol{:});
            testCase.verifyEqual(statistics,statScale*unpack(entry.fitStats),tol{:});
            testCase.verifyEqual(template.fitPredict(Xcal),labels(statistics));
            if strcmp(entry.modelKind,'pca')
                testCase.verifyPCA(detector.Estimator,entry);
            end
        end

        function verifyDModXDepartures(testCase, detector, entry, Xcal, Xtest)
            degrees = entry.numModelFeatures - entry.numComponents;
            sampleDegrees = size(Xcal,1) - entry.numComponents - detector.A0;
            upstreamDegrees = entry.numSamples - entry.numComponents - detector.A0;
            factor = sqrt(sampleDegrees/upstreamDegrees);
            expectedLimit = sqrt(patworks.outliers.internal.fQuantile( ...
                detector.Confidence, degrees, sampleDegrees*degrees));
            testCase.verifyEqual(detector.CalibrationRows, size(Xcal,1));
            testCase.verifyEqual(detector.CriticalValue, expectedLimit, RelTol=1e-12);
            testCase.verifyEqual(detector.predictResiduals(Xcal), ...
                factor*OutliersReferenceTest.unpack(entry.calStats), AbsTol=2e-9, RelTol=5e-9);
            testCase.verifyEqual(detector.predictResiduals(Xtest), ...
                factor*OutliersReferenceTest.unpack(entry.testStats), AbsTol=2e-9, RelTol=5e-9);
            testCase.compare(detector.TrainSSE,entry.trainSSE);
            statistics = detector.predictResiduals(Xtest);
            expectedLabels = ones(size(statistics));
            expectedLabels(statistics > expectedLimit) = -1;
            testCase.verifyEqual(detector.predict(Xtest), expectedLabels);
        end

        function verifyStudentizedDepartures(testCase, template, detector, entry, ...
                Xcal, ycal, Xtest, ytest)
            % Since 1.0 the values use the calibration statistics (XCAL):
            % s^2 = SSE/(n-A-1) and h = 1/n + centred score leverage, with
            % e/(s*sqrt(1-h)) for calibration rows (Workset=true, fitPredict*)
            % and e/(s*sqrt(1+h)) for new samples. Upstream (and PATworks up
            % to 0.20) used each batch's own SD and uncentred T'T, so the
            % values are recomputed here; the upstream values still pin the
            % residuals: upstream.*sqrt(1-hs) is proportional to e per response.
            tolerance = {'AbsTol',2e-9,'RelTol',5e-9};
            [calWorkset, ~] = OutliersReferenceTest.studentizedExpected(detector,Xcal,ycal,Xcal,ycal);
            [~, testNew] = OutliersReferenceTest.studentizedExpected(detector,Xcal,ycal,Xtest,ytest);
            critical = patworks.outliers.internal.linearPercentile(calWorkset,detector.Confidence);
            testCase.verifyEqual(detector.CriticalValue,critical,tolerance{:});
            testCase.verifyEqual(detector.predictResiduals(Xcal,ycal,Workset=true),calWorkset,tolerance{:});
            testCase.verifyEqual(detector.predictResiduals(Xtest,ytest),testNew,tolerance{:});
            testCase.verifyEqual(detector.predictResiduals(Xtest,ytest,Validate=false),testNew,tolerance{:});
            labels = ones(size(testNew));
            labels(testNew > critical) = -1;
            testCase.verifyEqual(detector.predict(Xtest,ytest),labels);
            [statistics,fitted] = template.fitPredictResiduals(Xcal,ycal);
            testCase.verifyEqual(statistics,calWorkset,tolerance{:});
            testCase.verifyEqual(fitted.CriticalValue,critical,tolerance{:});
            testCase.verifyUpstreamResiduals(detector,Xcal,ycal,entry.calStats);
            testCase.verifyUpstreamResiduals(detector,Xtest,ytest,entry.testStats);
        end

        function verifyUpstreamResiduals(testCase, detector, X, y, packed)
            upstream = OutliersReferenceTest.unpack(packed);
            [e, ~] = OutliersReferenceTest.residualsAndScores(detector,X,y);
            Z = patworks.outliers.internal.applyPrefix(X,detector.Preprocessing,struct());
            hs = patworks.outliers.internal.leverage(Z,detector.Estimator);
            u = reshape(upstream,size(e,2),[]).';
            ratio = u.*sqrt(1-hs)./e;
            usable = abs(e) > 1e-8*max(abs(e),[],'all') & isfinite(ratio);
            for column = 1:size(e,2)
                r = ratio(usable(:,column),column);
                testCase.verifyEqual(r,repmat(r(1),size(r)),RelTol=1e-6);
            end
        end

        function verifyPCA(testCase, model, entry)
            expectedComponents = OutliersReferenceTest.unpack(entry.pcaComponents);
            signs = sign(sum(model.Components.*expectedComponents,2));
            signs(signs == 0) = 1;
            testCase.compare(model.Components.*signs,entry.pcaComponents);
            testCase.compare(model.Mean(:),entry.pcaMean);
            testCase.compare(model.ExplainedVariance,entry.pcaVariance);
            testCase.compare(model.ExplainedVarianceRatio,entry.pcaVarianceRatio);
            testCase.compare(model.SingularValues,entry.pcaSingularValues);
            testCase.compare(model.NoiseVariance,entry.pcaNoiseVariance);
        end

        function compare(testCase, actual, packed)
            expected = OutliersReferenceTest.unpack(packed);
            testCase.verifyEqual(size(actual),size(expected));
            testCase.verifyEqual(double(actual),expected,AbsTol=2e-9,RelTol=5e-9);
        end
    end

    methods (Static, Access = private)
        function [workset, newSamples] = studentizedExpected(detector, Xcal, ycal, X, y)
            [ec, Tc] = OutliersReferenceTest.residualsAndScores(detector,Xcal,ycal);
            [e, T] = OutliersReferenceTest.residualsAndScores(detector,X,y);
            n = size(Tc,1); A = size(Tc,2);
            center = mean(Tc,1); C = Tc-center; G = C.'*C;
            h = 1/n + sum(((T-center)/G).*(T-center),2);
            s = sqrt(sum(ec.^2,1)/(n-A-1));
            workset = reshape((e./(s.*sqrt(1-h))).',[],1);
            newSamples = reshape((e./(s.*sqrt(1+h))).',[],1);
        end

        function [e, T] = residualsAndScores(detector, X, y)
            Z = patworks.outliers.internal.applyPrefix(X,detector.Preprocessing,struct());
            T = double(detector.Estimator.transform(Z));
            predictions = double(detector.Estimator.predict(Z));
            y = double(y);
            if isvector(y) && numel(y) == size(X,1)
                y = y(:);
            end
            e = y - predictions;
        end

        function model = makeModel(entry)
            settings = jsondecode(entry.modelOptionsJson);
            if any(strcmp(entry.modelKind,{'pls','plsda'})) && ~isfield(settings,'Scale')
                settings.Scale = true; % fixtures were generated with autoscaling
            end
            optionArguments = namedargs2cell(settings);
            switch entry.modelKind
                case 'pca'
                    model = patworks.decomposition.PCA(optionArguments{:});
                case 'pls'
                    model = patworks.regression.PLS(optionArguments{:});
                case 'plsda'
                    model = patworks.classification.PLSDA(optionArguments{:});
            end
            configs = jsondecode(entry.prefixJson);
            steps = cell(1,numel(configs)+1);
            for index = 1:numel(configs)
                config = configs(index);
                switch config.kind
                    case 'StandardScaler'
                        steps{index} = patworks.preprocessing.StandardScaler();
                    case 'SNV'
                        steps{index} = patworks.preprocessing.SNV();
                    case 'IndexSelector'
                        steps{index} = patworks.preprocessing.IndexSelector( ...
                            Features=config.features);
                end
            end
            if ~isempty(configs)
                steps{end} = model;
                model = patworks.Pipeline(steps);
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
