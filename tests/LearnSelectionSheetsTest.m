classdef LearnSelectionSheetsTest < matlab.unittest.TestCase
    %LearnSelectionSheetsTest - Check complete learning workflows and evidence
    properties (TestParameter)
        sheet={"experimentalDesignPlanning"}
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
            testCase.verifyNotEmpty(regexp(source,'(?m)^%\[text\] ## Try this','once'));
            testCase.verifyNotEmpty(regexp(source,'(?mi)^%.*(interpret|assumption|limitation)','once'));
            testCase.verifyEmpty(regexp(source, ...
                '(?m)^\s*(clear\s*(;|$)|clear\s+all\b|clearvars\b|close\s+all\b|addpath\b|rmpath\b)','once'));
            if string(sheet)~="experimentalDesignPlanning"
                testCase.verifyTrue(contains(source,'patworks.datasets.loadStudy('));
                testCase.verifyFalse(contains(source,'loadPLSToolboxDemo'));
            end
        end
        function beerSheetIsAPlainTextLiveScript(testCase,publicStudySheet)
            source=fileread(sourceFile(publicStudySheet));
            testCase.verifyTrue(startsWith(source,'%[text] # '));
            testCase.verifyGreaterThanOrEqual(numel(regexp(source,'(?m)^%\[text\] ## ','match')),5);
            testCase.verifyNotEmpty(regexp(source,'(?m)^%\[text\] ## Try this','once'));
            testCase.verifyTrue(contains(source,'patworks.datasets.load("beer")'));
            testCase.verifyFalse(contains(source,["loadPLSToolboxDemo","onCleanup","restoreSession"]));
            testCase.verifyEmpty(regexp(source, ...
                '(?m)^\s*(clear\s*(;|$)|clear\s+all\b|clearvars\b|close\s+all\b|addpath\b|rmpath\b)','once'));
            testCase.verifyEmpty(regexp(source,'(?m)^function\s','once'));
            testCase.verifyNotEmpty(regexp(source,'%\[appendix\]\{"version":"1.0"\}','once'));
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
        function bestSettingIsNearTheTrueOptimumAndTheSameInTheWindows(testCase)
            % The true quadratic is highest at 58.98 degC and pH 5.864. In
            % 20000 simulated repeats of the experiment (NumPy) the fitted
            % optimum had a standard deviation of 0.44 degC and 0.026.
            proof=runStudy("experimentalDesignPlanning"); metrics=proof.Result.Metrics;
            testCase.verifyEqual(metrics.BestTemperature,58.98,AbsTol=3);
            testCase.verifyEqual(metrics.BestPH,5.864,AbsTol=0.2);
            testCase.verifyTrue(metrics.WindowsAgree);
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
            proof=runBeerSheet("beerIntervalSelection"); w=proof.Workspace;
            testCase.verifySize(w.cal.X,[40 926]);
            testCase.verifySize(w.test.X,[20 926]);
            testCase.verifyEmpty(intersect(w.cal.SampleID,w.test.SampleID));
            testCase.verifyEqual(size(w.search.BestEstimator.Steps{end}.XScores,1),40);
            testCase.verifyEqual(w.search.BestEstimator.Steps{1}.Steps{1}.Mean, ...
                mean(w.cal.X,1),AbsTol=1e-12);
            testCase.verifyEqual(w.testPrediction,w.search.BestEstimator.predict(w.test.X),AbsTol=1e-12);
            testCase.verifyEqual(proof.Result.Metrics.HoldoutRMSE, ...
                patworks.metrics.rmse(w.test.Y,w.testPrediction),AbsTol=1e-12);
        end
        function beerOuterFoldsRepeatCompleteIntervalSearchWithoutLeakage(testCase)
            proof=runBeerSheet("beerIntervalSelection"); w=proof.Workspace;
            testCase.verifyNumElements(w.outer.Searches,3);
            testCase.verifyTrue(outerSearchesAreLocal(w.outer,w.cal.X));
            testCase.verifyTrue(all(w.outer.TestCounts==1));
            testCase.verifyEqual(w.outer.Execution.Method,"serial");
            testCase.verifyGreaterThan(height(w.outer.Searches{1}.Results),5);
            testCase.verifyNotEmpty(w.search.SelectedIndices);
        end
        function beerStabilityRerunsWholeIntervalSelectionOnTrainingSubsamples(testCase)
            proof=runBeerSheet("beerSelectionStability"); w=proof.Workspace; stability=w.stability;
            testCase.verifyEqual(stability.SuccessfulResamples,6);
            testCase.verifyEqual(stability.FailedResamples,0);
            testCase.verifySize(stability.Supports,[6 size(w.cal.X,2)]);
            testCase.verifyTrue(stabilityUsesCompleteWindows(stability,w.search.Intervals));
            testCase.verifyTrue(all(stability.SelectionFrequency>=0 & ...
                stability.SelectionFrequency<=1));
            testCase.verifyEqual(stability.Execution.Method,"serial");
            % The plotted frequency is the share of subsamples selecting each channel.
            testCase.verifyEqual(w.frequency.X,mean(double(stability.Supports),1),AbsTol=1e-15);
            testCase.verifyEqual(size(w.search.BestEstimator.Steps{end}.XScores,1),40);
        end
        function publicStudySheetIsPortableDeterministicAndEnvironmentPreserving(testCase,publicStudySheet)
            first=runBeerSheet(publicStudySheet); second=runBeerSheet(publicStudySheet,true);
            testCase.verifyEqual(first.Result.Metrics,second.Result.Metrics);
            verifyPortable(testCase,first); verifyPortable(testCase,second);
            testCase.verifyEqual(numel(first.Result.Figures),first.FigureCount);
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
function valid=outerSearchesAreLocal(evaluation,training)
    valid=true;
    for fold=1:numel(evaluation.Searches)
        rows=evaluation.OuterSplits(fold).TrainIndices; test=evaluation.OuterSplits(fold).TestIndices;
        search=evaluation.Searches{fold}; prefix=search.BestEstimator.Steps{1}.Steps{1};
        valid=valid && isempty(intersect(rows,test)) && ...
            size(search.BestEstimator.Steps{end}.XScores,1)==numel(rows) && ...
            max(abs(prefix.Mean-mean(training(rows,:),1)))<1e-12 && ...
            search.Execution.Method=="serial";
        for inner=1:numel(evaluation.InnerSplitsOriginal{fold})
            split=evaluation.InnerSplitsOriginal{fold}(inner);
            valid=valid && all(ismember([split.TrainIndices;split.TestIndices],rows)) && ...
                isempty(intersect(split.TrainIndices,split.TestIndices));
        end
    end
