classdef LearnSelectionSheetsTest < matlab.unittest.TestCase
    %LearnSelectionSheetsTest - Check complete learning workflows and evidence
    properties (TestParameter)
        sheet={"beerIntervalSelection","beerSelectionStability","experimentalDesignPlanning"}
        publicStudySheet={"beerIntervalSelection","beerSelectionStability"}
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
        end
    end
    methods (Test)
        function eachSourceHasASectionedEducationalNarrative(testCase,sheet)
            source=fileread(sourceFile(sheet));
            testCase.verifyGreaterThanOrEqual(numel(regexp(source,'(?m)^(%% |%\[text\] ## )','match')),8);
            testCase.verifyNotEmpty(regexp(source,'(?mi)^%.*exercise','once'));
            testCase.verifyNotEmpty(regexp(source,'(?mi)^%.*(interpret|assumption|limitation)','once'));
            testCase.verifyEmpty(regexp(source, ...
                '(?m)^\s*(clear\s*(;|$)|clear\s+all\b|clearvars\b|close\s+all\b|addpath\b|rmpath\b)','once'));
            if string(sheet)~="experimentalDesignPlanning"
                testCase.verifyTrue(contains(source,'patworks.datasets.loadStudy('));
                testCase.verifyFalse(contains(source,'loadPLSToolboxDemo'));
            end
        end
        function nativeDesignHasFullRankReplicationAndStableRunIdentity(testCase)
            proof=runStudy("experimentalDesignPlanning"); study=proof.Study;
            testCase.verifyEqual(proof.Result.Status,"passed");
            testCase.verifyEqual(height(study.Plan.PhysicalRuns),20);
            testCase.verifyTrue(study.Plan.Diagnostics.IsFullRank);
            testCase.verifyEqual(study.Model.Rank,6);
            testCase.verifyEqual(study.Model.DFE,14);
            testCase.verifyEqual(numel(unique(study.RunSheet.RunID)),20);
            testCase.verifyEqual(sort(study.RunSheet.StandardOrder),(1:20).');
            testCase.verifyEqual(study.RunSheet.RunOrder,(1:20).');
            testCase.verifyEqual(study.RunSheet.SimulatedResponse, ...
                study.Response(study.RunSheet.StandardOrder));
            testCase.verifyEqual(proof.Result.Metrics.DataKind,"simulated teaching response");
        end
        function designUsesPhysicalBoundsAndModelMeanIntervals(testCase)
            proof=runStudy("experimentalDesignPlanning"); study=proof.Study;
            testCase.verifyTrue(all(study.LowerMean<=study.QueryPrediction & ...
                study.QueryPrediction<=study.UpperMean));
            testCase.verifyTrue(all(isfinite([study.LowerMean;study.UpperMean])));
            testCase.verifyTrue(all(study.Recommendation.PhysicalRuns.Temperature>=30 & ...
                study.Recommendation.PhysicalRuns.Temperature<=70));
            testCase.verifyTrue(all(study.Recommendation.PhysicalRuns.pH>=5 & ...
                study.Recommendation.PhysicalRuns.pH<=7));
            testCase.verifyFalse(study.Recommendation.GlobalOptimumCertified);
            testCase.verifyGreaterThan(study.PureErrorDF,0);
        end
        function nativeDesignIsReproducibleAndPreservesEnvironment(testCase)
            first=runStudy("experimentalDesignPlanning");
            second=runStudy("experimentalDesignPlanning",true);
            testCase.verifyEqual(first.Result.Metrics,second.Result.Metrics);
            verifyPortable(testCase,first);
            verifyPortable(testCase,second);
        end
    end
    methods (Test,TestTags={'Integration','Learn'})
        function beerKeepsThePublishedHoldoutAndRefitsOnlyCalibration(testCase)
            proof=runStudy("beerIntervalSelection"); study=proof.Study;
            testCase.verifySize(study.Training,[40 numel(study.Axis)]);
            testCase.verifySize(study.Test,[20 numel(study.Axis)]);
            testCase.verifyEmpty(intersect(study.TrainingIDs,study.TestIDs));
            testCase.verifyEqual(size(study.Search.BestEstimator.Steps{end}.XScores,1),40);
            testCase.verifyEqual(study.Search.BestEstimator.Steps{1}.Steps{1}.Mean, ...
                mean(study.Training,1),AbsTol=1e-12);
            testCase.verifyEqual(study.Prediction,study.Search.BestEstimator.predict(study.Test));
            testCase.verifyEqual(proof.Result.Metrics.HoldoutRMSE, ...
                patworks.metrics.rmse(study.TestResponse,study.Prediction),AbsTol=1e-12);
        end
        function beerOuterFoldsRepeatCompleteIntervalSearchWithoutLeakage(testCase)
            proof=runStudy("beerIntervalSelection"); study=proof.Study;
            testCase.verifyNumElements(study.OuterEvaluation.Searches,3);
            testCase.verifyTrue(outerSearchesAreLocal(study));
            testCase.verifyTrue(all(study.OuterEvaluation.TestCounts==1));
            testCase.verifyEqual(study.OuterEvaluation.Execution.Method,"serial");
            testCase.verifyGreaterThan(height(study.OuterEvaluation.Searches{1}.Results),5);
            testCase.verifyNotEmpty(study.Search.SelectedIndices);
        end
        function beerStabilityRerunsWholeIntervalSelectionOnTrainingSubsamples(testCase)
            proof=runStudy("beerSelectionStability"); study=proof.Study;
            testCase.verifyEqual(study.Stability.SuccessfulResamples,6);
            testCase.verifyEqual(study.Stability.FailedResamples,0);
            testCase.verifySize(study.Stability.Supports,[6 size(study.Training,2)]);
            testCase.verifyTrue(stabilityUsesCompleteWindows(study));
            testCase.verifyTrue(all(study.Stability.SelectionFrequency>=0 & ...
                study.Stability.SelectionFrequency<=1));
            testCase.verifyEqual(study.Stability.Execution.Method,"serial");
            colors=patworks.plotting.internal.colorMap('tab10');
            testCase.verifyEqual(proof.SupportMap,colors([8 1],:));
            testCase.verifyEqual(size(study.Search.BestEstimator.Steps{end}.XScores,1),40);
        end
        function publicStudySheetIsPortableDeterministicAndEnvironmentPreserving(testCase,publicStudySheet)
            first=runStudy(publicStudySheet); second=runStudy(publicStudySheet,true);
            testCase.verifyEqual(first.Result.Metrics,second.Result.Metrics);
            verifyPortable(testCase,first); verifyPortable(testCase,second);
        end
    end
end

function file=sourceFile(name)
    root=fileparts(fileparts(mfilename('fullpath')));
    file=fullfile(root,'examples','learn',string(name)+".m");
end
function proof=runStudy(name,fresh)
    if nargin<2, fresh=false; end
    persistent cache
    if isempty(cache), cache=struct(); end
    file=sourceFile(name); source=fileread(file); key=char(name);
    if ~fresh && isfield(cache,key) && isequal(cache.(key).Source,source)
        proof=cache.(key).Proof; return
    end
    originalPath=path; originalFolder=pwd;
    stream=RandStream.getGlobalStream(); state=stream.State;
    figures=findall(groot,'Type','figure'); visible=get(groot,'DefaultFigureVisible');
    cleanup=onCleanup(@() restoreEnvironment(originalPath,originalFolder,stream,state,figures,visible)); %#ok<NASGU>
    set(groot,'DefaultFigureVisible','off');
    run(file);
    created=setdiff(findall(groot,'Type','figure'),figures);
    proof=struct('Result',learnResult,'Study',study,'FigureCount',numel(created), ...
        'SameRNGHandle',isequal(RandStream.getGlobalStream(),stream), ...
        'SameRNGState',isequal(stream.State,state),'SamePath',isequal(path,originalPath), ...
        'SameFolder',isequal(pwd,originalFolder));
    proof.SupportMap=[];
    if isfield(study,'Stability')
        images=findall(created,'Type','image');
        for imageHandle=reshape(images,1,[])
            if isequal(imageHandle.CData,double(study.Stability.Supports))
                proof.SupportMap=colormap(ancestor(imageHandle,'axes'));
            end
        end
    end
    cache.(key)=struct('Source',source,'Proof',proof);
end
function restoreEnvironment(originalPath,originalFolder,stream,state,figures,visible)
    close(setdiff(findall(groot,'Type','figure'),figures));
    set(groot,'DefaultFigureVisible',visible);
    path(originalPath); cd(originalFolder);
    RandStream.setGlobalStream(stream); stream.State=state;
end
function verifyPortable(testCase,proof)
    encoded=string(jsonencode(proof.Result.Metrics));
    testCase.verifyEqual(proof.Result.Status,"passed");
    testCase.verifyTrue(isscalar(proof.Result.Metrics));
    testCase.verifyFalse(any(contains(encoded,["SourceFile","C:\\","C:/","NaN","Infinity"])));
    testCase.verifyGreaterThanOrEqual(proof.FigureCount,2);
    testCase.verifyLessThanOrEqual(proof.FigureCount,4);
    testCase.verifyTrue(proof.SameRNGHandle && proof.SameRNGState && proof.SamePath && proof.SameFolder);
end
function valid=outerSearchesAreLocal(study)
    evaluation=study.OuterEvaluation; valid=true;
    for fold=1:numel(evaluation.Searches)
        rows=evaluation.OuterSplits(fold).TrainIndices; test=evaluation.OuterSplits(fold).TestIndices;
        search=evaluation.Searches{fold}; prefix=search.BestEstimator.Steps{1}.Steps{1};
        valid=valid && isempty(intersect(rows,test)) && ...
            size(search.BestEstimator.Steps{end}.XScores,1)==numel(rows) && ...
            max(abs(prefix.Mean-mean(study.Training(rows,:),1)))<1e-12 && ...
            search.Execution.Method=="serial";
        for inner=1:numel(evaluation.InnerSplitsOriginal{fold})
            split=evaluation.InnerSplitsOriginal{fold}(inner);
            valid=valid && all(ismember([split.TrainIndices;split.TestIndices],rows)) && ...
                isempty(intersect(split.TrainIndices,split.TestIndices));
        end
    end
end
function valid=stabilityUsesCompleteWindows(study)
    valid=true; stability=study.Stability;
    for sample=1:size(stability.Supports,1)
        mask=stability.Supports(sample,:); matches=false;
        for interval=1:numel(study.Search.Intervals)
            reference=false(1,size(mask,2)); reference(study.Search.Intervals{interval})=true;
            matches=matches || isequal(mask,reference);
        end
        valid=valid && matches && all(stability.TrainIndices{sample}<=40) && ...
            numel(stability.TrainIndices{sample})==30;
    end
end
