classdef IterativeOptimizationTest < matlab.unittest.TestCase
    methods (Test)
        function directBinaryAgreesWithAnalyticProjection(test)
            S = [2 -1 3;5 1 -2];
            X = [-4 2 5;3 1 5;9 4 -7;1 0 2];
            contrast = S(1,:)-S(2,:);
            fraction = max(0,min(1,(X-S(2,:))*contrast.'/sum(contrast.^2)));
            model = fit(patworks.regression.CLS(Algorithm="iot",PureSpectra=S,NJobs=1),S);
            [C,d] = predict(model,X);
            test.verifyEqual(C,[fraction 1-fraction],AbsTol=1e-13);
            test.verifyEqual(d.QResiduals,sum((X-C*S).^2,2),AbsTol=1e-12);
            test.verifyEqual(d.Reconstruction,C*S,AbsTol=1e-12);
        end
        function affineButLinearlyDependentSpectraRemainIdentifiable(test)
            S = [0 0;2 0;0 -3];
            C = [.2 .3 .5;.7 0 .3;0 1 0];
            m = fit(patworks.regression.CLS(Algorithm="iot",PureSpectra=S,NJobs=1),S);
            test.verifyEqual(predict(m,C*S),C,AbsTol=1e-12);
            outside = [-1 0;2 -3;0 1];
            boundary = predict(m,outside);
            test.verifyGreaterThanOrEqual(min(boundary,[],'all'),-1e-13);
            test.verifyEqual(sum(boundary,2),ones(3,1),AbsTol=1e-12);
            % At the optimum no feasible step toward any vertex reduces loss.
            for i = 1:size(outside,1)
                point = boundary(i,:)*S;
                test.verifyGreaterThanOrEqual(min((S-point)*(point-outside(i,:)).'),-1e-12);
            end
        end
        function indirectReusesCalibrationLibraryAndPhysicalAxis(test)
            S = [3 1 2;4 2 -1;0 -1 0]; C = [.6 .3 .1;.2 .6 .2;.1 .2 .7;.1 .8 .1];
            meta = struct('XAxis',[100 200 300],'XAxisUnits',"nm");
            model = fit(patworks.regression.CLS(Algorithm="iot",NJobs=1),C*S,C,Metadata=meta);
            future = [.25 .25 .5;0 .6 .4];
            test.verifyEqual(model.Spectra,S,AbsTol=1e-12);
            test.verifyEqual(predict(model,future*S,Metadata=meta),future,AbsTol=1e-12);
            test.verifyEqual(reconstruct(model,future*S,Metadata=meta),future*S,AbsTol=1e-12);
            meta.XAxis(2) = 201;
            test.verifyError(@()predict(model,future*S,Metadata=meta),'patworks:integration:FeatureAxis');
        end
        function groupedCVFitsIndirectSpectraInsideEachFold(test)
            S = [1 2 -1;4 0 5]; a = (.05:.05:.60).'; C = [a 1-a];
            X = C*S+[a.^2 zeros(size(a)) a.^3];
            groups = repelem((1:6)',2);
            splits = patworks.modelSelection.makeSplits(12,Groups=groups,Method="venetian",NumFolds=3);
            model = patworks.regression.CLS(Algorithm="iot",NJobs=1);
            cv = patworks.modelSelection.crossValidate(model,X,C,Splits=splits,Groups=groups, ...
                Scoring="rmse",ReturnModels=true,NJobs=1);
            for k=1:numel(splits)
                rows = splits(k).TrainIndices;
                test.verifyEqual(cv.FittedModels{k}.Spectra,pinv(C(rows,:))*X(rows,:),AbsTol=1e-12);
            end
        end
        function rejectsIncompleteAndUnidentifiableRecipes(test)
            m = patworks.regression.CLS(Algorithm="iot",NJobs=1);
            test.verifyError(@()fit(m,eye(2),[40 60;50 50]),'patworks:regression:MixtureFractions');
            test.verifyError(@()fit(m,eye(2),[-.1 1.1;.4 .6]),'patworks:regression:MixtureFractions');
            test.verifyError(@()fit(m,eye(2),[.5 .5;.5 .5]),'patworks:regression:RankDeficientConcentrations');
            bad = patworks.regression.CLS(Algorithm="iot",PureSpectra=[1 1;2 1;3 1]);
            test.verifyError(@()fit(bad,eye(2)),'patworks:regression:IndistinguishableMixtures');
        end
    end
end
