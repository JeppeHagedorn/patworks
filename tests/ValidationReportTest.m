classdef ValidationReportTest < matlab.unittest.TestCase
    %ValidationReportTest - Verify auditable exports of completed validation
    methods (TestClassSetup)
        function addProject(t)
            root=fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Unit','Native','Validation'})
        function repeatedTestsAndUnusedRowsSurviveCSV(t)
            cv = repeatedResult();
            folder = destination(t);
            ids=["cal-1";"cal-2";"sample,three";"cal-4";"future"];
            r=patworks.validation.writeValidationReport(cv,OutputFolder=folder, ...
                Observed=[1;2;3;4;5],SampleIDs=ids,Groups=[1;1;2;2;3],Title="<checks & scores>");
            pred=readtable(r.PredictionsFile,'TextType','string');
            rows=readtable(r.SamplesFile);
            member=readtable(r.MembershipFile,'TextType','string');
            scores=readtable(r.FoldScoresFile);
            info=jsondecode(fileread(r.SummaryFile));
            t.verifyEqual(pred.OriginalRow,[3;2;3]);
            t.verifyEqual(pred.SampleID,ids([3;2;3]));
            t.verifyEqual(pred.Group,[2;1;2]);
            t.verifyEqual(pred.Observed1,[3;2;3]);
            t.verifyEqual(pred.Predicted1,[4;2;5]);
            t.verifyEqual(pred.Weight,[2;1;2]);
            t.verifyEqual(rows.TestAppearances,[0;1;2;0;0]);
            t.verifyEqual(rows.TrainAppearances,[2;0;0;1;0]);
            t.verifyEqual(member.OriginalRow,[4;1;3;2;1;3]);
            t.verifyEqual(member.Position,[1;2;1;2;1;1]);
            t.verifyEqual(scores.Score,cv.FoldScores,AbsTol=1e-12);
            manual=sqrt(sum(pred.Weight.*(pred.Observed1-pred.Predicted1).^2)/sum(pred.Weight));
            t.verifyEqual(info.PooledScore,manual,AbsTol=1e-12);
            t.verifyEqual(info.MeanFoldScore,mean(cv.FoldScores),AbsTol=1e-12);
            t.verifyTrue(contains(fileread(r.HTMLFile),'&lt;checks &amp; scores&gt;'));
        end

        function nestedInnerMapsUseOuterTrainingOrderAndRetainSettings(t)
            n=nestedResult();
            for fold=1:numel(n.Searches)
                search=n.Searches{fold};
                search.OptimalIndex=4;
                search.OptimalNumComponents=4;
                search.OptimalScore=.81;
                search.ScoreTolerance=.05;
                search.AtUpperComponentLimit=false;
                search.OptimalAtUpperComponentLimit=true;
                n.Searches{fold}=search;
            end
            r=patworks.validation.writeValidationReport(n,OutputFolder=destination(t));
            inner=readtable(r.InnerMembershipFile,'TextType','string');
            first=inner(inner.OuterFold==1 & inner.Fold==1,:);
            t.verifyEqual(first.OriginalRow,[3;1]);
            t.verifyEqual(first.Role,["train";"test"]);
            params=jsondecode(fileread(r.SummaryFile));
            t.verifyEqual(params.SelectedSettings(1).Parameters.BestParameters.Components,2);
            t.verifyEqual(params.SelectedSettings(2).Parameters.BestParameters.Components,3);
            t.verifyEqual(params.SelectedSettings(1).Parameters,n.Searches{1});
            t.verifyEqual(params.ModelRefitted,false);
        end

        function completedSearchWithOldFoldIDsKeepsClassifierLabels(t)
            ids=[9;2;9;2]; truth=["B";"A";"B";"B"];
            stored=struct('FoldIDs',ids,'FoldScores',[.5;1],'MeanScore',.75, ...
                'OutOfFoldPredictions',["B";"A";"B";"A"],'Scoring',"accuracy");
            search=struct('BestCV',stored,'BestParameters',struct('setting',@sin, ...
                'Preprocessing',patworks.preprocessing.StandardScaler(WithStd=false)), ...
                'BestIndex',2,'BestEstimator',[]);
            r=patworks.validation.writeValidationReport(search,OutputFolder=destination(t),Observed=truth);
            p=readtable(r.PredictionsFile,'TextType','string');
            t.verifyEqual(p.OriginalRow,[2;4;1;3]);
            t.verifyEqual(p.Observed1,truth(p.OriginalRow));
            t.verifyEqual(p.Predicted1,["A";"A";"B";"B"]);
            s=jsondecode(fileread(r.SummaryFile));
            t.verifyEqual(string(s.SelectedSettings.Parameters.BestParameters.setting.Function),"sin");
            t.verifyEqual(s.SelectedSettings.Parameters.BestParameters.Preprocessing.TemplateState.WithStd,false);
            t.verifyEmpty(s.PooledScore);
        end

        function legacyExplicitSplitsMustRetainTrainingMembership(t)
            old=repeatedResult();
            s=old.Splits;
            old=rmfield(old,{'Splits','PooledSampleIndices','PooledPredictions','PooledTruth'});
            old.TestIndices={s.TestIndices}';
            folder=destination(t);
            t.verifyError(@()patworks.validation.writeValidationReport(old,OutputFolder=folder, ...
                Observed=(1:5)'), 'patworks:integration:ValidationEvidence');
            t.verifyFalse(isfolder(folder));
            r=patworks.validation.writeValidationReport(old,OutputFolder=folder,Splits=s,Observed=(1:5)');
            t.verifyTrue(isfile(r.HTMLFile));
        end

        function rejectedNestedDesignPreservesEmptyDestination(t)
            n=nestedResult(); n.InnerSplitsOriginal{1}(1).TrainIndices=4;
            folder=destination(t); mkdir(folder);
            t.verifyError(@()patworks.validation.writeValidationReport(n,OutputFolder=folder), ...
                'patworks:integration:ValidationAlignment');
            files=dir(folder);
            t.verifyEmpty(files(~[files.isdir]));
            t.verifyFalse(isfolder(folder+".patworks-write-lock"));
        end

        function mismatchedTruthOrPooledRowOrderProducesNoReport(t)
            cv=repeatedResult(); folder=destination(t);
            t.verifyError(@()patworks.validation.writeValidationReport(cv,OutputFolder=folder, ...
                Observed=zeros(5,1)),'patworks:integration:ValidationAlignment');
            cv.PooledSampleIndices=flip(cv.PooledSampleIndices);
            cv.PooledSampleIndices(1)=2;
            t.verifyError(@()patworks.validation.writeValidationReport(cv,OutputFolder=folder), ...
                'patworks:integration:ValidationAlignment');
            t.verifyFalse(isfolder(folder));
        end

        function writerNeverReplacesExistingContents(t)
            folder=destination(t); mkdir(folder); file=fullfile(folder,'validation.html');
            writelines("keep",file);
            t.verifyError(@()patworks.validation.writeValidationReport(repeatedResult(),OutputFolder=folder), ...
                'patworks:integration:ReportFolderNotEmpty');
            t.verifyEqual(strtrim(string(fileread(file))),"keep");
        end

        function modelReportLinksPublishedEvidence(t)
            x=(1:12)'/6; X=[x x.^2 sin(x) cos(x)]; y=x+x.^2;
            model=patworks.regression.PLS(NumComponents=2);
            cv=patworks.modelSelection.crossValidate(model,X,y, ...
                FoldIDs=repmat([1;2;3],4,1),Scoring="rmse",NJobs=1);
            model=fit(model,X,y);
            r=patworks.validation.writeModelReport(model,X,y,OutputFolder=destination(t), ...
                ValidationResult=cv,SampleIDs=(101:112)');
            t.verifyTrue(isfile(r.HTMLFile));
            t.verifyTrue(isfile(r.ValidationReportFile));
            t.verifyTrue(all(isfile(r.FigureFiles)));
            t.verifyTrue(contains(fileread(r.HTMLFile),'href="validation/validation.html"'));
            pred=readtable(fullfile(r.OutputFolder,'validation','predictions.csv'));
            t.verifyEqual(pred.SampleID,100+pred.OriginalRow);
        end

        function chronologicalGapAndNeverTestedRowsArePreserved(t)
            x=(1:14)'; X=[x x.^2]; y=2*x;
            splits=patworks.modelSelection.makeSplits(14,Method="time",NumFolds=2, ...
                InitialTrainSize=4,TestSize=3,Gap=1);
            cv=patworks.modelSelection.crossValidate(patworks.regression.MLR(),X,y, ...
                Splits=splits,Scoring="rmse",NJobs=1);
            r=patworks.validation.writeValidationReport(cv,OutputFolder=destination(t));
            member=readtable(r.MembershipFile,'TextType','string');
            pred=readtable(r.PredictionsFile);
            samples=readtable(r.SamplesFile);
            t.verifyFalse(any(member.Fold==1 & member.OriginalRow==5));
            t.verifyEqual(pred.OriginalRow,(6:11)');
            t.verifyEqual(find(samples.TestAppearances==0),[1:5 12:14]');
        end

        function nestedGroupSearchCanBeExportedWithoutNewFits(t)
            x=(1:24)'/8; X=[x x.^2 sin(x)]; y=x+.2*x.^2;
            group=repelem((1:8)',3);
            outer=patworks.modelSelection.makeSplits(24,Method="group",NumFolds=2,Groups=group);
            run=patworks.modelSelection.nestedValidate(@innerSearch,X,y,OuterSplits=outer, ...
                Groups=group,NumInnerFolds=2,NJobs=1,Scoring="rmse");
            r=patworks.validation.writeValidationReport(run,OutputFolder=destination(t));
            source=readtable(r.InnerMembershipFile,'TextType','string');
            first=source(source.OuterFold==1 & source.Fold==1,:);
            t.verifyEmpty(intersect(first.Group(first.Role=="train"),first.Group(first.Role=="test")));
            t.verifyTrue(all(ismember(first.OriginalRow,outer(1).TrainIndices)));
            t.verifyTrue(isfile(r.SummaryFile));
        end

        function occupiedWriteReservationCannotBeStolen(t)
            folder=destination(t);
            mkdir(folder+".patworks-write-lock");
            t.verifyError(@()patworks.validation.writeValidationReport(repeatedResult(),OutputFolder=folder), ...
                'patworks:integration:ReportBusy');
            t.verifyTrue(isfolder(folder+".patworks-write-lock"));
            t.verifyFalse(isfolder(folder));
        end

    end
    methods (Test, TestTags = {'Windows'})
        function windowsWaitsForLockedReportMember(t)
            t.assumeTrue(ispc,'Exercises Windows file sharing.');
            folder=destination(t);
            publishWithFileLock(t,folder,false);
            t.verifyEqual(strtrim(string(fileread(fullfile(folder,'member.txt')))),"complete");
            assertCleanPublication(t,folder);
        end

        function windowsPreservesDestinationCreatedDuringRetry(t)
            t.assumeTrue(ispc,'Exercises Windows file sharing.');
            folder=destination(t);
            t.verifyError(@()publishWithFileLock(t,folder,true), ...
                'patworks:integration:ReportFolderNotEmpty');
            t.verifyEqual(strtrim(string(fileread(fullfile(folder,'other.txt')))),"occupied");
            t.verifyFalse(isfile(fullfile(folder,'member.txt')));
            assertCleanPublication(t,folder);
        end
    end
end

function publishWithFileLock(t,folder,createCompetingDestination)
    stream=[];
    releaseTimer=timer('StartDelay',0.45,'TimerFcn',@release);
    t.addTeardown(@closeHandles);
    patworks.validation.internal.writeReportFolder(folder,@holdReportOpen);

    function result=holdReportOpen(stage,output)
        file=fullfile(stage,'member.txt');
        writelines("complete",file);
        stream=System.IO.File.Open(char(file),System.IO.FileMode.Open, ...
            System.IO.FileAccess.Read,System.IO.FileShare.None);
        start(releaseTimer);
        result=output;
    end
    function release(~,~)
        if createCompetingDestination
            mkdir(folder);
            writelines("occupied",fullfile(folder,'other.txt'));
        end
        stream.Dispose();
    end
    function closeHandles()
        stop(releaseTimer);
        delete(releaseTimer);
        if ~isempty(stream), stream.Dispose(); end
    end
end

function assertCleanPublication(t,folder)
    contents=string({dir(fileparts(folder)).name});
    t.verifyEqual(contents(~ismember(contents,[".",".."])),"report");
end

function search=innerSearch(X,y,splits,~)
    factory=@(p)patworks.regression.PLS(NumComponents=p.Components);
    search=patworks.modelSelection.gridSearch(factory,struct('Components',{1 2}), ...
        X,y,Splits=splits,Scoring="rmse",NJobs=1);
end

function cv=repeatedResult()
    splits=struct('TrainIndices',{[4;1],1},'TestIndices',{[3;2],3});
    scores=[sqrt(2/3);2];
    cv=struct('Splits',splits,'FoldScores',scores,'MeanScore',mean(scores), ...
        'PooledScore',sqrt(2),'PooledTruth',[3;2;3],'PooledPredictions',[4;2;5], ...
        'PooledSampleIndices',[3;2;3],'PooledWeights',[2;1;2], ...
        'SplitPredictions',{{[4;2];5}},'TestCounts',[0;1;2;0;0],'Scoring',"rmse");
end

function n=nestedResult()
    outer=struct('TrainIndices',{[3;1],[4;2]},'TestIndices',{[4;2],[3;1]});
    inner1=struct('TrainIndices',{3,1},'TestIndices',{1,3});
    inner2=struct('TrainIndices',{4,2},'TestIndices',{2,4});
    local=struct('TrainIndices',{1,2},'TestIndices',{2,1});
    searchA=struct('BestParameters',struct('Components',2));
    searchB=struct('BestParameters',struct('Components',3));
    n=struct('OuterSplits',outer,'InnerSplitsOriginal',{{inner1;inner2}}, ...
        'InnerSplitsLocal',{{local;local}},'Searches',{{searchA;searchB}}, ...
        'FoldScores',[0;0],'MeanScore',0,'PooledScore',0,'PooledTruth',[4;2;3;1], ...
        'PooledPredictions',[4;2;3;1],'PooledSampleIndices',[4;2;3;1], ...
        'TestCounts',ones(4,1),'Scoring',"mae");
end

function folder=destination(t)
    fixture=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture());
    folder=fullfile(string(fixture.Folder),'report');
end
