function report = writeValidationReport(completed,options)
    %writeValidationReport - Export a cross-validation run as an HTML report with CSV tables
    %   R = patworks.validation.writeValidationReport(CV, OutputFolder=F) writes
    %   a completed crossValidate or nestedValidate result to a new or empty
    %   folder: validation.html and validation.json with the scores and
    %   settings, samples.csv (every original row with its test count),
    %   predictions.csv (one row per held-out prediction), fold-scores.csv and
    %   membership.csv (which rows trained and tested in each fold). For a
    %   search result (gridSearch, plsPathSearch, ...) it exports the winner's
    %   BestCV and settings. Nothing is refitted. Use it to archive or hand
    %   over validation evidence; see docs/VALIDATION_REPORTS.md.
    %
    %   Options:
    %       OutputFolder  - new or empty folder (required); never overwritten
    %       Title         - report title (default "Cross-validation evidence")
    %       Observed      - responses of every original row; needed for older
    %                       results without PooledTruth
    %       SampleIDs     - identifier of each original row
    %       Groups        - group of each original row
    %       SpecimenIDs   - physical specimen of each row; adds specimen diagnostics
    %       Conditions, Batches - acquisition condition and batch of each row
    %       ResponseNames - response names for the regression diagnostics
    %       IncludePlots  - add the split map and residual plots (default false)
    %       Splits        - the splits, for older results that did not keep them
    %
    %   Result:
    %       OutputFolder, HTMLFile, SummaryFile, SamplesFile, PredictionsFile,
    %       FoldScoresFile, MembershipFile, InnerMembershipFile (nested only),
    %       Diagnostics (file names of the regression diagnostics, when made)
    %
    %   Notes:
    %       With repeated or nested designs every test appearance is its own
    %       row; rows that were never tested are still listed in samples.csv.
    %       Repeated specimens scored in different folds get per-fold tables.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       pls = patworks.regression.PLS(NumComponents=4);
    %       cv = patworks.modelSelection.crossValidate(pls, cal.X, cal.Y, Splits=s, Scoring="rmse", NJobs=1);
    %       report = patworks.validation.writeValidationReport(cv, OutputFolder=tempname);
    %       disp(report.HTMLFile)
    %
    %   See also writeModelReport, writePairedModelReport,
    %       patworks.modelSelection.crossValidate, patworks.modelSelection.nestedValidate
    arguments
        completed (1,1) struct
        options.OutputFolder (1,1) string = ""
        options.Observed = []
        options.Groups = []
        options.SampleIDs = []
        options.SpecimenIDs = []
        options.Conditions = []
        options.Batches = []
        options.ResponseNames = []
        options.IncludePlots (1,1) logical = false
        options.Splits = []
        options.Title (1,1) string = "Cross-validation evidence"
    end
    report = patworks.validation.internal.writeReportFolder(options.OutputFolder, ...
        @(stage,output)exportRun(completed,options,stage,output));
end

