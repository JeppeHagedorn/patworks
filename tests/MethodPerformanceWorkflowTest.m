classdef MethodPerformanceWorkflowTest < matlab.unittest.TestCase
    methods (Test)
        function independentIDColumnSurvivesNormalization(t)
            d = fixtureStudy(); d.IndependentID = "sample-"+d.ReportID;
            a = patworks.validation.assessMethodPerformance(d,IndependentUnit="IndependentID",NumSimulations=0);
            t.verifyEqual(a.Levels.IndependentUnits,[4;4]);
            t.verifyEqual(a.Observations.IndependentID,d.IndependentID);
        end
        function oneSimulationCannotGivePrecisionUncertainty(t)
            t.verifyError(@()patworks.validation.assessMethodPerformance(fixtureStudy(),NumSimulations=1), ...
                'patworks:validation:Simulations');
        end
        function perfectReplicatesHaveNoPureErrorForAnFTest(t)
            x = repelem([.2;.6;1.7;4.1],3);
            d = table(x,1.7*x+.31,(1:numel(x))',VariableNames=["Reference","Result","ID"]);
            a = patworks.validation.assessMethodPerformance(d,IndependentUnit="ID",NumSimulations=0);
            t.verifyTrue(isnan(a.Agreement.LackOfFitP));
            t.verifyTrue(isnan(a.Agreement.LackOfFitF));
        end
        function entirelyMissingLevelCannotDisappearFromDecision(t)
            d = fixtureStudy(); d.Result(d.Reference==2) = NaN;
            a = patworks.validation.assessMethodPerformance(d,IndependentUnit="ReportID",BiasLimit=5,NumSimulations=0);
            t.verifyEqual(a.Levels.Reference,[1;2]);
            t.verifyEqual(a.Levels.MissingPairs,[0;4]);
            t.verifyEqual(a.Levels.Reports,[4;0]);
            t.verifyEqual(a.TestedLevels.Status(2),"insufficient evidence");
            t.verifyEqual(a.Conclusion,"insufficient evidence");
        end
        function unbalancedCrossedDesignMatchesExplicitPairCalculation(t)
            stream = RandStream('mt19937ar','Seed',51);
            [s,p,d,j] = ndgrid(1:3,1:3,1:4,1:2);
            rows = mod((1:numel(s))',7)~=1;
            prep = findgroups(p(:),d(:),j(:));
            raw = 10+randn(stream,numel(s),1)+p(:)-d(:)+2*j(:);
            data = table(ones(nnz(rows),1)*10,raw(rows),prep(rows),d(rows),j(rows), ...
                VariableNames=["Reference","Result","Preparation","Day","Analyst"]);
            a = patworks.validation.assessMethodPerformance(data,NumSimulations=0);
            [u,v] = find(triu(true(height(data)),1));
            ids = data{:,["Preparation","Day","Analyst"]};
            X = double([true(size(u)),ids(u,:)~=ids(v,:)]);
            expected = lsqnonneg(X,(data.Result(u)-data.Result(v)).^2/2);
            t.verifyEqual(a.Components.Variance,expected,AbsTol=1e-9);
        end
        function criteriaLocateTheAffectedLevels(t)
            d = fixtureStudy();
            d.Result(d.Reference==2) = d.Result(d.Reference==2)+1;
            a = patworks.validation.assessMethodPerformance(d,IndependentUnit="ReportID", ...
                BiasLimit=.45,PrecisionByLevel=true,NumSimulations=0);
            t.verifyEqual(a.TestedLevels.Status,["within criterion";"outside criterion"]);
            t.verifyEqual(height(a.PrecisionByLevel),8);
            t.verifyEqual(a.PrecisionByLevel.Reference,repelem([1;2],4));
        end
        function sensitivityShowsLocalSignalChanges(t)
            d = fixtureStudy(); d.Signal = 2*d.Reference;
            a = patworks.validation.assessMethodPerformance(d,NumSimulations=0);
            t.verifyEqual(a.SignalResponse.AdjacentSlope,[NaN;2],AbsTol=1e-12);
        end
        function demoReproducesIllustrativeCurvature(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
            result = demoMethodPerformance(Visible="off");
            t.addTeardown(@delete,result.Figures);
            t.verifyEqual(result.Assessment.Agreement.Slope,1,AbsTol=1e-10);
            t.verifyEqual(result.Assessment.Agreement.MaxDeparture,.36,AbsTol=1e-10);
            t.verifyEqual(result.Assessment.SystemSuitability.Outside,1);
        end
        function projectedIntervalTracksReportingProtocol(t)
            d = fixtureStudy();
            a = patworks.validation.assessMethodPerformance(d,ScansPerResult=1,Scope="scan", ...
                ProjectedErrorLimit=.2,NumSimulations=0);
            b = patworks.validation.assessMethodPerformance(d,ScansPerResult=4,Scope="scan", ...
                ProjectedErrorLimit=.2,NumSimulations=0);
            t.verifyEqual(a.Levels.ProjectedUpper-a.Levels.ProjectedLower, ...
                2*(b.Levels.ProjectedUpper-b.Levels.ProjectedLower),AbsTol=1e-10);
            t.verifyEqual(b.Levels.Bias,a.Levels.Bias,AbsTol=1e-12);
            t.verifyTrue(all(isnan(a.Levels.FutureUpper)));
        end
        function missingMemberLeavesReportIncomplete(t)
            d = fixtureStudy(); d.Result(1) = NaN;
            a = patworks.validation.assessMethodPerformance(d,NumSimulations=0);
            t.verifyTrue(isnan(a.Reports.Result(1)));
            t.verifyEqual(a.Reports.UsableScans(1),1);
        end
        function exportFromMappedCSV(t)
            folder = t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            d = renamevars(fixtureStudy(),["Result","Reference"],["PAT","HPLC"]);
            file = fullfile(folder,'data.csv'); writetable(d,file);
            a = patworks.validation.assessMethodPerformance(file,ColumnMap=struct('Result',"PAT",'Reference',"HPLC"));
            t.verifyEqual(a.Agreement.Reports,8);
            note = fullfile(folder,'original.txt'); writelines("retained",note);
            t.verifyError(@()patworks.validation.writeMethodPerformanceReport(a,folder), ...
                'patworks:validation:OutputExists');
            t.verifyTrue(isfile(note));
        end
        function interactiveScopeUpdatesStoredResult(t)
            app = patworks.validation.methodPerformanceApp(fixtureStudy(),Visible="off",NumSimulations=0);
            t.addTeardown(@delete,app.Figure);
            t.verifyEqual(app.Figure.UserData.Assessment.Options.Scope,"repeatability");
            app.Scope.Value = 'scan';
            app.Apply.ButtonPushedFcn(app.Apply,[]);
            t.verifyEqual(app.Figure.UserData.Assessment.Options.Scope,"scan");
            t.verifyTrue(isvalid(app.Figure));
        end
        function emptyCheckEvidenceIsExplicit(t)
            a = patworks.validation.assessMethodPerformance(fixtureStudy(),CheckLimit=.2,NumSimulations=0);
            t.verifyEqual(a.SystemSuitability.Status,"insufficient evidence");
        end
        function roleSpecificIDsCanBeAbsent(t)
            d = fixtureStudy(); d.Preparation = string(d.Preparation);
            d.Role = repmat("validation",height(d),1);
            d.Role(end) = "system-check"; d.ReportID(end) = 30;
            d.Preparation(end) = missing;
            a = patworks.validation.assessMethodPerformance(d,CheckLimit=1,NumSimulations=0);
            t.verifyEqual(height(a.SystemChecks),1);
        end
    end
end

function d = fixtureStudy()
    ref = repelem([1;2],8);
    prep = repelem((1:8)',2);
    d = table(ref,ref+repmat([-.1;.1;0;.2],4,1),prep,prep, ...
        VariableNames=["Reference","Result","Preparation","ReportID"]);
end
