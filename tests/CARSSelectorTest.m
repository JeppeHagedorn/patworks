classdef CARSSelectorTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(test)
            test.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function firstRoundMatchesIndependentWeightedDraws(test)
            [X,y] = problem();
            n = size(X,1);
            p = size(X,2);
            stream = RandStream('mt19937ar','Seed',155);
            rows = sort(randperm(stream,n,round(.8*n)))';
            pls = fit(patworks.regression.PLS(NumComponents=2,Scale=false),X(rows,:),y(rows));
            [magnitude,columns] = sort(abs(pls.Coef),'descend');
            upper = cumsum(magnitude)/sum(magnitude);
            draws = rand(stream,1,p);
            picked = arrayfun(@(u)columns(find(upper>=u,1)),draws);
            fitted = fit(patworks.featureSelection.CARSSelector(Seed=155,StopIteration=1,ReturnSamples=true),X,y);
            test.verifyEqual(fitted.SampleRows{1},rows);
            test.verifyEqual(fitted.getSupport(Indices=true),unique(picked));
            test.verifyLessThan(fitted.Path.NumSelected,p);
        end

        function pathIsNestedAndRecoversTheKnownSignal(test)
            [X,y] = problem();
            full = fit(patworks.featureSelection.CARSSelector(NumIterations=12,StopIteration=12),X,y);
            short = fit(patworks.featureSelection.CARSSelector(NumIterations=12,StopIteration=5),X,y);
            test.verifyEqual(short.Path,full.Path(1:5,:));
            test.verifyEqual(full.Path.EDFTarget([1,end]),[size(X,2);2]);
            test.verifyEmpty(full.SampleRows);
            for k = 2:height(full.Path)
                test.verifyTrue(all(ismember(full.Path.SelectedIndices{k},full.Path.SelectedIndices{k-1})));
            end
            test.verifyLessThanOrEqual(full.Path.NumSelected(end),2);
            test.verifyTrue(full.SupportMask(4));
            test.verifyEqual(full.transform(X),X(:,full.SupportMask));
            metadata=full.transformMetadata(struct('XAxis',1000+(1:size(X,2))));
            test.verifyEqual(metadata.XAxis,1000+full.getSupport(Indices=true));
        end

        function groupsAndGlobalStateArePreserved(test)
            [X,y] = problem();
            group = repelem((1:40)',2);
            metadata = struct('Specimen',categorical(group));
            model = patworks.featureSelection.CARSSelector(GroupField="Specimen", ...
                NumIterations=10,StopIteration=6,ReturnSamples=true);
            before = rng;
            f = fit(model,X,y,Metadata=metadata);
            test.verifyEqual(rng,before);
            for k = 1:height(f.Path)
                rows = f.SampleRows{k};
                present = unique(group(rows));
                test.verifyNumElements(present,32);
                test.verifyEqual(rows,find(ismember(group,present)));
            end
            test.verifyError(@()fit(model,X,y),'patworks:featureSelection:CARSGroups');
        end

        function invalidDrawsAndOptionsAreExplicit(test)
            [X,y] = problem();
            model = patworks.featureSelection.CARSSelector();
            test.verifyError(@()fit(model,X,[y y]),'patworks:featureSelection:CARSResponse');
            test.verifyError(@()fit(model,X(:,1),y),'patworks:featureSelection:CARSPredictors');
            test.verifyError(@()fit(model,X,ones(size(y))),'patworks:featureSelection:CARSResponse');
            test.verifyError(@()fit(model,ones(size(X)),y),'patworks:featureSelection:CARSDraw');
            test.verifyError(@()patworks.featureSelection.CARSSelector(NumIterations=5,StopIteration=6), ...
                'patworks:featureSelection:CARSSchedule');
            tiny = patworks.featureSelection.CARSSelector(SampleFraction=.01);
            test.verifyError(@()fit(tiny,X,y),'patworks:featureSelection:CARSSamples');
        end

        function pipelineCVRelearnsTheSelectorInEachTrainingFold(test)
            [X,y] = problem();
            group = repelem((1:40)',2);
            fold = repelem(repmat((1:4)',10,1),2);
            selector = patworks.featureSelection.CARSSelector(NumIterations=8,StopIteration=3, ...
                GroupField="Specimen",NumComponents=2,ReturnSamples=true);
            pipeline = patworks.Pipeline({selector,patworks.regression.PLS(NumComponents=1,Scale=false)});
            r = patworks.modelSelection.crossValidate(pipeline,X,y,FoldIDs=fold, ...
                Groups=group,SampleMetadata=struct('Specimen',group),ReturnModels=true,NJobs=1);
            for k = 1:4
                train = fold~=k;
                manual = fit(selector,X(train,:),y(train),Metadata=struct('Specimen',group(train)));
                fromCV = r.FittedModels{k}.Steps{1};
                test.verifyEqual(fromCV.Path,manual.Path);
                test.verifyEqual(fromCV.SampleRows,manual.SampleRows);
            end
        end
    end
end

function [X,y] = problem()
    stream = RandStream('mt19937ar','Seed',113);
    X = randn(stream,80,12);
    y = 5*X(:,4)+.02*randn(stream,80,1);
end