end
function valid=stabilityUsesCompleteWindows(stability,intervals)
    valid=true;
    for sample=1:size(stability.Supports,1)
        mask=stability.Supports(sample,:); matches=false;
        for interval=1:numel(intervals)
            reference=false(1,size(mask,2)); reference(intervals{interval})=true;
            matches=matches || isequal(mask,reference);
        end
        valid=valid && matches && all(stability.TrainIndices{sample}<=40) && ...
            numel(stability.TrainIndices{sample})==30;
    end
end
function proof=runBeerSheet(name,fresh)
    % Run a beer Learn sheet once (cached by source text) and record its effects.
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
    workspace=sheetWorkspace(file);
    created=setdiff(findall(groot,'Type','figure'),figures);
    proof=struct('Result',workspace.learnResult,'Workspace',workspace,'FigureCount',numel(created), ...
        'SameRNGHandle',isequal(RandStream.getGlobalStream(),stream), ...
        'SameRNGState',isequal(stream.State,state),'SamePath',isequal(path,originalPath), ...
        'SameFolder',isequal(pwd,originalFolder));
    cache.(key)=struct('Source',source,'Proof',proof);
end
function sheetVariables=sheetWorkspace(sheetSource)
    % Run a Learn sheet in this workspace and return every variable it leaves.
    run(sheetSource);
    sheetNames=setdiff(who,{'sheetSource'});
    sheetVariables=struct();
    for sheetIndex=1:numel(sheetNames)
        sheetVariables.(sheetNames{sheetIndex})=eval(sheetNames{sheetIndex});
    end
end
