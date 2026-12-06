classdef MultiBlockExpansionTest < matlab.unittest.TestCase
    %MultiBlockExpansionTest - Align independent spectral blocks by identity
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function closeNumericIdsRemainDistinct(testCase)
            [blocks,y] = data();
            ids = 1+(0:19).'*eps;
            blocks.nir.SampleIDs = ids;
            blocks.raman.SampleIDs = flipud(ids);
            fitted = fit(patworks.regression.MultiBlockRegressor(Estimator=estimator()), ...
                blocks,y,SampleIDs=ids);
            testCase.verifyEqual(numel(unique(fitted.TrainingSampleIDs)),20);
        end
        function rowMetadataFollowsEachBlocksReordering(testCase)
            [blocks,y,ids,testBlocks,expected] = data();
            offsets = (1:20).';
            testOffsets = [4;7;2;11];
            blocks.raman.Data = blocks.raman.Data+offsets;
            blocks.raman.SampleMetadata = struct('offset',offsets);
            testBlocks.raman.Data = testBlocks.raman.Data+testOffsets;
            testBlocks.raman.SampleMetadata = struct('offset',testOffsets);
            prefix = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@(X,M) X-M.offset,MetadataFields="offset");
            fitted = fit(patworks.regression.MultiBlockRegressor( ...
                Estimator=estimator(),Preprocessing=struct('raman',prefix)), ...
                blocks,y,SampleIDs=ids);
            testCase.verifyEqual(fitted.predict(testBlocks),expected,AbsTol=3e-10);
        end
        function shuffledBlocksPredictInFirstBlockSampleOrder(testCase)
            [blocks,y,ids,testBlocks,expected] = data();
            template = patworks.regression.MultiBlockRegressor(Estimator=estimator());
            fitted = template.fit(blocks,y,SampleIDs=ids);
            [predicted,actualIDs] = fitted.predict(testBlocks);
            testCase.verifyEqual(predicted,expected,AbsTol=3e-10);
            testCase.verifyEqual(actualIDs,testBlocks.nir.SampleIDs);
            testCase.verifyFalse(template.IsFitted);
        end
        function individualBlockFeatureWidthsCannotBeExchanged(testCase)
            [blocks,y,ids,testBlocks] = data();
            fitted = fit(patworks.regression.MultiBlockRegressor(Estimator=estimator()), ...
                blocks,y,SampleIDs=ids);
            testBlocks.nir.Data = testBlocks.nir.Data(:,1:2);
            testBlocks.raman.Data = [testBlocks.raman.Data,ones(size(testBlocks.raman.Data,1),1)];
            testCase.verifyError(@() fitted.predict(testBlocks), ...
                'patworks:regression:BlockFeatureMismatch');
        end
        function duplicateIdsAndMissingNamedBlocksAreRejected(testCase)
            [blocks,y,ids,testBlocks] = data();
            fitted = fit(patworks.regression.MultiBlockRegressor(Estimator=estimator()), ...
                blocks,y,SampleIDs=ids);
            testBlocks.raman.SampleIDs(2) = testBlocks.raman.SampleIDs(1);
            testCase.verifyError(@() fitted.predict(testBlocks), ...
                'patworks:regression:DuplicateSampleIDs');
            testCase.verifyError(@() fitted.predict(rmfield(testBlocks,'raman')), ...
                'patworks:regression:BlockNamesMismatch');
        end
        function strictAlignmentRejectsMissingSamples(testCase)
            [blocks,y,ids] = data();
            blocks.raman.Data = blocks.raman.Data(2:end,:);
            blocks.raman.SampleIDs = blocks.raman.SampleIDs(2:end);
            testCase.verifyError(@() fit(patworks.regression.MultiBlockRegressor( ...
                Estimator=estimator()),blocks,y,SampleIDs=ids), ...
                'patworks:regression:SampleIDsMismatch');
        end
        function explicitInnerJoinReportsWhichSamplesWereRetained(testCase)
            [blocks,y,ids,testBlocks,expected] = data();
            blocks.raman.Data = blocks.raman.Data(2:end,:);
            blocks.raman.SampleIDs = blocks.raman.SampleIDs(2:end);
            fitted = fit(patworks.regression.MultiBlockRegressor( ...
                Estimator=estimator(),Join='inner'),blocks,y,SampleIDs=ids);
            testCase.verifyEqual(numel(fitted.TrainingSampleIDs),numel(ids)-1);
            testCase.verifyFalse(ismember("s20",fitted.TrainingSampleIDs));
            testCase.verifyEqual(fitted.predict(testBlocks),expected,AbsTol=3e-10);
        end
        function transformUsesCalibrationBlockMeans(testCase)
            [blocks,y,ids,testBlocks] = data();
            fitted = fit(patworks.regression.MultiBlockRegressor(Estimator=estimator()), ...
                blocks,y,SampleIDs=ids);
            [actual,actualIDs] = fitted.transform(testBlocks);
            raman = flipud(testBlocks.raman.Data);
            expected = [testBlocks.nir.Data-mean(blocks.nir.Data), ...
                raman-mean(blocks.raman.Data)];
            testCase.verifyEqual(actual,expected,AbsTol=1e-13);
            testCase.verifyEqual(actualIDs,testBlocks.nir.SampleIDs);
        end
        function responseRowOrderIsTakenFromExplicitSampleIds(testCase)
            [blocks,y,ids,testBlocks,expected] = data();
            fitted = fit(patworks.regression.MultiBlockRegressor(Estimator=estimator()), ...
                blocks,flipud(y),SampleIDs=flipud(ids));
            testCase.verifyEqual(fitted.predict(testBlocks),expected,AbsTol=3e-10);
        end
        function blockScalingAndPersistenceDoNotChangeModelPredictions(testCase)
            [blocks,y,ids,testBlocks,expected] = data();
            fitted = fit(patworks.regression.MultiBlockRegressor( ...
                Estimator=estimator(),BlockScaling='unit-variance'),blocks,y,SampleIDs=ids);
            folder = fullfile(fileparts(fileparts(mfilename('fullpath'))),'artifacts');
            file = [tempname(folder),'.mat'];
            testCase.addTeardown(@() delete(file));
            save(file,'fitted'); restored = load(file,'fitted');
            testCase.verifyEqual(restored.fitted.predict(testBlocks),expected,AbsTol=3e-10);
            testCase.verifyTrue(all(fitted.BlockScale>0));
        end
    end
end

function model = estimator()
    model = patworks.regression.PLS(NumComponents=3,Scale=false);
end

function [blocks,y,ids,testBlocks,expected] = data()
    t = linspace(-1.4,1.5,20).';
    ids = "s"+string((1:20).');
    blocks.nir = struct('Data',[t,t.^2,t.^3]+[4 2 -1],'SampleIDs',ids);
    blocks.raman = struct('Data',[2*flipud(t),flipud(t).^2]+[-3 9], ...
        'SampleIDs',flipud(ids));
    y = [2*t+.5*t.^2,t.^3-.2*t];
    u = [-1.1;-.2;.4;1.3];
    testIDs = "new"+string((1:4).');
    testBlocks.nir = struct('Data',[u,u.^2,u.^3]+[4 2 -1],'SampleIDs',testIDs);
    testBlocks.raman = struct('Data',[2*flipud(u),flipud(u).^2]+[-3 9], ...
        'SampleIDs',flipud(testIDs));
    expected = [2*u+.5*u.^2,u.^3-.2*u];
end