function report = exportRun(run,o,stage,output)
    cv = run;
    kind = "cross-validation";
    selections = {};
    if isfield(run,'BestCV') && ~isfield(run,'FoldScores')
        cv = run.BestCV;
        kind = "selected search candidate";
        selections = {selectedSettings(run,0)};
    elseif isfield(run,'OuterSplits')
        kind = "nested outer validation";
    end
    if ~isstruct(cv) || ~isscalar(cv) || ~all(isfield(cv,{'FoldScores','MeanScore'}))
        error('patworks:validation:ValidationEvidence','Supply a completed CV, nested validation or search with BestCV.');
    end
    validateattributes(cv.FoldScores,{'numeric'},{'real','nonempty','vector'});
    validateattributes(cv.MeanScore,{'numeric'},{'real','scalar'});
    if ~isempty(fieldOr(cv,'PooledScore',[]))
        validateattributes(cv.PooledScore,{'numeric'},{'real','scalar'});
    end
    n = sampleCount(cv,o);
    [splits,coverage] = exactSplits(cv,o.Splits,n);
    folds = numel(splits);
    if numel(cv.FoldScores)~=folds || (isfield(cv,'TestCounts') && ~isequal(coverage,double(cv.TestCounts(:))))
        error('patworks:validation:ValidationAlignment','Fold scores or coverage disagree with retained splits.');
    end
    labels = rowIdentities(cv,o,n);
    trainCount = accumarray(vertcat(splits.TrainIndices),1,[n 1]);
    samples = labels;
    samples.TrainAppearances = trainCount;
    samples.TestAppearances = coverage;
    samples.WasTested = coverage>0;
    testRows = vertcat(splits.TestIndices);
    testCount = arrayfun(@(s)numel(s.TestIndices),splits).';
    fold = reshape(repelem((1:folds)',testCount),[],1);
    observed = o.Observed;
    if ~isempty(observed)
        observed = responseRows(observed,n);
        samples = appendResponses(samples,observed,'Observed');
    end
    [truth,predicted] = appearanceData(cv,splits,testRows,observed,n);
    appearances = addvars(labels(testRows,:),fold,'Before',1,'NewVariableNames','Fold');
    appearances = appendResponses(appearances,truth,'Observed');
    appearances = appendResponses(appearances,predicted,'Predicted');
    weights = fieldOr(cv,'PooledWeights',[]);
    if ~isempty(weights)
        validateattributes(weights,{'numeric'},{'real','nonnegative','finite','vector','numel',numel(testRows)});
        appearances.Weight = weights(:);
    end
    foldScores = table((1:folds)',arrayfun(@(s)numel(s.TrainIndices),splits).', ...
        testCount,cv.FoldScores(:),'VariableNames',{'Fold','TrainingRows','TestRows','Score'});
    foldValues = fieldOr(cv,'FoldValues',[]);
    if ~isempty(foldValues), foldScores.FoldValue=foldValues(:); end
    if isfield(splits,'Repeat'), foldScores.Repeat=reshape([splits.Repeat],[],1); end
    if isfield(splits,'Fold'), foldScores.FoldInRepeat=reshape([splits.Fold],[],1); end
    writeRows(samples,stage,'samples.csv');
    writeRows(appearances,stage,'predictions.csv');
    writeRows(foldScores,stage,'fold-scores.csv');
    writeMemberships(splits,labels,fullfile(stage,'membership.csv'),0);
    innerFile = "";
    if kind=="nested outer validation"
        innerFile = "inner-membership.csv";
        selections = cell(folds,1);
        if ~isfield(cv,'Searches') || numel(cv.Searches)~=folds
            error('patworks:validation:ValidationEvidence','Each outer fold must retain its search result.');
        end
        for i=1:folds
            original = nestedSplits(cv,splits(i).TrainIndices,i,n);
            writeMemberships(original,labels,fullfile(stage,innerFile),i);
            selections{i} = selectedSettings(cv.Searches{i},i);
        end
    end
    [diagnostics,diagnosticHTML] = patworks.validation.internal.validationDiagnostics( ...
        cv,o,labels,splits,truth,predicted,testRows,fold,stage);
    summary = struct('Title',o.Title,'Type',kind,'ModelRefitted',false, ...
        'Samples',n,'Folds',folds,'TestAppearances',numel(testRows), ...
        'NeverTested',nnz(coverage==0),'RepeatedTestRows',nnz(coverage>1), ...
        'Scoring',settingValue(fieldOr(cv,'Scoring',[])), ...
        'Aggregation',fieldOr(cv,'Aggregation',"mean-fold"), ...
        'MeanFoldScore',cv.MeanScore,'PooledScore',fieldOr(cv,'PooledScore',[]), ...
        'SelectedScore',fieldOr(cv,'Score',cv.MeanScore),'HasPooledWeights',~isempty(weights), ...
        'SelectedSettings',{selections},'InnerMembershipFile',innerFile);
    if ~isempty(diagnostics), summary.Diagnostics = diagnostics; end
    writelines(string(jsonencode(summary,PrettyPrint=true)),fullfile(stage,'validation.json'),Encoding='UTF-8');
    writelines(htmlSummary(summary,diagnosticHTML),fullfile(stage,'validation.html'),Encoding='UTF-8');
    report = struct('OutputFolder',output,'HTMLFile',fullfile(output,'validation.html'), ...
        'SummaryFile',fullfile(output,'validation.json'),'SamplesFile',fullfile(output,'samples.csv'), ...
        'PredictionsFile',fullfile(output,'predictions.csv'),'FoldScoresFile',fullfile(output,'fold-scores.csv'), ...
        'MembershipFile',fullfile(output,'membership.csv'),'InnerMembershipFile',"");
    if innerFile~="", report.InnerMembershipFile=fullfile(output,innerFile); end
    if ~isempty(diagnostics), report.Diagnostics = diagnostics; end
end

function n = sampleCount(cv,o)
    if isfield(cv,'TestCounts') && ~isempty(cv.TestCounts)
        n = numel(cv.TestCounts);
    elseif isfield(cv,'FoldIDs') && ~isempty(cv.FoldIDs)
        n = numel(cv.FoldIDs);
    elseif isfield(cv,'OutOfFoldPredictions') && ~isempty(cv.OutOfFoldPredictions)
        n = size(cv.OutOfFoldPredictions,1);
    elseif ~isempty(o.Observed)
        n = size(o.Observed,1);
        if isrow(o.Observed), n = numel(o.Observed); end
    elseif ~isempty(o.SampleIDs)
        n = numel(o.SampleIDs);
    else
        error('patworks:validation:ValidationEvidence','Supply Observed or SampleIDs to establish all original rows.');
    end
end

function [splits,coverage] = exactSplits(cv,supplied,n)
    if isfield(cv,'OuterSplits')
        splits = cv.OuterSplits;
    elseif isfield(cv,'Splits') && ~isempty(cv.Splits)
        splits = cv.Splits;
    else
        splits = patworks.modelSelection.internal.legacyValidationSplits(cv,n);
        if isempty(splits), splits=supplied; end
    end
    if isempty(splits)
        error('patworks:validation:ValidationEvidence','Exact training membership is unavailable. Supply the original Splits.');
    end
    [splits,coverage] = patworks.modelSelection.internal.validateSplits(splits,n);
    if ~isempty(supplied)
        reference = patworks.modelSelection.internal.validateSplits(supplied,n);
        if ~sameMembership(reference,splits)
            error('patworks:validation:ValidationAlignment','Supplied splits disagree with the retained validation design.');
        end
    end
    if isfield(cv,'TestIndices') && ~isempty(cv.TestIndices) && ...
            ~isequal(reshape(cv.TestIndices,1,[]),{splits.TestIndices})
        error('patworks:validation:ValidationAlignment','Test-row order disagrees with the retained predictions.');
    end
end

function labels = rowIdentities(cv,o,n)
    labels = table((1:n)','VariableNames',{'OriginalRow'});
    if ~isempty(o.SampleIDs), labels.SampleID=identityColumn(o.SampleIDs,n); end
    groups = fieldOr(cv,'Groups',[]);
    if ~isempty(o.Groups)
        supplied = identityColumn(o.Groups,n);
        if ~isempty(groups) && ~isequal(string(groups(:)),string(supplied))
            error('patworks:validation:ValidationAlignment','Supplied groups disagree with the retained group IDs.');
        end
        groups = supplied;
    end
    if ~isempty(groups), labels.Group=identityColumn(groups,n); end
    if ~isempty(o.SpecimenIDs), labels.SpecimenID=identityColumn(o.SpecimenIDs,n); end
    if ~isempty(o.Conditions), labels.Condition=identityColumn(o.Conditions,n); end
    if ~isempty(o.Batches), labels.Batch=identityColumn(o.Batches,n); end
end

function x = identityColumn(x,n)
    if ~isvector(x) || numel(x)~=n || ~(isnumeric(x) || islogical(x) || isstring(x) || iscategorical(x) || iscellstr(x))
        error('patworks:validation:ValidationAlignment','Supply one numeric or text identifier per original row.');
    end
    x=x(:);
    if (isnumeric(x) && (~isreal(x) || any(~isfinite(x)))) || ...
            ((isstring(x) || iscellstr(x) || iscategorical(x)) && ...
            any(ismissing(string(x)) | strlength(strtrim(string(x)))==0))
        error('patworks:validation:ValidationAlignment','Identifiers must have nonmissing finite or text values.');
    end
end

function [truth,predicted] = appearanceData(cv,splits,rows,observed,n)
    saved = fieldOr(cv,'PooledSampleIndices',[]);
    if ~isempty(saved) && ~isequal(rows,double(saved(:)))
        error('patworks:validation:ValidationAlignment','Saved pooled row order disagrees with split membership.');
    end
    parts = fieldOr(cv,'SplitPredictions',{});
    pooled = fieldOr(cv,'PooledPredictions',[]);
    if ~isempty(parts)
        if ~iscell(parts) || numel(parts)~=numel(splits)
            error('patworks:validation:ValidationAlignment','Supply a prediction matrix for each fold.');
        end
        for i=1:numel(parts)
            parts{i}=responseRows(parts{i},numel(splits(i).TestIndices));
        end
        predicted = vertcat(parts{:});
        if ~isempty(pooled) && ~isequaln(predicted,pooled)
            error('patworks:validation:ValidationAlignment','Split and pooled predictions disagree.');
        end
    elseif ~isempty(pooled) && ~isempty(saved)
        predicted = responseRows(pooled,numel(rows));
    elseif ~isempty(fieldOr(cv,'OutOfFoldPredictions',[])) && ...
            numel(rows)==n && numel(unique(rows))==n
        ordered = responseRows(cv.OutOfFoldPredictions,n);
        predicted = ordered(rows,:);
    else
        error('patworks:validation:ValidationEvidence','Held-out predictions cannot be aligned to their test appearances.');
    end
    truth = fieldOr(cv,'PooledTruth',[]);
    if ~isempty(observed)
        supplied = observed(rows,:);
        if ~isempty(truth) && ~sameObserved(truth,supplied)
            error('patworks:validation:ValidationAlignment','Supplied observations disagree with retained held-out truth.');
        end
        truth = supplied;
    elseif isempty(truth)
        error('patworks:validation:ValidationEvidence','This run did not save held-out truth. Supply Observed.');
    end
    truth = responseRows(truth,numel(rows));
    if size(truth,2)~=size(predicted,2)
        error('patworks:validation:ValidationAlignment','Truth and predictions must have the same response columns.');
    end
end

function x = responseRows(x,n)
    if n>1 && isvector(x) && numel(x)==n, x=x(:); end
    if ~ismatrix(x) || isempty(x) || size(x,1)~=n || ...
            ~(isnumeric(x) || islogical(x) || isstring(x) || iscategorical(x) || iscellstr(x))
        error('patworks:validation:ValidationAlignment','Response rows must align with the validation design.');
    end
end

function yes = sameObserved(a,b)
    if (isnumeric(a) || islogical(a)) && (isnumeric(b) || islogical(b))
        yes=isequaln(double(a),double(b));
    elseif (isstring(a) || iscellstr(a) || iscategorical(a)) && ...
            (isstring(b) || iscellstr(b) || iscategorical(b))
        yes=isequaln(string(a),string(b));
    else
        yes=false;
    end
end

function tab = appendResponses(tab,values,prefix)
    for i=1:size(values,2), tab.(sprintf('%s%d',prefix,i))=values(:,i); end
end

function writeMemberships(splits,labels,file,outerFold)
    % Leave-one-out evidence has quadratic size on disk. Keep only a
    % single fold's expanded identifiers in memory while writing it.
    for i=1:numel(splits)
        tr=splits(i).TrainIndices; te=splits(i).TestIndices;
        gap=zeros(0,1);
        if isfield(splits,'GapIndices'), gap=splits(i).GapIndices(:); end
        rows=[tr;te;gap];
        records=addvars(labels(rows,:),repmat(i,numel(rows),1), ...
            [repmat("train",numel(tr),1);repmat("test",numel(te),1);repmat("gap",numel(gap),1)], ...
            [(1:numel(tr))';(1:numel(te))';(1:numel(gap))'],'Before',1,'NewVariableNames',{'Fold','Role','Position'});
        if outerFold>0
            records=addvars(records,repmat(outerFold,height(records),1), ...
                'Before',1,'NewVariableNames','OuterFold');
        end
        if i==1 && outerFold<=1
            writetable(records,file,'Encoding','UTF-8','QuoteStrings','all');
        else
            writetable(records,file,'WriteMode','append','WriteVariableNames',false, ...
                'Encoding','UTF-8','QuoteStrings','all');
        end
    end
end

function original = nestedSplits(cv,training,i,n)
    original = [];
    if isfield(cv,'InnerSplitsOriginal') && numel(cv.InnerSplitsOriginal)>=i
        original = cv.InnerSplitsOriginal{i};
    end
    if isfield(cv,'InnerSplitsLocal') && numel(cv.InnerSplitsLocal)>=i && ~isempty(cv.InnerSplitsLocal{i})
        local = patworks.modelSelection.internal.validateSplits(cv.InnerSplitsLocal{i},numel(training));
        mapped = local;
        for j=1:numel(local)
            mapped(j).TrainIndices=training(local(j).TrainIndices);
            mapped(j).TestIndices=training(local(j).TestIndices);
            if isfield(local,'GapIndices'), mapped(j).GapIndices=training(local(j).GapIndices); end
        end
        if isempty(original), original=mapped;
        elseif ~sameMembership(mapped,original)
            error('patworks:validation:ValidationAlignment','Local and original inner split maps disagree.');
        end
    end
    if isempty(original)
        error('patworks:validation:ValidationEvidence','The nested run did not retain its inner split membership.');
    end
    original = patworks.modelSelection.internal.validateSplits(original,n);
    rows = [vertcat(original.TrainIndices);vertcat(original.TestIndices)];
    if isfield(original,'GapIndices'), rows=[rows;vertcat(original.GapIndices)]; end
    if ~all(ismember(rows,training))
        error('patworks:validation:ValidationAlignment','An inner split includes rows outside its outer training set.');
    end
end

function yes = sameMembership(a,b)
    yes = isequal({a.TrainIndices},{b.TrainIndices}) && isequal({a.TestIndices},{b.TestIndices}) ...
        && isfield(a,'GapIndices')==isfield(b,'GapIndices');
    if yes && isfield(a,'GapIndices'), yes=isequal({a.GapIndices},{b.GapIndices}); end
end

function selected = selectedSettings(search,outerFold)
    selected = struct('OuterFold',outerFold,'Parameters',struct());
    fields = fieldnames(search);
    wanted = (startsWith(fields,'Best') & ~ismember(fields,{'BestEstimator','BestCV'})) | ...
        startsWith(fields,'Selected') | ismember(fields,{'SupportMask','Direction','Aggregation','Scoring','Strategy', ...
        'OptimalIndex','OptimalNumComponents','OptimalScore','ScoreTolerance','AtUpperComponentLimit','OptimalAtUpperComponentLimit'});
    for index=find(wanted).'
        name=fields{index};
        selected.Parameters.(name)=settingValue(search.(name));
    end
    if isfield(search,'BestEstimator'), selected.EstimatorClass=string(class(search.BestEstimator)); end
end

function value = settingValue(value)
    if isa(value,'function_handle')
        value=struct('Function',string(func2str(value)));
    elseif isstruct(value)
        fields=fieldnames(value);
        for index=1:numel(value)
            for i=1:numel(fields)
                value(index).(fields{i})=settingValue(value(index).(fields{i}));
            end
        end
    elseif iscell(value)
        value=cellfun(@settingValue,value,'UniformOutput',false);
    elseif istable(value)
        value=settingValue(table2struct(value));
    elseif isobject(value) && ~isstring(value) && ~iscategorical(value)
        className=string(class(value));
        if isscalar(value) && startsWith(className,"patworks.") && ~isa(value,'handle') && ...
                isprop(value,'IsFitted') && isequal(value.IsFitted,false)
            % A search candidate may hold an unfitted preprocessing object
            % directly. Preserve its configured values, including nested
            % templates. Avoid dependent getters and fitted-model factors.
            meta=metaclass(value);
            configured=struct();
            for property=reshape(meta.PropertyList,1,[])
                if ~property.Dependent && ~property.Constant && ~property.Hidden && ...
                        isequal(property.GetAccess,'public')
                    setting=value.(property.Name);
                    if ~isempty(setting), configured.(property.Name)=settingValue(setting); end
                end
            end
            value=struct('Class',className,'TemplateState',configured);
        else
            value=struct('Class',className,'Serialization',"class name only");
        end
    end
end

function label = scoreLabel(scoring)
    % Name the metric beside the scores; RPD always states its denominator.
    label = "custom";
    if ~(ischar(scoring) || (isstring(scoring) && isscalar(scoring)))
        return
    end
    try
        name = patworks.metrics.definition(scoring).Name;
    catch
        label = patworks.validation.internal.escapeHTML(string(scoring));
        return
    end
    label = "<strong>"+name+"</strong>";
    if name=="rpd"
        label = "<strong>RPDCV (SD/RMSE)</strong>";
    elseif name=="rpdsep"
        label = "<strong>RPDCV (SD/SEP)</strong>";
    end
end

function html = htmlSummary(s,diagnostics)
    reportTitle = patworks.validation.internal.escapeHTML(s.Title);
    css = patworks.validation.internal.reportStyle();
    meanScore = string(s.MeanFoldScore);
    pooled = "unavailable";
    if ~isempty(s.PooledScore), pooled=string(s.PooledScore); end
    html = ["<!doctype html><html lang=""en""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width, initial-scale=1""><title>"+reportTitle+"</title>";
        css; "</head>";
        "<body><h1>"+reportTitle+"</h1><p>"+s.Type+". "+s.Folds+" folds, "+s.Samples+" original observations and "+s.TestAppearances+" held-out appearances.</p>";
        "<p>Scoring rule "+scoreLabel(s.Scoring)+". Mean fold score <strong>"+meanScore+"</strong>. Score on pooled test appearances <strong>"+pooled+"</strong>.</p>";
        "<p>"+s.NeverTested+" rows were never tested. "+s.RepeatedTestRows+" rows were tested more than once.</p>";
        "<ul><li><a href=""predictions.csv"">Held-out predictions and observed values</a></li>";
        "<li><a href=""samples.csv"">All rows and coverage counts</a></li>";
        "<li><a href=""membership.csv"">Ordered training and test membership</a></li>";
        "<li><a href=""fold-scores.csv"">Fold scores</a></li>";
        "<li><a href=""validation.json"">Scoring rule, aggregation and selected settings</a></li>"];
    if s.InnerMembershipFile~=""
        html(end+1)="<li><a href=""inner-membership.csv"">Inner folds in original row coordinates</a></li>";
    end
    html = [html(:);"</ul>";diagnostics(:);"</body></html>"];
end

function value = fieldOr(source,name,otherwiseValue)
    if isfield(source,name), value=source.(name); else, value=otherwiseValue; end
end

function writeRows(t,folder,file)
    writetable(t,fullfile(folder,file),'Encoding','UTF-8','QuoteStrings','all');
end
