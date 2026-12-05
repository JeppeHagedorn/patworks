classdef LearnStructuredSheetsTest < matlab.unittest.TestCase
    %LearnStructuredSheetsTest - Check training boundaries in Learn sheets
    properties (TestParameter)
        Sheet = {'cornCalibrationTransfer','cornGLSWFiltering', ...
            'cornMultiblockFusion','fluorescenceMultiwayModels', ...
            'cornDeploymentMonitoring'}
    end
    methods (TestMethodSetup)
        function nativeFixtureLoader(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'tests')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root,'tests','+learnstructuredtest','shadow')));
            clearStudyLoader();
            testCase.addTeardown(@clearStudyLoader);
            testCase.assertEqual(string(which('patworks.datasets.loadStudy')), ...
                string(fullfile(root,'tests','+learnstructuredtest','shadow', ...
                '+patworks','+datasets','loadStudy.m')));
            original=findall(groot,'Type','figure');
            visible=get(groot,'DefaultFigureVisible');
            testCase.addTeardown(@() set(groot,'DefaultFigureVisible',visible));
            testCase.addTeardown(@() closeNewFigures(original));
            set(groot,'DefaultFigureVisible','off');
            learnstructuredtest.demoData('corn',learnstructuredtest.cornData());
            learnstructuredtest.demoData('dorrit',learnstructuredtest.tensorData());
            testCase.addTeardown(@() learnstructuredtest.demoData());
        end
    end
    methods (Test)
        function sheetReturnsScalarMetricsAndPreservesTheSession(testCase,Sheet)
            stream=RandStream.getGlobalStream(); state=stream.State; originalPath=path;
            unrelated=figure('Visible','off','Name','Unrelated caller figure');
            [result,console]=learnstructuredtest.runSheet(Sheet);
            testCase.verifyEqual(string(result.Name),string(Sheet));
            testCase.verifyEqual(string(result.Status),"passed");
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
            testCase.verifyEqual(path,originalPath);
            testCase.verifyTrue(isgraphics(unrelated));
            testCase.verifyGreaterThanOrEqual(numel(result.Figures),2);
            testCase.verifyLessThanOrEqual(numel(result.Figures),4);
            testCase.verifyTrue(all(isgraphics(result.Figures,'figure')));
            testCase.verifyFalse(any(result.Figures==unrelated));
            verifyMetrics(testCase,result.Metrics);
            testCase.verifyFalse(contains(console,'PrivateStructuredFixture'));
            for index=1:numel(result.Figures)
                testCase.verifyEqual(result.Figures(index).Color,[1 1 1]);
                axesHandles=findall(result.Figures(index),'Type','axes');
                for position=1:numel(axesHandles)
                    testCase.verifyEqual(string(axesHandles(position).FontName),"Helvetica");
                    testCase.verifyEqual(axesHandles(position).FontSize,14);
                end
            end
        end
        function transferUsesDisjointStandardsAndCalibratedTargetToSourceMaps(testCase)
            first=learnstructuredtest.runSheet('cornCalibrationTransfer');
            testCase.verifyEqual(first.Rows.Calibration,(1:40).');
            testCase.verifyEqual(first.Rows.Standards,(41:60).');
            testCase.verifyEqual(first.Rows.Test,(61:80).');
            testCase.verifyTrue(first.Models.DS.SourceProvided);
            testCase.verifyTrue(first.Models.PDS.SourceProvided);
            testCase.verifySize(first.Predictions.DS,[20 1]);
            testCase.verifyNotEmpty(first.Models.PDS.T);
            changed=learnstructuredtest.cornData();
            changed=learnstructuredtest.perturbCornHoldout(changed);
            learnstructuredtest.demoData('corn',changed);
            second=learnstructuredtest.runSheet('cornCalibrationTransfer');
            testCase.verifyEqual(second.Models.DS.V,first.Models.DS.V,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.DS.B,first.Models.DS.B,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.PDS.T,first.Models.PDS.T,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.PDS.Bias,first.Models.PDS.Bias,AbsTol=1e-12);
            verifyPointModel(testCase,first.Models.Master,second.Models.Master);
        end
        function glswLearnsOnlyThePairedStandards(testCase)
            data=learnstructuredtest.cornData();
            first=learnstructuredtest.runSheet('cornGLSWFiltering');
            testCase.verifyEqual(first.Models.Filter.NumNuisanceRows,20);
            testCase.verifyEqual(first.Rows.Standards,(41:60).');
            testCase.verifyEqual(first.Models.Filter.Offset, ...
                mean(data.Blocks.mp5(41:60,:)-data.Blocks.m5(41:60,:),1),AbsTol=1e-12);
            learnstructuredtest.demoData('corn',learnstructuredtest.perturbCornHoldout(data));
            second=learnstructuredtest.runSheet('cornGLSWFiltering');
            testCase.verifyEqual(second.Models.Filter.Basis,first.Models.Filter.Basis,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.Filter.Attenuations,first.Models.Filter.Attenuations,AbsTol=1e-12);
            verifyPointModel(testCase,first.Models.Filtered,second.Models.Filtered);
        end
        function multiblockPredictionAlignsIdsAndFitsTrainingPrefixesOnly(testCase)
            data=learnstructuredtest.cornData();
            first=learnstructuredtest.runSheet('cornMultiblockFusion');
            testCase.verifyEqual(first.Rows.Train,(1:60).');
            testCase.verifyEqual(first.Rows.Test,(61:80).');
            testCase.verifyEqual(first.Models.Fused.FittedPreprocessing.m5.Mean, ...
                mean(data.Blocks.m5(1:60,:),1),AbsTol=1e-12);
            testCase.verifyEqual(first.Predictions.SampleIDs,string(data.SampleIDs(61:80)));
            learnstructuredtest.demoData('corn',learnstructuredtest.perturbCornHoldout(data));
            second=learnstructuredtest.runSheet('cornMultiblockFusion');
            testCase.verifyEqual(second.Models.Fused.Model.Coef,first.Models.Fused.Model.Coef,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.Fused.BlockScale,first.Models.Fused.BlockScale,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.Fused.TrainingSampleIDs,first.Models.Fused.TrainingSampleIDs);
        end
        function tensorInferenceKeepsTrainingPatternsAndSampleModeFixed(testCase)
            data=learnstructuredtest.tensorData();
            first=learnstructuredtest.runSheet('fluorescenceMultiwayModels');
            train=first.Rows.Train; test=first.Rows.Test;
            testCase.verifyEmpty(intersect(train,test));
            testCase.verifyEqual(sort([train;test]),(1:size(data.Tensor,data.SampleMode)).');
            testCase.verifyEqual(first.Models.CP.SampleMode,data.SampleMode);
            testCase.verifyEqual(first.Models.CP.ModeSizes(data.SampleMode),numel(train));
            testCase.verifySize(first.Predictions.CPScores,[numel(test) first.Models.CP.NumComponents]);
            changed=learnstructuredtest.perturbTensorHoldout(data,test);
            learnstructuredtest.demoData('dorrit',changed);
            second=learnstructuredtest.runSheet('fluorescenceMultiwayModels');
            testCase.verifyEqual(second.Models.CP.FeatureBasis,first.Models.CP.FeatureBasis,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.Tucker.FeatureBasis,first.Models.Tucker.FeatureBasis,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.PCA.Mean,first.Models.PCA.Mean,AbsTol=1e-12);
            testCase.verifyEqual(second.Rows.Train,train);
        end
        function monitoringRetainsItsReferenceAcrossInstrumentCohorts(testCase)
            data=learnstructuredtest.cornData();
            first=learnstructuredtest.runSheet('cornDeploymentMonitoring');
            testCase.verifyFalse(first.Metrics.TemporalValidation);
            testCase.verifyEqual(first.Models.Monitor.NumSamples,60);
            testCase.verifyEqual(first.Models.Monitor.Preprocessing.Mean,mean(data.Blocks.m5(1:60,:),1),AbsTol=1e-12);
            testCase.verifyEqual(first.Reports.Master.ReferenceSamples,60);
            testCase.verifyEqual(first.Reports.MP5.Samples,20);
            learnstructuredtest.demoData('corn',learnstructuredtest.perturbCornHoldout(data));
            second=learnstructuredtest.runSheet('cornDeploymentMonitoring');
            testCase.verifyEqual(second.Models.Monitor.QThreshold,first.Models.Monitor.QThreshold,AbsTol=1e-12);
            testCase.verifyEqual(second.Models.Monitor.ReferenceMean,first.Models.Monitor.ReferenceMean,AbsTol=1e-12);
            verifyPointModel(testCase,first.Models.Point,second.Models.Point);
        end
    end
end

function clearStudyLoader()
    clear patworks.datasets.loadStudy
end

function verifyPointModel(testCase,first,second)
    testCase.verifyEqual(second.Steps{1}.Mean,first.Steps{1}.Mean,AbsTol=1e-12);
    testCase.verifyEqual(second.Steps{end}.Coef,first.Steps{end}.Coef,AbsTol=1e-12);
end
function verifyMetrics(testCase,metrics)
    names=fieldnames(metrics);
    testCase.verifyNotEmpty(names);
    for index=1:numel(names)
        value=metrics.(names{index});
        numeric=(isnumeric(value) || islogical(value)) && isscalar(value) && isreal(value) && isfinite(value);
        text=(isstring(value) && isscalar(value) && ~ismissing(value)) || ischar(value) && isrow(value);
        testCase.verifyTrue(numeric || text,"Metrics must be finite scalars or scalar text.");
    end
    testCase.verifyNotEmpty(jsonencode(metrics));
end
function closeNewFigures(original)
    current=findall(groot,'Type','figure');
    delete(current(~ismember(current,original)));
end
