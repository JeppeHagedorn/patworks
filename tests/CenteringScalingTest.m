classdef CenteringScalingTest < matlab.unittest.TestCase
    %CenteringScalingTest - Verify fitted scaling and fold-local references
    properties (TestParameter)
        dispersion = {"none","sample-std","mad","iqr","range","maxabs","rms","level","vast","log-decay"}
    end
    methods (TestClassSetup)
        function addProject(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Unit','Native','Preprocessing'})
        function meanCenterCentersColumnsReversiblyAndIsolatesFolds(t)
            X = [1 4 10; 3 8 20; 5 12 30];
            proto = patworks.preprocessing.MeanCenter();
            [Yc, fitted] = proto.fitTransform(X);
            t.verifyFalse(proto.IsFitted);
            t.verifyTrue(fitted.IsFitted);
            t.verifyEqual(fitted.Mean, [3 8 20], AbsTol=1e-14);
            t.verifyEqual(fitted.Scale, [1 1 1], AbsTol=0);
            t.verifyEqual(fitted.NumSamples, 3);
            t.verifyEqual(Yc, [-2 -4 -10; 0 0 0; 2 4 10], AbsTol=1e-14);
            query = [4 10 25; 0 2 5];
            Yq = fitted.transform(query);
            t.verifyEqual(Yq, query - [3 8 20], AbsTol=1e-14);
            t.verifyEqual(fitted.inverseTransform(Yq), query, AbsTol=1e-14);
            t.verifyEqual(fitted.getFeatureNamesOut(["a","b","c"]), ["a","b","c"]);

            % Verify fold-local centering inside crossValidate
            Xcv = [1 2; 3 4; 5 6; 10 20; 12 24; 14 28];
            ycv = sum(Xcv, 2);
            pipe = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=1, Scale=false)});
            res = patworks.modelSelection.crossValidate(pipe, Xcv, ycv, ...
                FoldIDs=[1;1;1;2;2;2], Scoring="rmse", ReturnModels=true, NJobs=1);
            t.verifyEqual(res.FittedModels{1}.Steps{1}.Mean, mean(Xcv(4:6,:), 1), AbsTol=1e-14);
            t.verifyEqual(res.FittedModels{2}.Steps{1}.Mean, mean(Xcv(1:3,:), 1), AbsTol=1e-14);
        end

        function variableScaleUsesDeclaredFormula(t,dispersion)
            X = [1 5;2 1;4 4;9 2];
            expected = struct('none',[1 1],'sample_std',std(X,0,1), ...
                'mad',[1.5 1.5],'iqr',[3.5 2.5],'range',[8 4], ...
                'maxabs',[9 5],'rms',sqrt(sum(X.^2,1)/4), ...
                'level',[4 3],'vast',var(X,0,1)./[4 3], ...
                'log_decay',[1 exp(-1/0.3)]);
            scale = expected.(replace(dispersion,"-","_"));
            fitted = patworks.preprocessing.VastScaler(Center="median",Scaling=dispersion).fit(X);
            Y = fitted.transform([6 3;5 4]);
            t.verifyEqual(fitted.CenterValues,[3 3]);
            t.verifyEqual(fitted.Scale,scale,AbsTol=1e-12);
            t.verifyEqual(Y,([6 3;5 4]-[3 3])./scale,AbsTol=1e-12);
            t.verifyEqual(fitted.inverseTransform(Y),[6 3;5 4],AbsTol=1e-12);
        end

        function robustAndZeroScaleKeepPredictionReversible(t)
            X = [0 2;0 2;0 2;10 2];
            fitted = patworks.preprocessing.VastScaler(Center="median",Scaling="mad").fit(X);
            t.verifyEqual(fitted.UnitScaleMask,[true true]);
            t.verifyEqual(fitted.transform([100 3]),[100 1]);
            t.verifyEqual(fitted.inverseTransform([100 1]),[100 3]);
        end

        function oneCalibrationRowRespectsStatisticRequirements(t)
            t.verifyError(@() patworks.preprocessing.VastScaler(Scaling="sample-std").fit([2 4]), ...
                'patworks:preprocessing:InsufficientRows');
            model = patworks.preprocessing.VastScaler(Scaling="rms").fit([2 4]);
            t.verifyEqual(model.transform([4 8]),[1 1]);
        end

        function columnPoissonUsesCalibratedOffset(t)
            X = [0 1 4;0 3 8;0 2 6];
            fitted = patworks.preprocessing.PoissonScaler(OffsetPercent=5).fit(X);
            expected = sqrt([0 2 6]+0.3);
            t.verifyEqual(fitted.Scale,expected,AbsTol=1e-14);
            testX = [8 28 400;20 -7 9];
            t.verifyEqual(fitted.transform(testX),testX./expected,AbsTol=2e-13);
            t.verifyEqual(fitted.inverseTransform(fitted.transform(testX)),testX,AbsTol=2e-13);
        end

        function rowPoissonDoesNotUseOtherPredictionRows(t)
            fitted = patworks.preprocessing.PoissonScaler(Dimension="samples",OffsetPercent=5).fit([1 3;2 8]);
            X = [4 8;1e5 3e5];
            Y = fitted.transform(X);
            t.verifyEqual(fitted.Offset,.25);
            t.verifyEqual(fitted.transform(X(1,:)),X(1,:)/2.5,AbsTol=1e-13);
            t.verifyEqual(fitted.transform(X(1,:)),Y(1,:),AbsTol=1e-13);
            t.verifyEqual(fitted.inverseTransform(fitted.transform(X), ...
                RowFactors=fitted.scaleFactors(X)),X,AbsTol=1e-9);
        end

        function poissonZeroMeanIsUnitWhenUnregularized(t)
            f = patworks.preprocessing.PoissonScaler(OffsetPercent=0).fit([-5 -1;5 -3]);
            t.verifyEqual(f.Scale,[1 sqrt(2)],AbsTol=1e-12);
        end

        function blocksRespectNoncontiguousMembership(t)
            X = [1 2 8 4;7 2 6 9;3 2 4 8;9 2 2 3];
            block = patworks.preprocessing.BlockScaler(VariableGroups=["a","b","a","c"]).fit(X);
            Y = block.transform(X);
            t.verifyEqual(sum(var(Y(:,[1 3]),0,1)),1,AbsTol=1e-12);
            t.verifyEqual(Y(:,2),zeros(4,1));
            t.verifyEqual(var(Y(:,4)),1,AbsTol=1e-12);
            t.verifyEqual(block.inverseTransform(Y),X,AbsTol=1e-12);
        end

        function centroidWeightsClassesAndPoolsWithinClassVariation(t)
            X = [1 3;3 1;9 5;12 5;15 5];
            labels = struct('GroupLabels',["a";"a";"b";"b";"b"]);
            f = patworks.preprocessing.GroupCenter(Mode="centroid",PooledScale=true).fit(X,Metadata=labels);
            expectedScale = sqrt([20 2]/3);
            t.verifyEqual(f.Centroid,[7 3.5]);
            t.verifyEqual(f.Scale,expectedScale,AbsTol=1e-13);
            t.verifyEqual(f.transform([8 2]),[1 -1.5]./expectedScale,AbsTol=1e-12);
            t.verifyEqual(f.inverseTransform(f.transform(X)),X,AbsTol=1e-12);
        end

        function withinGroupCenterPreservesKnownOffsets(t)
            X = [1 3;3 1;5 11;7 13];
            labels = struct('Batch',[1;1;3;3]);
            f = patworks.preprocessing.GroupCenter(MetadataField="Batch").fit(X,Metadata=labels);
            testMetadata = struct('Batch',[3;1]);
            Y = f.transform([7 13;4 1],Metadata=testMetadata);
            t.verifyEqual(Y,[1 1;2 -1]);
            t.verifyEqual(f.inverseTransform(Y,Metadata=testMetadata),[7 13;4 1]);
            t.verifyError(@() f.transform([8 8],Metadata=struct('Batch',2)),'patworks:preprocessing:UnseenGroup');
            t.verifyError(@() f.transform([8 8]),'patworks:preprocessing:MissingGroupLabels');
        end

        function unseenGroupCanUseAnExplicitCalibrationCentroid(t)
            f = patworks.preprocessing.GroupCenter(UnseenGroup="centroid").fit([1 3;3 1;10 10], ...
                Metadata=struct('GroupLabels',[1;1;3]));
            t.verifyEqual(f.transform([8 9],Metadata=struct('GroupLabels',2)),[2 3]);
        end

        function pqnLearnsMedianOfL1SpectraAndIgnoresDilution(t)
            shape = [1 2 4 8 16];
            X = [0.5;2;7].*shape;
            f = patworks.preprocessing.PQN().fit(X);
            query = [3 6 12 24 95;10 20 40 81 161];
            t.verifyEqual(f.Reference,shape/31,AbsTol=1e-14);
            t.verifyEqual(f.dilutionFactors(query),[3;10]*31,AbsTol=1e-12);
            t.verifyEqual(f.transform(query(1,:)),query(1,:)/(3*31),AbsTol=1e-13);
            t.verifyEqual(f.inverseTransform(f.transform(query),f.dilutionFactors(query)),query,AbsTol=1e-12);
        end

        function pqnMasksReferenceAndPreservesItsUnits(t)
            ref = [0 1e-14 3 4 5 500];
            f = patworks.preprocessing.PQN(Variables=1:5, ...
                InitialNormalization="none",Reference=ref).fit(ones(3,6));
            t.verifyEqual(f.UsableVariables,[3 4 5]);
            X = [14 -10 6 8 18 90];
            t.verifyEqual(f.dilutionFactors(X),2);
            t.verifyEqual(f.transform(X),X/2);
            t.verifyError(@() f.transform(-X),'patworks:preprocessing:InvalidDilution');
        end

        function pqnPreventsUndefinedCalibration(t)
            t.verifyError(@() patworks.preprocessing.PQN().fit([0 0;1 2]), ...
                'patworks:preprocessing:InvalidPQNCalibration');
            t.verifyError(@() patworks.preprocessing.PQN(InitialNormalization="none").fit(zeros(2)), ...
                'patworks:preprocessing:EmptyPQNReference');
        end

        function crossValidationFitsPqnOnlyOnTheTrainingFold(t)
            X = [1 3 4;2 6 8;1 4 7;8 2 5;3 1 2;6 4 1];
            y = [1;2;4;3;6;5];
            model = patworks.Pipeline({patworks.preprocessing.PQN(), ...
                patworks.regression.PLS(NumComponents=1,Scale=false)});
            r = patworks.modelSelection.crossValidate(model,X,y,FoldIDs=[1;1;1;2;2;2], ...
                Scoring="rmse",ReturnModels=true,NJobs=1);
            t.verifyEqual(r.FittedModels{1}.Steps{1}.Reference,median(X(4:6,:)./sum(X(4:6,:),2),1));
            t.verifyEqual(r.FittedModels{2}.Steps{1}.Reference,median(X(1:3,:)./sum(X(1:3,:),2),1));
        end

        function crossValidationSlicesGroupMetadataInTrainAndPrediction(t)
            instruments = ["A";"B";"A";"B";"A";"B";"A";"B"];
            X = [(1:8)',mod((1:8)',3)+2];
            model = patworks.Pipeline({patworks.preprocessing.GroupCenter(), ...
                patworks.regression.PLS(NumComponents=1,Scale=false)});
            r = patworks.modelSelection.crossValidate(model,X,(1:8)',FoldIDs=[1;1;1;1;2;2;2;2], ...
                SampleMetadata=struct('GroupLabels',instruments),Scoring="rmse",ReturnModels=true,NJobs=1);
            t.verifyEqual(r.FittedModels{1}.Steps{1}.GroupMeans,[mean(X([5 7],:));mean(X([6 8],:))]);
            t.verifyEqual(r.FittedModels{2}.Steps{1}.GroupMeans,[mean(X([1 3],:));mean(X([2 4],:))]);
            t.verifyTrue(all(isfinite(r.OutOfFoldPredictions)));
        end

        function tensorModeUsesFittedLevelScalesAndLocalFiberCenters(t)
            cube = reshape(1:24,[4 3 2]);
            fitData = reshape(cube,4,[]);
            model = patworks.preprocessing.FeatureModeScaler(FeatureShape=[3 2], ...
                Mode=2,Scaling="rms",Center="mean").fit(fitData);
            scale = sqrt(mean(reshape(cube,[],2).^2,1));
            query = reshape(7:24,[3 3 2]);
            Q = reshape(query,3,[]);
            expected = query./reshape(scale,1,1,2);
            center = mean(expected,3);
            t.verifyEqual(model.Scale,scale',AbsTol=1e-13);
            t.verifyEqual(model.fiberCenters(Q),center,AbsTol=1e-13);
            t.verifyEqual(model.transform(Q),reshape(expected-center,3,[]),AbsTol=1e-13);
            t.verifyEqual(model.inverseTransform(model.transform(Q),center),Q,AbsTol=1e-13);
        end

        function omittedFeatureShapeCentersEachSpectrumIndependently(t)
            X = [9 1 2;2 5 5];
            model = patworks.preprocessing.FeatureModeScaler(Center="median").fit(X);
            t.verifyEqual(model.transform(X),X-[2;5]);
            t.verifyEqual(model.fiberCenters(X(1,:)),2);
            t.verifyEqual(model.inverseTransform(model.transform(X),[2;5]),X);
            t.verifyError(@() patworks.preprocessing.FeatureModeScaler(FeatureShape=[2 2]).fit(X), ...
                'patworks:preprocessing:InvalidFeatureShape');
        end
    end
end
