function [info,html] = validationDiagnostics(cv,options,labels,splits,truth,predicted,testRows,fold,stage)
    %validationDiagnostics - Render diagnostics from already held-out values
    info = [];
    html = strings(0,1);
    requested = ~isempty(options.SpecimenIDs) || ~isempty(options.ResponseNames) ...
        || ~isempty(options.Conditions) || ~isempty(options.Batches);
    if ~requested && ~options.IncludePlots, return; end
    if ~isempty(options.Conditions) && isempty(options.SpecimenIDs)
        error('patworks:validation:ValidationSpecimens','Conditions require SpecimenIDs.');
    end
    info = struct('SplitFigure',"",'ResidualFigures',strings(0,1),'Scope',"", ...
        'ScanStatistics',"",'BatchStatistics',"",'SpecimenMeans',"",'SpecimenStatistics',"",'Repeatability',"");
    if options.IncludePlots
        info.SplitFigure = "cv-splits.png";
        groups = options.Groups;
        if ismember('Group',labels.Properties.VariableNames), groups = labels.Group; end
        fig = patworks.plotting.plotCVSplits(splits,height(labels), ...
            Groups=groups,SampleIDs=options.SampleIDs,Visible="off");
        saveFigure(fig,fullfile(stage,info.SplitFigure));
        html = ["<h2>Validation splits</h2>";figureTag(info.SplitFigure,"Validation split membership and sample coverage")];
    end
    % Numeric class codes can look like continuous values. Only a named
    % regression metric or explicit regression metadata selects this path.
    scoring = "";
    if isfield(cv,'Scoring') && (ischar(cv.Scoring) || (isstring(cv.Scoring) && isscalar(cv.Scoring)))
        scoring = erase(lower(string(cv.Scoring)), "-");
    end
    namedRegression = false;
    if strlength(scoring) > 0
        try
            namedRegression = patworks.metrics.definition(scoring).Task == "regression";
        catch
            % A custom or unknown scorer name selects nothing.
        end
    end
    if ~(requested || namedRegression), return; end
    if ~isnumeric(truth) || ~isnumeric(predicted) || any(scoring==["accuracy","balancedaccuracy","mcc"])
        error('patworks:validation:RegressionDiagnostics', ...
            'Specimen statistics require numeric regression observations and predictions.');
    end

    names = options.ResponseNames;
    specimens = labelsForRows(labels,'SpecimenID',testRows);
    if isempty(names), names = "Response "+(1:size(truth,2))'; end
    perFold = numel(unique(testRows))~=numel(testRows);
    if ~isempty(specimens)
        % A reference belongs to the physical specimen across folds.
        [ids,~,specimen] = unique(specimens,'stable');
        members = accumarray(specimen,(1:numel(testRows))',[],@(rows){rows});
        for i = 1:numel(ids)
            rows = members{i};
            patworks.metrics.internal.specimenReference(truth(rows,:),string(ids(i)),string(names));
            perFold = perFold || any(fold(rows)~=fold(rows(1)));
        end
        allSpecimens = labels.SpecimenID;
        overlap = arrayfun(@(s)~isempty(intersect(allSpecimens(s.TrainIndices), ...
            allSpecimens(s.TestIndices))),splits);
        info.FoldsWithSharedSpecimens = nnz(overlap);
    end
    cohorts = repmat("Held-out scans",numel(fold),1);
    info.Scope = "pooled distinct held-out scans";
    note = "Each tested physical scan contributes once.";
    if perFold
        cohorts = "Fold "+fold;
        info.Scope = "per fold";
        note = "Statistics are calculated separately for each fitted fold. Repeated test appearances are kept apart.";
    end
    stats = patworks.metrics.regressionStatistics(truth,predicted, ...
        Cohorts=cohorts,ScanIDs=testRows,SpecimenIDs=specimens,ResponseNames=names, ...
        Conditions=labelsForRows(labels,'Condition',testRows),Batches=labelsForRows(labels,'Batch',testRows));
    html = [html;"<h2>Regression diagnostics</h2>"; ...
        "<p>"+note+" Descriptive statistics use equal scan or specimen weights. The recorded CV score retains its original weights.</p>"];
    if ~isempty(specimens) && info.FoldsWithSharedSpecimens>0
        html(end+1,1) = "<p>"+info.FoldsWithSharedSpecimens+" folds contain scans of the same specimen in training and test.</p>";
    end
    [info.ScanStatistics,section] = tableSection(stats.Summary,stage,"scan-statistics.csv", ...
        "Scan-level error",["Cohort","Response","N","RMSE","Bias","SEP","Syx","Slope","Intercept"]);
    html = [html;section];
    if ~isempty(stats.ByBatch)
        [info.BatchStatistics,section] = tableSection(stats.ByBatch,stage,"batch-statistics.csv", ...
            "Scan-level error by batch",["Cohort","Batch","Response","N","RMSE","Bias","SEP","Syx","Slope"]);
        html = [html;section];
    end
    unit = "scan";
    if ~isempty(specimens)
        info.SpecimenMeans = "specimen-means.csv";
        writetable(stats.SpecimenMeans,fullfile(stage,info.SpecimenMeans),'Encoding','UTF-8','QuoteStrings','all');
        [info.SpecimenStatistics,section] = tableSection(stats.SpecimenSummary,stage,"specimen-statistics.csv", ...
            "Equally weighted specimen means",["Cohort","Response","N","RMSE","Bias","SEP","Syx","Slope","Intercept"]);
        html = [html;section;"<p><a href=""specimen-means.csv"">Individual specimen means and scan counts</a></p>"];
        [info.Repeatability,section] = tableSection(stats.Repeatability,stage,"repeatability.csv", ...
            "Within-specimen prediction repeatability",["Cohort","Condition","Response","ValidScans","DegreesOfFreedom","PooledSD"]);
        html = [html;section];
        unit = "specimen";
    end
    if options.IncludePlots
        % All fold-specific points stay visible, even for large LOO designs.
        % CSV tables retain the original fold assignment for each point.
        if perFold
            stats.Cohorts(:) = "All held-out folds";
            if ~isempty(specimens), stats.SpecimenMeans.Cohort(:) = "All held-out folds"; end
        end
        info.ResidualFigures = strings(numel(stats.ResponseNames),1);
        captions = strings(size(info.ResidualFigures));
        for j = 1:numel(stats.ResponseNames)
            file = "residuals-"+j+".png";
            fig = patworks.plotting.plotRegressionResiduals(stats,Unit=unit,Response=j,Visible="off");
            saveFigure(fig,fullfile(stage,file));
            info.ResidualFigures(j) = file;
            captions(j) = figureTag(file,unit+" residuals for "+stats.ResponseNames(j));
        end
        html = [html;captions];
    end
end

function values = labelsForRows(labels,field,rows)
    values = [];
    if ismember(field,labels.Properties.VariableNames), values=labels.(field)(rows); end
end

function saveFigure(fig,file)
    cleanup = onCleanup(@()delete(fig));
    exportgraphics(fig,file,Resolution=135);
end

function tag = figureTag(file,caption)
    caption = patworks.validation.internal.escapeHTML(caption);
    tag = "<figure><img src="""+file+""" alt="""+caption+"""></figure>";
end

function [file,html] = tableSection(t,stage,file,heading,columns)
    % The CSV header names the RPD denominator (writetable drops descriptions).
    writetable(patworks.internal.csvReadyTable(t),fullfile(stage,file),'Encoding','UTF-8','QuoteStrings','all');
    html = ["<h3>"+heading+"</h3>"; ...
        "<table><thead><tr><th>"+join(columns,"</th><th>")+"</th></tr></thead><tbody>"];
    n = min(height(t),12);
    cells = strings(n,numel(columns));
    for i = 1:numel(columns)
        values = t.(columns(i))(1:n);
        if isnumeric(values)
            cells(:,i) = compose("%.6g",values);
        else
            cells(:,i) = patworks.validation.internal.escapeHTML(values);
        end
    end
    html = [html;"<tr><td>"+join(cells,"</td><td>",2)+"</td></tr>";"</tbody></table>"; ...
        "<p>Showing "+n+" of "+height(t)+" rows. <a href="""+file+""">All rows and statistics (CSV)</a></p>"];
end
