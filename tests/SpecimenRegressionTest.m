classdef SpecimenRegressionTest < matlab.unittest.TestCase
    %SpecimenRegressionTest - Check physical scan, specimen and repeat units
    methods (TestClassSetup)
        function addProject(t)
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test,TestTags={'Unit','Native','Validation'})
        function unequalScanCountsHaveEqualSpecimenWeights(t)
            id=[ones(9,1);2]; y=[5*ones(9,1);8]; p=y+[ones(9,1);3];
            s=patworks.metrics.regressionStatistics(y,p,SpecimenIDs=id);
            t.verifyEqual(s.Summary.RMSE,sqrt(1.8),AbsTol=1e-12);
            t.verifyEqual(s.SpecimenSummary.RMSE,sqrt(5),AbsTol=1e-12);
            t.verifyEqual(s.SpecimenSummary.Bias,2);
            t.verifyEqual(s.SpecimenMeans.Scans,[9;1]);
            t.verifyEqual(s.SpecimenMeans.MeanPrediction,[6;11]);
            t.verifyEqual(s.Repeatability.PooledSD,0);
            t.verifyEqual(s.Repeatability.DegreesOfFreedom,8);
            extra=[10;1;2;3;4;5;6;7;8;9;1;2;3;4;5;6;7;8;9];
            r=patworks.metrics.regressionStatistics(y(extra),p(extra),SpecimenIDs=id(extra));
            t.verifyEqual(r.SpecimenSummary,s.SpecimenSummary);
        end

        function repeatabilitySeparatesBatchesAndConditions(t)
            y=ones(8,1);
            p=[1;3;7;7;5;9;4;12];
            s=patworks.metrics.regressionStatistics(y,p, ...
                SpecimenIDs=[1;1;1;1;2;2;2;3], ...
                Batches=[1;1;2;2;1;1;1;2], ...
                Conditions=["static";"static";"static";"static";"static";"static";"moving";"moving"]);
            t.verifyEqual(s.Repeatability.Condition,["static";"moving"]);
            t.verifyEqual(s.Repeatability.DegreesOfFreedom,[3;0]);
            t.verifyEqual(s.Repeatability.WithinSumSquares,[10;0]);
            t.verifyEqual(s.Repeatability.ReplicatedSets,[3;0]);
            t.verifyEqual(s.Repeatability.PooledSD(1),sqrt(10/3),AbsTol=1e-12);
            t.verifyTrue(isnan(s.Repeatability.PooledSD(2)));
        end

        function missingResponsesAndReusedIDsAcrossCohorts(t)
            s=missingSpecimenResults();
            t.verifyEqual(s.SpecimenMeans.ValidPairs,[2;1;0;2]);
            t.verifyEqual(s.SpecimenMeans.MeanPrediction,[3;8;NaN;6]);
            t.verifyEqual(s.SpecimenMeans.Observed,[1;8;4;6]);
            t.verifyEqual(s.SpecimenSummary.N,[1;0;1;1]);
            t.verifyTrue(all(isnan(s.SpecimenSummary.RPD)));
        end
    end
    methods (Test,TestTags={'Graphics','Validation'})
        function plotKeepsOriginalRowsWithMissingResponses(t)
            s=missingSpecimenResults();
            [fig,v]=patworks.plotting.plotRegressionResiduals(s,Unit="specimen",Response="y",Visible="off");
            t.addTeardown(@()delete(fig));
            t.verifyEqual(v.OriginalRows,{zeros(0,1);4});
            t.verifyEqual(v.ResponseIndex,2);
        end

    end
    methods (Test,TestTags={'Unit','Native','Validation'})
        function rejectsInconsistentReferencesEvenWhenAPredictionIsMissing(t)
            t.verifyError(@()patworks.metrics.regressionStatistics([1;2],[NaN;2],SpecimenIDs=[1;1]), ...
                'patworks:metrics:SpecimenReference');
        end

        function rejectsRepeatedPhysicalScanInOneCohort(t)
            t.verifyError(@()patworks.metrics.regressionStatistics([1;1],[1;2], ...
                SpecimenIDs=["A";"A"],ScanIDs=[7;7]),'patworks:metrics:DuplicateScans');
            t.verifyError(@()patworks.metrics.regressionStatistics([1;1],[1;2], ...
                Conditions=[1;2]),'patworks:metrics:ValidationSpecimens');
        end

        function repeatedCVReportsNeverCountTestAppearancesAsPhysicalReplicates(t)
            cv=specimenRun();
            f=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            out=patworks.validation.writeValidationReport(cv,OutputFolder=fullfile(f.Folder,'run'), ...
                SpecimenIDs=["stable";"stable";"other";"last"],Conditions=["A";"A";"A";"B"]);
            d=out.Diagnostics; sd=readtable(fullfile(out.OutputFolder,d.Repeatability));
            t.verifyEqual(d.Scope,"per fold");
            t.verifyEqual(sd.DegreesOfFreedom,[1;0;0]);
            t.verifyEqual(sd.WithinSumSquares,[2;0;0]);
            means=readtable(fullfile(out.OutputFolder,d.SpecimenMeans),'TextType','string');
            t.verifyEqual(means.Scans,[2;1;1]);
            t.verifyEqual(means.MeanPrediction,[2;2;9]);
            t.verifyEqual(d.FoldsWithSharedSpecimens,1);
        end

        function visualReportMatchesModelPredictionsAndExportsTheGap(t)
            cv=specimenRun(); cv.Splits=cv.Splits(1); cv.Splits.GapIndices=3;
            cv.FoldScores=1; cv.SplitPredictions=cv.SplitPredictions(1);
            cv.TestCounts=[1;1;0;0]; cv.PooledTruth=[2;2];
            f=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            out=patworks.validation.writeValidationReport(cv,OutputFolder=fullfile(f.Folder,'run'), ...
                SpecimenIDs=[1;1;2;3],ResponseNames="A < B",IncludePlots=true);
            d=out.Diagnostics;
            t.verifyEqual(d.Scope,"pooled distinct held-out scans");
            t.verifyTrue(all(isfile(fullfile(out.OutputFolder,[d.ResidualFigures;d.SplitFigure]))));
            text=fileread(out.HTMLFile);
            t.verifyTrue(contains(text,'A &lt; B') && contains(text,'<img src="cv-splits.png"'));
            t.verifyTrue(contains(text,'Equally weighted specimen means'));
            membership=readtable(out.MembershipFile,'TextType','string');
            t.verifyEqual(membership.OriginalRow(membership.Role=="gap"),3);
            means=readtable(fullfile(out.OutputFolder,d.SpecimenStatistics));
            t.verifyEqual(means.N,1); t.verifyEqual(means.RMSE,0);
        end

        function rpdScoringWritesRegressionDiagnostics(t)
            % RPD scorers are regression metrics: the report keeps its
            % regression section, and the CSV header and the summary name
            % the denominator.
            for scoring = ["rpd" "rpdsep" "RPDCV"]
                cv=specimenRun(); cv.Scoring=scoring;
                f=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
                out=patworks.validation.writeValidationReport(cv,OutputFolder=fullfile(f.Folder,'run'),IncludePlots=true);
                d=out.Diagnostics;
                t.verifyEqual(d.ScanStatistics,"scan-statistics.csv",scoring);
                t.verifyNotEmpty(d.ResidualFigures,scoring);
                t.verifyTrue(all(isfile(fullfile(out.OutputFolder,d.ResidualFigures))),scoring);
                header=readlines(fullfile(out.OutputFolder,d.ScanStatistics),Encoding="UTF-8");
                t.verifyTrue(contains(header(1),"RPD (SD/RMSE)"),scoring);
                t.verifyEmpty(regexp(header(1),'(^|,)"?RPD"?(,|$)','once'),scoring);
                text=string(fileread(out.HTMLFile));
                t.verifyTrue(contains(text,"Regression diagnostics"),scoring);
                if scoring=="rpdsep"
                    t.verifyTrue(contains(text,"RPDCV (SD/SEP)"));
                else
                    t.verifyTrue(contains(text,"RPDCV (SD/RMSE)"),scoring);
                end
            end
            % The CSV helper leaves the table values and other names alone.
            s=patworks.metrics.regressionStatistics([1;2;4],[1.5;2;3]);
            c=patworks.internal.csvReadyTable(s.Summary);
            t.verifyEqual(c.("RPD (SD/RMSE)"),s.Summary.RPD);
            t.verifyEqual(setdiff(c.Properties.VariableNames,s.Summary.Properties.VariableNames),{'RPD (SD/RMSE)'});
            % RPDC, RPDCV and RPDP columns get their denominator too.
            b=table(1,2,'VariableNames',{'RMSECV','RPDCV'});
            b.Properties.VariableDescriptions={'','RPDCV = reference SD / RMSECV (SD/RMSE)'};
            t.verifyEqual(patworks.internal.csvReadyTable(b).Properties.VariableNames,{'RMSECV','RPDCV (SD/RMSE)'});
            % A saved study writes accepted result tables the same way.
            f=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            entry=struct('Path',"tables/validation_Statistics.csv",'Kind',"table", ...
                'Value',s.Summary,'Role',"statistics",'Optional',false);
            study=patworks.app.internal.writeStudy(fullfile(f.Folder,'study'),entry,struct());
            header=readlines(fullfile(study,'tables','validation_Statistics.csv'),Encoding="UTF-8");
            t.verifyTrue(contains(header(1),"RPD (SD/RMSE)"));
            b=patworks.metrics.regressionStatistics([1;2;4;5],[1.5;2;3;5],Batches=[1;1;2;2],NumBootstraps=20);
            t.verifySubstring(b.Intervals.Properties.VariableDescriptions{3},"SD/RMSE");
        end

        function numericClassificationPlotsOnlyTheDesign(t)
            cv=specimenRun(); cv.Scoring="accuracy";
            f=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            out=patworks.validation.writeValidationReport(cv,OutputFolder=fullfile(f.Folder,'run'),IncludePlots=true);
            t.verifyTrue(isfile(fullfile(out.OutputFolder,out.Diagnostics.SplitFigure)));
            t.verifyEmpty(out.Diagnostics.ResidualFigures);
            t.verifyEqual(out.Diagnostics.ScanStatistics,"");
        end
    end
end

function cv=specimenRun()
    splits=struct('TrainIndices',{4,[2;3]},'TestIndices',{[1;2],[1;4]});
    cv=struct('Splits',splits,'FoldScores',[1;1],'MeanScore',1, ...
        'PooledTruth',[2;2;2;8],'SplitPredictions',{{[1;3];[2;9]}}, ...
        'TestCounts',[2;1;0;1],'Scoring',"rmse");
end

function s=missingSpecimenResults()
    y=[1 NaN;1 4;8 6;NaN 6]; p=[2 100;4 NaN;8 7;8 5];
    s=patworks.metrics.regressionStatistics(y,p,SpecimenIDs=ones(4,1), ...
        ScanIDs=[1;2;1;2],Cohorts=["A";"A";"B";"B"],ResponseNames=["x","y"]);
end
