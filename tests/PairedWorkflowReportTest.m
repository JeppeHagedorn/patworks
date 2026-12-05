classdef PairedWorkflowReportTest < matlab.unittest.TestCase
    methods (Test)
        function plotsAndCSVDescribeTheSamePairs(t)
            a=table(["a";"b";"c"],["X";"X";"Y"],[3;4;5],[4;5;5], ...
                'VariableNames',{'SampleID','Batch','Observed','Predicted'});
            b=a; b.Predicted=[3;4;7];
            r=patworks.metrics.pairedModelComparison(a,flipud(b),ResponseNames="A<B", ...
                BootstrapUnit="batch",NumBootstraps=100);
            [f,v]=patworks.plotting.plotPairedModelComparison(r,Visible="off");
            t.addTeardown(@()delete(f));
            t.verifyEqual(v.Level,"batch");
            t.verifyEqual(v.DeltaRMSE,[-1;2]);
            t.verifyEqual(v.Labels,["X";"Y"]);
            folder=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            p=patworks.validation.writePairedModelReport(r,OutputFolder=folder,Title="A < B");
            page=fileread(p.HTMLFile);
            t.verifySubstring(page,'A &lt; B');
            t.verifySubstring(page,'A&lt;B');
            t.verifySubstring(page,'95% percentile intervals');
            t.verifySubstring(page,'DeltaRMSE');
            t.verifyTrue(isfile(fullfile(folder,p.Figures)));
            csv=readtable(fullfile(folder,'summary.csv'));
            t.verifyEqual(csv.DeltaRMSE,r.Summary.DeltaRMSE,AbsTol=1e-12);
            t.verifyError(@()patworks.validation.writePairedModelReport(r,OutputFolder=folder), ...
                'patworks:integration:ReportFolderNotEmpty');
        end
        function reportsMissingResponseWithoutFigure(t)
            a=table(["x";"y"],[NaN;1],[NaN;NaN],'VariableNames',{'SampleID','Observed','Predicted'});
            r=patworks.metrics.pairedModelComparison(a,a);
            folder=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            p=patworks.validation.writePairedModelReport(r,OutputFolder=folder);
            t.verifyEmpty(p.Figures);
            t.verifyTrue(isfile(p.HTMLFile));
        end
    end
end
