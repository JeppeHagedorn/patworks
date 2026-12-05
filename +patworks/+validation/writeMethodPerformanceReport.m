function report = writeMethodPerformanceReport(assessment,folder,options)
    %writeMethodPerformanceReport - Export a completed analytical assessment
    %   R = writeMethodPerformanceReport(A,FOLDER) writes a readable HTML
    %   summary, condition plots, CSV evidence and a MAT snapshot into a
    %   new or empty directory. IncludePlots=false skips figure export.
    %
    %   See also patworks.validation.assessMethodPerformance
    arguments
        assessment (1,1) struct
        folder (1,1) string
        options.IncludePlots (1,1) logical = true
    end
    try
        report = patworks.validation.internal.writeReportFolder(folder, ...
            @(stage,out)publish(assessment,stage,out,options.IncludePlots));
    catch problem
        if strcmp(problem.identifier,'patworks:integration:ReportFolderNotEmpty')
            error('patworks:validation:OutputExists','Choose a new or empty report folder.');
        end
        rethrow(problem);
    end
end

function r = publish(a,stage,out,includePlots)
    escape = @patworks.validation.internal.escapeHTML;
    css = patworks.validation.internal.reportStyle();
    fields = ["Agreement","Levels","Precision","Components","Criteria","Sensitivity", ...
        "LowLevels","SystemChecks","SystemSuitability","TestedLevels","SignalResponse","PrecisionByLevel","Reports","Observations"];
    html = ["<!doctype html><html lang=""en""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width, initial-scale=1""><title>Method performance</title>"; ...
        css; "</head><body>"; ...
        "<h1>Analytical method performance</h1><h2>"+escape(a.Conclusion)+"</h2>"; ...
        "<p>"+a.Design.Rows+" physical observations, "+a.Design.Reports+" reportable units. Measurement units are "+ ...
        escape(a.Options.Units)+". Precision scope is "+escape(a.Options.Scope)+" for "+a.Options.ScansPerResult+" scan(s) per preparation.</p>"; ...
        "<p>Individual prediction intervals describe independent observed reports. Projected intervals combine level bias and estimated precision for the selected operating conditions. N/E means insufficient evidence.</p>"];
    for note = a.Design.Notes'
        html(end+1,1) = "<p>"+escape(note)+"</p>";
    end
    evidence = ["TestedLevels","Criteria","Precision","Agreement","Levels","Sensitivity","LowLevels","SystemSuitability"];
    for field = evidence
        t = a.(field);
        if isempty(t), continue; end
        html = [html;"<h2>"+field+"</h2>";htmlTable(t,escape)]; %#ok<AGROW>
    end
    figures = strings(0,1);
    if includePlots
        for k = 1:height(a.Agreement)
            f = patworks.validation.plotMethodPerformance(a,Condition=a.Agreement.Condition(k),Visible="off");
            closeOnExit = onCleanup(@()delete(f));
            filename = "performance-"+k+".png";
            exportgraphics(f,fullfile(stage,filename),Resolution=150);
            clear closeOnExit
            figures(end+1,1) = filename; %#ok<AGROW>
            html(end+1,1) = "<figure><img alt=""Measurement error and precision"" src="""+filename+"""></figure>"; %#ok<AGROW>
        end
    end
    html(end+1,1) = "<h2>Evidence and settings</h2><ul>";
    for field = fields
        filename = lower(field)+".csv";
        writetable(a.(field),fullfile(stage,filename));
        html(end+1,1) = "<li><a href="""+filename+""">"+field+"</a></li>";
    end
    writelines(jsonencode(a.Options,PrettyPrint=true),fullfile(stage,'settings.json'),Encoding="UTF-8");
    save(fullfile(stage,'assessment.mat'),'a');
    html(end+1,1) = "<li><a href=""settings.json"">Settings</a></li><li><a href=""assessment.mat"">Complete MATLAB result</a></li></ul></body></html>";
    writelines(html,fullfile(stage,'index.html'),Encoding="UTF-8");
    r = struct('OutputFolder',out,'HTMLFile',fullfile(out,'index.html'),'Figures',figures);
end

function lines = htmlTable(t,escape)
    names = string(t.Properties.VariableNames);
    lines = strings(height(t)+2,1);
    lines(1) = "<div class=""scroll""><table><thead><tr>"+join("<th>"+escape(names)+"</th>","")+"</tr></thead><tbody>";
    for k = 1:height(t)
        values = strings(1,width(t));
        for j = 1:width(t)
            x = t{k,j};
            if isnumeric(x)
                if isnan(x), values(j) = "N/E"; else, values(j) = compose("%.5g",x); end
            else
                values(j) = escape(string(x));
            end
        end
        lines(k+1) = "<tr>"+join("<td>"+values+"</td>","")+"</tr>";
    end
    lines(end) = "</tbody></table></div>";
end
