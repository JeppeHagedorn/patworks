classdef MonteCarloUVESelectorTest < matlab.unittest.TestCase
    %MonteCarloUVESelectorTest - Verify coefficient moments and resampling units
    methods (TestClassSetup)
        function project(t)
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function scoresReproducePLSSlopesAndFindKnownSignal(t)
            [X,y] = problem();
            selector = patworks.featureSelection.MCUVESelector( ...
                TopK=1,NumComponents=1,NumResamples=24,ReturnSamples=true,Scale=false);
            a = fit(selector,X,y);
            B = zeros(a.NumResamples,size(X,2));
            for i = 1:a.NumResamples
                rows = a.SampleRows{i};
                pls = fit(patworks.regression.PLS(NumComponents=1,Scale=false),X(rows,:),y(rows));
                B(i,:) = pls.Coef;
            end
            t.verifyEqual(a.CoefficientMean,mean(B,1),AbsTol=1e-12);
            t.verifyEqual(a.CoefficientSD,std(B),AbsTol=1e-12);
            t.verifyEqual(a.FeatureScores(1:5),abs(mean(B(:,1:5)))./std(B(:,1:5)),RelTol=1e-12);
            t.verifyEqual(a.FeatureScores(6),0);
            t.verifyEqual(a.getSupport(Indices=true),3);
            t.verifyEqual(a.transform(X),X(:,3));
        end

        function seededGroupsStayWholeAndCallerStreamIsUntouched(t)
            [X,y,group] = problem();
            before = rng;
            template = patworks.featureSelection.MCUVESelector(TopK=2, ...
                NumComponents=1,NumResamples=12,Seed=25,GroupField="Blend",ReturnSamples=true);
            m = struct('Blend',group);
            first = fit(template,X,y,Metadata=m);
            second = fit(template,X,y,Metadata=m);
            t.verifyEqual(rng,before);
            t.verifyEqual(first.SampleRows,second.SampleRows);
            t.verifyEqual(first.ResponseScores,second.ResponseScores);
            for i = 1:numel(first.SampleRows)
                rows = first.SampleRows{i};
                t.verifyEqual(rows,find(ismember(group,unique(group(rows)))));
                t.verifyEqual(numel(unique(group(rows))),round(.75*numel(unique(group))));
            end
            t.verifyError(@()fit(template,X,y),'patworks:featureSelection:MonteCarloGroups');
            t.verifyError(@()fit(template,X,y,Metadata=struct('Blend',group(2:end))), ...
                'patworks:featureSelection:MonteCarloGroups');
        end

        function responsewiseScoresIncludeMultipleResponses(t)
            [X,y] = problem();
            Y = [y,10*X(:,2)+.001*X(:,1),ones(size(y))];
            f = fit(patworks.featureSelection.MCUVESelector(TopK=2,NumComponents=2, ...
                NumResamples=20),X,Y);
            t.verifySize(f.ResponseScores,[3 6]);
            t.verifyEqual(f.ResponseScores(3,:),zeros(1,6));
            t.verifyEqual(f.FeatureScores,max(f.ResponseScores,[],1));
            t.verifyEqual(f.getSupport(Indices=true),[2 3]);
            t.verifyEmpty(f.SampleRows);
        end

        function equalScoresPreferEarlierColumnAndConstantsAreExcluded(t)
            [X,y] = problem();
            X = [zeros(size(y)),X(:,3),X(:,3)];
            f = fit(patworks.featureSelection.MCUVESelector(TopK=1,NumComponents=1, ...
                NumResamples=9),X,y);
            t.verifyEqual(f.FeatureScores(2),f.FeatureScores(3),RelTol=1e-12);
            t.verifyEqual(f.getSupport(Indices=true),2);
            bad = patworks.featureSelection.MCUVESelector(TopK=3,NumComponents=1,NumResamples=4);
            t.verifyError(@()fit(bad,X,y),'patworks:featureSelection:InvalidTopK');
            t.verifyError(@()patworks.featureSelection.MCUVESelector(TopK=1,Threshold=1), ...
                'patworks:featureSelection:MonteCarloCutoff');
        end

        function cutoffIsStrictAndInfeasibleDrawsRaise(t)
            [X,y] = problem();
            sel = patworks.featureSelection.MCUVESelector(TopK=1,NumComponents=1,NumResamples=9);
            f = fit(sel,X,y);
            threshold = patworks.featureSelection.MCUVESelector(Threshold=f.FeatureScores(3), ...
                NumComponents=1,NumResamples=9);
            t.verifyError(@()fit(threshold,X,y),'patworks:featureSelection:MonteCarloEmpty');
            small = patworks.featureSelection.MCUVESelector(TopK=1,NumComponents=4,SampleFraction=.1);
            t.verifyError(@()fit(small,X(1:10,:),y(1:10)),'patworks:featureSelection:MonteCarloRank');
            t.verifyError(@()fit(sel,X,2*ones(size(y))),'patworks:featureSelection:MonteCarloResponse');
        end

        function outerTestValuesCannotInfluenceSelectedWavelengths(t)
            [X,y,group] = problem();
            selector = patworks.featureSelection.MCUVESelector(TopK=2,NumComponents=1, ...
                NumResamples=8,GroupField="Sample");
            model = patworks.Pipeline({selector,patworks.regression.PLS(NumComponents=1)});
            split = struct('TrainIndices',(1:60)','TestIndices',(61:80)');
            args = { 'Scoring','rmse','Splits',split,'ReturnModels',true,'NJobs',1, ...
                'Groups',group,'SampleMetadata',struct('Sample',group) };
            run = patworks.modelSelection.crossValidate(model,X,y,args{:});
            X(61:end,:) = 1e3-X(61:end,:);
            y(61:end) = y(61:end)*-5;
            changed = patworks.modelSelection.crossValidate(model,X,y,args{:});
            a = run.FittedModels{1}.Steps{1};
            b = changed.FittedModels{1}.Steps{1};
            t.verifyEqual(a.CoefficientMean,b.CoefficientMean);
            t.verifyEqual(a.SupportMask,b.SupportMask);
        end
    end
end

function [X,y,groups] = problem()
    rs = RandStream('mt19937ar','Seed',77);
    X = [randn(rs,80,5),zeros(80,1)];
    y = 4*X(:,3)+.02*randn(rs,80,1);
    groups = repelem("S"+(1:20)',4);
end
