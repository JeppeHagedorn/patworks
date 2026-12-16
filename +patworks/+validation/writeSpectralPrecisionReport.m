function report = writeSpectralPrecisionReport(assessment,folder,options)
    %writeSpectralPrecisionReport - Export a spectral precision study as an HTML report with CSV tables
    %   R = patworks.validation.writeSpectralPrecisionReport(A, FOLDER) writes
    %   a result of assessSpectralPrecision to FOLDER: index.html with the
    %   recommendation, design audit and summary tables, one PNG of
    %   plotSpectralPrecision per condition, one CSV per table,
    %   settings.json and assessment.mat. Use it to hand the precision
    %   evidence to someone without MATLAB.
    %
    %   Inputs:
    %       A      - result of assessSpectralPrecision
    %       FOLDER - new or empty folder; existing files are never replaced
    %
    %   Options:
    %       IncludePlots - export the plots (default true)
    %
    %   Files (CSV tables hold summaries; spectra are in sd-spectra.csv):
    %       design-counts.csv, design-sources.csv - what the layout separates
    %       exclusions.csv       - excluded scans and their reasons
    %       components.csv       - per condition and source: MeanVariance,
    %                              Share, RMS SD and the share of boundary
    %                              channels
    %       precision.csv        - per scope, preparations and scans: RMSSD
    %       sd-spectra.csv       - long table Condition, Source, Axis, SD,
    %                              Lower, Upper of every source spectrum
    %       planning.csv, recommendation.csv, averaging-check.csv,
    %       contrasts.csv        - as in A (contrasts as channel means;
    %                              only with several conditions)
    %       response-*.csv       - the tables of the predicted responses
    %                              (with a Model)
    %       material-components.csv, homogeneity.csv - with ByMaterial
    %
    %   Result:
    %       OutputFolder, HTMLFile (index.html), Figures (PNG file names),
    %       Tables (CSV file names)
    %
    %   Example:
    %       [scan, prep] = ndgrid(1:4, 1:3);
    %       s = RandStream("mt19937ar", Seed=3);
    %       X = 0.05*randn(s, 3, 1)*ones(1, 40);
    %       X = X(prep(:), :) + 0.02*randn(s, 12, 40);
    %       study = table(ones(12, 1), prep(:), VariableNames=["Material" "Preparation"]);
    %       rr = patworks.validation.assessSpectralPrecision(X, study, NumSimulations=0);
    %       report = patworks.validation.writeSpectralPrecisionReport(rr, tempname);
    %       disp(report.HTMLFile)
    %
    %   See also assessSpectralPrecision, plotSpectralPrecision,
    %       writeMethodPerformanceReport
    arguments
        assessment (1,1) struct
        folder (1,1) string
        options.IncludePlots (1,1) logical = true
    end
    required = ["Components","Precision","Planning","Recommendation","Design","Exclusions","Observations", ...
        "AveragingCheck","Contrasts","Response","Axis","Units","Options"];
    if ~all(isfield(assessment,required))
        error('patworks:validation:PrecisionResult','Supply a result of assessSpectralPrecision.');
    end
    try
        report = patworks.validation.internal.writeReportFolder(folder, ...
            @(stage,out)publish(assessment,stage,out,options.IncludePlots));
    catch problem
        if strcmp(problem.identifier,'patworks:validation:ReportFolderNotEmpty')
            error('patworks:validation:OutputExists','Choose a new or empty report folder.');
        end
        rethrow(problem);
    end
end

