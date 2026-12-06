function report = writePairedModelReport(comparison,options)
    %writePairedModelReport - Export a paired model comparison as an HTML report with CSV tables
    %   R = patworks.validation.writePairedModelReport(C, OutputFolder=F) writes
    %   the result C of patworks.metrics.pairedModelComparison to a new or
    %   empty folder: comparison.html with the per-response table (RMSE, MAE,
    %   bias, SEP, Syx and slope of both models and their differences), the
    %   bootstrap intervals when present, one PNG plot per response and the
    %   evidence tables as CSV. Use it to document why a candidate model
    %   replaces a baseline.
    %
    %   Options:
    %       OutputFolder - new or empty folder (required); never overwritten
    %       Title        - report title (default "Paired model comparison")
    %       IncludePlots - export one plot per response (default true)
    %
    %   Result:
    %       OutputFolder, HTMLFile (comparison.html), Tables (CSV file names),
    %       Figures (PNG file names)
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       pls3 = patworks.regression.PLS(NumComponents=3);
    %       pls5 = patworks.regression.PLS(NumComponents=5);
    %       a = patworks.modelSelection.crossValidate(pls3, cal.X, cal.Y, FoldIDs=folds, NJobs=1);
    %       b = patworks.modelSelection.crossValidate(pls5, cal.X, cal.Y, FoldIDs=folds, NJobs=1);
    %       c = patworks.metrics.pairedModelComparison(a, b, ModelNames=["3 LV" "5 LV"]);
    %       report = patworks.validation.writePairedModelReport(c, OutputFolder=tempname);
    %       disp(report.HTMLFile)
    %
    %   See also patworks.metrics.pairedModelComparison, writeValidationReport,
    %       patworks.plot.comparison
    arguments
        comparison (1,1) struct
        options.OutputFolder (1,1) string = ""
        options.IncludePlots (1,1) logical = true
        options.Title (1,1) string = "Paired model comparison"
    end
    required={'Summary','Appearances','Coverage','BySpecimen','ByBatch','Intervals','ModelNames'};
    if ~all(isfield(comparison,required)) || ~istable(comparison.Summary) || isempty(comparison.Summary)
        error('patworks:integration:PairedEvidence','Supply a completed pairedModelComparison result.');
    end
    report=patworks.validation.internal.writeReportFolder(options.OutputFolder, ...
        @(stage,output)writeComparison(comparison,options,stage,output));
end

function report = writeComparison(c,options,stage,output)
    escape=@patworks.validation.internal.escapeHTML;
    heading=escape(options.Title);
    names=escape(c.ModelNames);
    css=patworks.validation.internal.reportStyle();
    html=["<!doctype html><html lang=""en""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width, initial-scale=1""><title>"+heading+"</title>"; ...
        css; "</head><body>"; ...
        "<h1>"+heading+"</h1><p>Differences are "+names(2)+" minus "+names(1)+ ...
        ". Negative changes in RMSE or MAE favor "+names(2)+". Bias uses prediction minus reference.</p>"; ...
        "<p>Evidence from "+escape(c.Source)+". Pairing uses "+escape(c.Identity)+ ...
        ". Each eligible held-out appearance contributes its recorded evaluation weight.</p>"; ...
        "<div class=""scroll""><table><thead><tr><th>Response</th><th>Usable pairs</th><th>Excluded pairs</th><th>Unique tested scans</th><th>"+names(1)+" RMSE</th><th>"+ ...
        names(2)+" RMSE</th><th>RMSE difference</th><th>MAE difference</th><th>Bias difference</th><th>"+names(1)+" SEP</th><th>"+names(2)+" SEP</th><th>"+names(1)+" Syx</th><th>"+names(2)+" Syx</th><th>"+names(1)+" Slope</th><th>"+names(2)+" Slope</th></tr></thead><tbody>"];
    s=c.Summary;
    html=[html; "<tr><td>"+escape(s.Response)+"</td><td>"+string(s.Pairs)+"</td><td>"+ ...
        string(s.Appearances-s.Pairs)+"</td><td>"+string(s.UniqueSamples)+"</td><td>"+ ...
        compose("%.5g",s.RMSE_A)+"</td><td>"+compose("%.5g",s.RMSE_B)+"</td><td>"+ ...
        compose("%.5g",s.DeltaRMSE)+"</td><td>"+compose("%.5g",s.DeltaMAE)+"</td><td>"+ ...
        compose("%.5g",s.DeltaBias)+"</td><td>"+compose("%.5g",s.SEP_A)+"</td><td>"+ ...
        compose("%.5g",s.SEP_B)+"</td><td>"+compose("%.5g",s.Syx_A)+"</td><td>"+ ...
        compose("%.5g",s.Syx_B)+"</td><td>"+compose("%.5g",s.Slope_A)+"</td><td>"+ ...
        compose("%.5g",s.Slope_B)+"</td></tr>"; "</tbody></table></div>"];
    fields=["Summary","Appearances","Coverage","BySpecimen","ByBatch","Intervals"];
    filenames=["summary.csv","paired-predictions.csv","sample-coverage.csv","by-specimen.csv", ...
        "by-batch.csv","paired-intervals.csv"];
    descriptions=["Per-response metrics","Paired predictions, weights and inclusion", ...
        "Coverage per original scan","Per-specimen error","Per-batch error","Paired bootstrap intervals"];
    available=false(size(fields));
    for k=1:numel(fields)
        values=c.(fields(k));
        if isempty(values), continue; end
        writetable(values,fullfile(stage,filenames(k)));
        available(k)=true;
    end
    if ~isempty(c.Intervals)
        html(end+1)="<h2>Paired uncertainty</h2><p>"+compose("%.4g",100*c.Confidence)+ ...
            "% percentile intervals resample whole "+escape(c.BootstrapUnit)+ ...
            " units with their paired predictions. They condition on the fitted models and the observed validation design.</p>";
        bounds=c.Intervals;
        html=[html;"<table><thead><tr><th>Response</th><th>Difference</th><th>Lower</th><th>Upper</th><th>Eligible units</th><th>Valid draws</th></tr></thead><tbody>"; ...
            "<tr><td>"+escape(bounds.Response)+"</td><td>"+escape(bounds.Metric)+"</td><td>"+ ...
            compose("%.5g",bounds.Lower)+"</td><td>"+compose("%.5g",bounds.Upper)+"</td><td>"+ ...
            string(bounds.Clusters)+"</td><td>"+string(bounds.ValidReplicates)+"</td></tr>"; ...
            "</tbody></table>"];
    end
    figures=strings(0,1);
    if options.IncludePlots
        for k=1:height(s)
            if s.Pairs(k)==0, continue; end
            file="comparison-"+k+".png";
            fig=patworks.plotting.plotPairedModelComparison(c,Response=s.Response(k),Visible="off");
            cleanup=onCleanup(@()delete(fig));
            exportgraphics(fig,fullfile(stage,file),Resolution=150);
            clear cleanup
            figures(end+1,1)=file; %#ok<AGROW>
            html(end+1)="<p><img src="""+file+""" alt=""Paired errors for "+escape(s.Response(k))+"""></p>"; %#ok<AGROW>
        end
    end
    links="<li><a href="""+filenames(available)+""">"+descriptions(available)+"</a></li>";
    html=[html;"<h2>Evidence tables</h2><ul>";links(:);"</ul></body></html>"];
    writelines(html,fullfile(stage,'comparison.html'),Encoding="UTF-8");
    report=struct('OutputFolder',output,'HTMLFile',fullfile(output,'comparison.html'), ...
        'Tables',filenames(available),'Figures',figures);
end
