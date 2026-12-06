classdef Release013SelectionTest < matlab.unittest.TestCase
    %Release013SelectionTest - Check physical selection and fitted pipeline traces
    methods (Test)
        function timeWindowsCountBatches(t)
            batches = repelem(["z";"a";"c";"q";"r";"b"],[2;1;3;1;4;2]);
            s = patworks.modelSelection.makeSplits(numel(batches),Method="group-time", ...
                Groups=batches,NumFolds=2,InitialTrainSize=2,TestSize=1,Gap=1);
            t.verifyEqual(s(1).TrainIndices,(1:3)');
            t.verifyEqual(s(1).GapIndices,(4:6)');
            t.verifyEqual(s(1).TestIndices,7);
            t.verifyEqual(s(2).TrainIndices,(1:6)');
            t.verifyEqual(s(2).TestIndices,(8:11)');
            [f,view] = patworks.plotting.plotCVSplits(s,numel(batches),Groups=batches,Visible="off");
            t.addTeardown(@()delete(f));
            t.verifyEqual(view.RoleCodes(1,4:6),uint8([3 3 3]));
            t.verifyEqual(view.SplitSummary.GapCount,[3;1]);
            t.verifyEqual(view.SplitSummary.UnusedCount,sum(view.RoleCodes==0,2));
            t.verifyEqual(view.TestCounts(12:13),[0;0]);
        end
        function timeOrderAndInsufficientGroupsAreRejected(t)
            make=@(g) patworks.modelSelection.makeSplits(numel(g),Method="group-time", ...
                Groups=g,NumFolds=2,InitialTrainSize=2,TestSize=1,Gap=1);
            t.verifyError(@()make([1 2 1 3 4 5]),'patworks:modelSelection:InvalidGroupTimeOrder');
            t.verifyError(@()make([1 1 2 3 4]),'patworks:modelSelection:InvalidSplitSettings');
        end
        function nestedBatchGapUsesOriginalCoordinates(t)
            x=(1:19)'; groups=repelem((1:9)',[2;1;3;2;3;1;3;2;2]);
            outer=struct('TrainIndices',[9:15 1:8]','TestIndices',(16:19)');
            d=struct('Method',"group-time",'InitialTrainSize',2,'Gap',1,'TestSize',2,'NumFolds',2);
            result=patworks.modelSelection.nestedValidate(@fitModel,x,x.^2,Splits=outer, ...
                Groups=groups,InnerDesign=d,NJobs=1);
            first=result.InnerSplitsOriginal{1}(1);
            t.verifyEqual(first.TrainIndices,(1:3)');
            t.verifyEqual(first.GapIndices,(4:6)');
            t.verifyEqual(first.TestIndices,(7:11)');
        end
        function toleranceSelectsSimplerModelAndRefitsIt(t)
            [X,y,f]=calibration();
            r=patworks.modelSelection.plsPathSearch(@(~)[],struct(),[3 1 2],X,y, ...
                FoldIDs=f,ScoreTolerance=100,Scoring="rmse",Aggregation="pooled",NJobs=1);
            t.verifyEqual(r.BestNumComponents,1);
            t.verifyEqual(r.BestEstimator.NumComponents,1);
            t.verifyEqual(r.BestCV.Score,r.BestScore);
            t.verifyEqual(r.OptimalScore,min(r.Results.SelectionScore));
            ordinary=patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=1,Scale=false),X,y,FoldIDs=f, ...
                Scoring="rmse",Aggregation="pooled",NJobs=1);
            t.verifyEqual(r.BestCV.PooledPredictions,ordinary.PooledPredictions,AbsTol=1e-10);
            [fig,v]=patworks.plotting.plotPLSComponentSelection(r,Visible="off");
            t.addTeardown(@()delete(fig));
            t.verifyEqual(v.SelectedIndex,r.BestIndex);
            t.verifyEqual(v.ToleranceBoundary,r.OptimalScore+100);
        end
        function toleranceHandlesTiesAndMaximization(t)
            [X,y,f]=calibration();
            args={'FoldIDs',f,'Scoring',@(~,~)1,'Direction','maximize','NJobs',1,'Refit',false};
            old=patworks.modelSelection.plsPathSearch(@(~)[],struct(),[3 1 2],X,y,args{:});
            simple=patworks.modelSelection.plsPathSearch(@(~)[],struct(),[3 1 2],X,y,args{:},ScoreTolerance=0);
            t.verifyEqual(old.BestNumComponents,3);
            t.verifyEqual(simple.OptimalIndex,1);
            t.verifyEqual(simple.BestNumComponents,1);
            t.verifyTrue(simple.OptimalAtUpperComponentLimit);
            t.verifyFalse(simple.AtUpperComponentLimit);
        end
        function vipAndSrTopKUseFittedScores(t)
            [X,y]=calibration();
            vip=patworks.featureSelection.FoldPLSSelector(Method="vip",TopK=3).fit(X,y);
            sr=patworks.featureSelection.FoldPLSSelector(Method="sr",TopK=3).fit(X,y);
            [~,v]=maxk(vip.FeatureScores,3); [~,s]=maxk(sr.FeatureScores,3);
            t.verifyEqual(vip.getSupport(Indices=true),sort(v));
            t.verifyEqual(sr.getSupport(Indices=true),sort(s));
            t.verifyError(@()patworks.featureSelection.FoldPLSSelector(TopK=2,Threshold=1), ...
                'patworks:featureSelection:InvalidTopK');
        end
        function coefficientScoresMatchOriginalUnitEffects(t)
            [X,y]=calibration();
            robust=@()patworks.regression.RobustPLS(NumComponents=1,NumTrials=20);
            s=patworks.featureSelection.FoldPLSSelector(Method="coefficient",TopK=2,ModelFactory=robust).fit(X,y);
            t.verifyEqual(s.FeatureScores,abs(s.Model.Coef).*std(X)/std(y),AbsTol=1e-10);
            t.verifyEqual(nnz(s.getSupport()),2);
        end
        function projectionChainRemovesCollinearityAndKeepsMetadata(t)
            x=[-1;0;1;0]; z=[0;1;0;-1]; X=[x,2*x,3*z];
            first=patworks.featureSelection.SPASelector(NumVariables=2,StartIndex=3);
            model=patworks.Pipeline({first,patworks.regression.PLS(NumComponents=1)});
            m=struct('XAxis',[100 110 125],'FeatureUnits',["a","b","c"]);
            fit=model.fit(X,z+x,Metadata=m);
            [Z,meta,stages]=fit.transformThrough(X,1,Metadata=m);
            t.verifyEqual(fit.Steps{1}.ProjectionOrder,[3 2]);
            t.verifyEqual(Z,X(:,[2 3]));
            t.verifyEqual(meta.XAxis,[110 125]); t.verifyEqual(meta.FeatureUnits,["b","c"]);
            t.verifyEqual(stages.OutputWidth,2);
            t.verifyEqual(fit.Steps{2}.predict(Z),fit.predict(X,Metadata=m));
            t.verifyError(@()patworks.featureSelection.SPASelector(NumVariables=2).fit([x x]), ...
                'patworks:featureSelection:ProjectionRank');
        end
        function coefficientSelectionAcceptsHuberFit(t)
            [X,y]=calibration();
            y(end)=y(end)+15;
            selection=patworks.featureSelection.FoldPLSSelector(Method="coefficient",TopK=2, ...
                ModelFactory=@()patworks.regression.HuberPLS(NumComponents=2));
            fitted=selection.fit(X,y);
            t.verifyEqual(fitted.FeatureScores,abs(fitted.Model.Coef).*std(X)/std(y),AbsTol=1e-10);
            t.verifyLessThan(fitted.Model.TrainingWeights(end),0.5);
        end
        function publicComparisonUsesSeparateHoldout(t)
            root=fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
            example=demoWavelengthSelection(Visible="off");
            t.addTeardown(@()delete(example.Figures));
            t.verifyEqual(example.Metrics.CalibrationSamples,40);
            t.verifyEqual(example.Metrics.TestSamples,20);
            t.verifyTrue(isfinite(example.Metrics.ExternalRMSEP));
            t.verifyLessThanOrEqual(example.Search.BestScore,example.Search.OptimalScore+0.05);
            t.verifyNumElements(example.SelectedWavelengths,example.PrefixTrace.OutputWidth(end));
            t.verifyEqual(height(example.Search.Results),24);
        end
        function physicalIntervalsRespectDecreasingCalibrationAxis(t)
            [X,y,f]=calibration();
            m=struct('XAxis',uint16([1210 1188 1180 1140 1100 1050]),'XAxisUnits',"nm");
            ranges=[1179 1190;1050 1140];
            args={'Metadata',m,'PhysicalIntervals',ranges,'Components',1,'FoldIDs',f,'NJobs',1};
            s=patworks.modelSelection.intervalPLSSearch(X,y,args{:});
            t.verifyEqual(s.Intervals,{[2 3];[4 5 6]});
            t.verifySize(s.BestEstimator.predict(X,Metadata=m),size(y));
            bad=m; bad.XAxis(1)=1209;
            t.verifyError(@()s.BestEstimator.predict(X,Metadata=bad),'patworks:integration:FeatureAxis');
            multi=patworks.modelSelection.multiIntervalPLSSearch(X,y,args{:},MaxIntervals=2);
            t.verifyEqual(multi.Intervals,s.Intervals);
            t.verifySize(multi.BestEstimator.predict(X,Metadata=m),size(y));
            t.verifyError(@()patworks.modelSelection.intervalPLSSearch(X,y,args{:},Width=2), ...
                'patworks:modelSelection:PhysicalIntervals');
        end
    end
end

function [X,y,folds]=calibration()
    stream=RandStream('mt19937ar','Seed',42);
    X=randn(stream,36,6);
    y=X(:,1)-.3*X(:,2)+.15*X(:,4)+.02*randn(stream,36,1);
    folds=repmat((1:3)',12,1);
end

function result=fitModel(X,y,~,~)
    model=patworks.regression.PLS(NumComponents=1);
    result=struct('BestEstimator',model.fit(X,y));
end