function r = publish(a,stage,out,includePlots)
    escape = @patworks.validation.internal.escapeHTML;
    css = patworks.validation.internal.reportStyle();
    tables = tablesToWrite(a);
    conditions = unique(a.Components.Condition,'stable');
    o = a.Options;
    html = ["<!doctype html><html lang=""en""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width, initial-scale=1""><title>Spectral precision</title>"; ...
        css; "</head><body>"; ...
        "<h1>Spectral repeatability and reproducibility</h1>"; ...
        "<p>"+height(a.Observations)+" scans used, "+height(a.Exclusions)+" excluded, "+numel(conditions)+ ...
        " condition(s), "+numel(a.Axis)+" spectral channels in "+escape(a.Units)+". Planning scope is "+ ...
        escape(o.Scope)+". Method of moments on pairs of scans of one material; signed estimates can be negative, reported variances are nonnegative. N/E means not estimable.</p>"];
    html(end+1,1) = "<h2>Recommendation</h2>";
    for k = 1:height(a.Recommendation)
        html(end+1,1) = "<p><strong>"+escape(a.Recommendation.Condition(k)+", "+a.Recommendation.Quantity(k))+ ...
            ":</strong> "+escape(a.Recommendation.Decision(k))+"</p>"; %#ok<AGROW>
    end
    for note = reshape(a.Design.Notes,1,[])
        html(end+1,1) = "<p>"+escape(note)+"</p>"; %#ok<AGROW>
    end
    figures = strings(0,1);
    if includePlots
        for k = 1:numel(conditions)
            f = patworks.validation.plotSpectralPrecision(a,Condition=conditions(k),Visible="off");
            closeOnExit = onCleanup(@()delete(f));
            filename = "spectral-precision-"+k+".png";
            exportgraphics(f,fullfile(stage,filename),Resolution=150);
            clear closeOnExit
            figures(end+1,1) = filename; %#ok<AGROW>
            html(end+1,1) = "<figure><img alt=""Spectral precision by source and scans per result"" src="""+ ...
                filename+"""><figcaption>"+escape(conditions(k))+"</figcaption></figure>"; %#ok<AGROW>
        end
    end
    shown = ["Recommendation","Planning","Components","Precision","DesignCounts","DesignSources", ...
        "ResponseComponents","ResponsePrecision","AveragingCheck","ResponseAveragingCheck", ...
        "Contrasts","ResponseContrasts","Homogeneity","Exclusions"];
    for name = shown
        k = find([tables.Name]==name,1);
        if isempty(k) || height(tables(k).Table)==0, continue; end
        html = [html;"<h2>"+tables(k).Title+"</h2>";htmlTable(tables(k).Table,escape)]; %#ok<AGROW>
    end
    html(end+1,1) = "<h2>Evidence and settings</h2><ul>";
    files = strings(0,1);
    for k = 1:numel(tables)
        if width(tables(k).Table)==0, continue; end
        writetable(tables(k).Table,fullfile(stage,tables(k).File));
        files(end+1,1) = tables(k).File; %#ok<AGROW>
        html(end+1,1) = "<li><a href="""+tables(k).File+""">"+escape(tables(k).Title)+"</a></li>"; %#ok<AGROW>
    end
    writelines(jsonencode(o,PrettyPrint=true),fullfile(stage,'settings.json'),Encoding="UTF-8");
    rr = a;
    save(fullfile(stage,'assessment.mat'),'rr');
    html(end+1,1) = "<li><a href=""settings.json"">Settings</a></li><li><a href=""assessment.mat"">Complete MATLAB result</a></li></ul></body></html>";
    writelines(html,fullfile(stage,'index.html'),Encoding="UTF-8");
    r = struct('OutputFolder',out,'HTMLFile',fullfile(out,'index.html'),'Figures',figures,'Tables',files);
end

function list = tablesToWrite(a)
    % Summary tables with one value per cell; spectra in one long table.
    c = a.Components;
    components = table(c.Condition,c.Source,c.Groups,c.Varying,c.Estimable,c.MeanVariance,c.Share, ...
        sqrt(c.MeanVariance),mean(c.Boundary,2),VariableNames=["Condition","Source","Groups","Varying", ...
        "Estimable","MeanVariance","Share","RMSSD","BoundaryShare"]);
    pr = a.Precision;
    precision = pr(:,["Condition","Scope","Preparations","Scans","Estimable","Includes","RMSSD","Reason"]);
    ct = a.Contrasts;
    contrasts = table();
    if height(ct)>0
        contrasts = ct(:,["Baseline","Condition","Source","Materials","UnmatchedMaterials","Estimable", ...
            "MeanSignedDifference","MeanDifference"]);
    end
    response = a.Response;
    list = [entry("Recommendation","recommendation.csv","Recommendation",a.Recommendation), ...
        entry("Planning","planning.csv","Planning grid",a.Planning), ...
        entry("DesignCounts","design-counts.csv","Design counts",a.Design.Counts), ...
        entry("DesignSources","design-sources.csv","Design: sources",a.Design.Sources), ...
        entry("Exclusions","exclusions.csv","Exclusions",a.Exclusions), ...
        entry("Components","components.csv","Spectral components (channel means)",components), ...
        entry("Precision","precision.csv","Spectral precision (RMS over channels)",precision), ...
        entry("Spectra","sd-spectra.csv","SD spectra by source",sdSpectra(a)), ...
        entry("AveragingCheck","averaging-check.csv","Averaging check (spectra)",a.AveragingCheck), ...
        entry("Contrasts","contrasts.csv","Condition contrasts (channel means)",contrasts)];
    if height(response.Components)>0
        list = [list,entry("ResponseComponents","response-components.csv","Response components",response.Components), ...
            entry("ResponsePrecision","response-precision.csv","Response precision",response.Precision), ...
            entry("ResponseAveragingCheck","response-averaging-check.csv","Averaging check (responses)",response.AveragingCheck), ...
            entry("ResponseContrasts","response-contrasts.csv","Response condition contrasts",response.Contrasts)];
    end
    if isfield(a,'ByMaterial') && height(a.ByMaterial.Components)>0
        m = a.ByMaterial.Components;
        material = table(m.Condition,m.Material,m.Source,m.Estimable,m.MeanVariance,m.Share, ...
            sqrt(m.MeanVariance),VariableNames=["Condition","Material","Source","Estimable", ...
            "MeanVariance","Share","RMSSD"]);
        list = [list,entry("MaterialComponents","material-components.csv","Spectral components by material",material), ...
            entry("Homogeneity","homogeneity.csv","Homogeneity across materials",a.ByMaterial.Homogeneity)];
        if height(a.ByMaterial.Response.Components)>0
            list = [list,entry("MaterialResponseComponents","material-response-components.csv", ...
                "Response components by material",a.ByMaterial.Response.Components)];
        end
    end
end

function e = entry(name,file,title,t)
    e = struct('Name',string(name),'File',string(file),'Title',string(title),'Table',t);
end

function t = sdSpectra(a)
    % One row per condition, source and channel.
    c = a.Components;
    p = numel(a.Axis);
    k = height(c);
    t = table(repelem(c.Condition,p,1),repelem(c.Source,p,1),repmat(a.Axis(:),k,1), ...
        reshape(c.SD.',[],1),reshape(c.Lower.',[],1),reshape(c.Upper.',[],1), ...
        VariableNames=["Condition","Source","Axis","SD","Lower","Upper"]);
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
