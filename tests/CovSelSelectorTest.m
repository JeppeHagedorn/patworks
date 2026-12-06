classdef CovSelSelectorTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(test)
            test.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function recoversEachResponseBandAndRejectsACollinearDuplicate(test)
            [X,Y] = problem();
            f = fit(patworks.featureSelection.CovSelSelector(TopK=2,ResponseWeights=[4 1]),X,Y);
            test.verifyEqual(f.SelectionOrder,[1 3]);
            test.verifyEqual(f.getSupport(Indices=true),[1 3]);
            test.verifyEqual(f.Contributions,diag([4 1])*(8/7),AbsTol=1e-12);
            test.verifyEqual(f.transform(X),X(:,[1 3]));
            metadata = f.transformMetadata(struct('XAxis',[710 711 810 850 890]));
            test.verifyEqual(metadata.XAxis,[710 810]);
            tooMany = patworks.featureSelection.CovSelSelector(TopK=3);
            test.verifyError(@()fit(tooMany,X,Y),'patworks:featureSelection:CovSelRank');
        end

        function responseUnitsAndWeightsControlTheRanking(test)
            [X,Y] = problem();
            Y(:,2) = 100*Y(:,2)+50;
            scaled = fit(patworks.featureSelection.CovSelSelector(TopK=2,ResponseWeights=[2 1]),X,Y);
            raw = fit(patworks.featureSelection.CovSelSelector(TopK=2,ScaleResponses=false),X,Y);
            test.verifyEqual(scaled.SelectionOrder,[1 3]);
            test.verifyEqual(raw.SelectionOrder,[3 1]);
            test.verifyEqual(scaled.ResponseScale,std(Y,0,1),AbsTol=1e-12);
            onlyFirst = fit(patworks.featureSelection.CovSelSelector(ResponseWeights=[1 0]),X,Y);
            test.verifyEqual(onlyFirst.Contributions(2),0);
            test.verifyEqual(onlyFirst.SelectionOrder,1);
        end

    end

    methods (Test, TestTags = {'Stochastic'})
        function matchesIndependentResidualCovarianceCalculation(test)
            stream = RandStream('mt19937ar','Seed',testSupport.seed(32));
            X = randn(stream,28,12);
            Y = X(:,[4 8])+randn(stream,28,2);
            weights = [1 3];
            f = fit(patworks.featureSelection.CovSelSelector(TopK=4,ResponseWeights=weights),X,Y);
            centered = X-mean(X);
            targets = (Y-mean(Y))./std(Y);
            for k = 1:4
                % Independent reference uses the simultaneous least-squares
                % projector onto all previously selected original columns.
                prior = centered(:,f.SelectionOrder(1:k-1));
                residual = centered;
                if ~isempty(prior), residual = residual-prior*(prior\residual); end
                contributions = (residual.'*targets/27).^2.*weights;
                [~,winner] = max(sum(contributions,2));
                test.verifyEqual(f.SelectionOrder(k),winner);
                test.verifyEqual(f.Contributions(k,:),contributions(winner,:),AbsTol=1e-12);
            end
        end
    end

    methods (Test)

        function invalidWeightsConstantTargetsAndWidthGiveSpecificErrors(test)
            [X,Y] = problem();
            test.verifyError(@()patworks.featureSelection.CovSelSelector(ResponseWeights=[0 0]), ...
                'patworks:featureSelection:CovSelWeights');
            m = patworks.featureSelection.CovSelSelector(ResponseWeights=[0 1]);
            test.verifyError(@()fit(m,X,Y(:,1)),'patworks:featureSelection:CovSelWeights');
            test.verifyError(@()fit(m,X,[Y(:,1) ones(8,1)]),'patworks:featureSelection:CovSelResponse');
            bad = patworks.featureSelection.CovSelSelector(TopK=6);
            test.verifyError(@()fit(bad,X,Y),'patworks:featureSelection:CovSelRank');
        end

    end

    methods (Test, TestTags = {'Stochastic'})
        function crossValidationUsesOnlyTrainingResponses(test)
            stream = RandStream('mt19937ar','Seed',testSupport.seed(17));
            X = randn(stream,36,10);
            Y = X(:,[1 5])+.1*randn(stream,36,2);
            folds = repmat((1:3)',12,1);
            selector = patworks.featureSelection.CovSelSelector(TopK=4);
            pipeline = patworks.Pipeline({selector,patworks.regression.PLS(NumComponents=2)});
            report = patworks.modelSelection.crossValidate(pipeline,X,Y,FoldIDs=folds, ...
                Scoring="rmse",ReturnModels=true,NJobs=1);
            for k = 1:3
                direct = fit(selector,X(folds~=k,:),Y(folds~=k,:));
                foldFit = report.FittedModels{k}.Steps{1};
                test.verifyEqual(foldFit.SelectionOrder,direct.SelectionOrder);
                test.verifyEqual(foldFit.ResponseScale,direct.ResponseScale,AbsTol=1e-15);
            end
        end
    end
end

function [X,Y] = problem()
    H = hadamard(8);
    X = [H(:,2),H(:,2),H(:,3),H(:,4),ones(8,1)];
    Y = H(:,[2 3]);
end
