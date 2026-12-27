function app = methodPerformanceApp(study,varargin)
    %methodPerformanceApp - Open an interactive app to explore a method performance study
    %   APP = patworks.validation.methodPerformanceApp(T) assesses the study
    %   table or file T with assessMethodPerformance and shows the result in
    %   an app: choose the precision scope, scans per result and condition,
    %   change criteria and select Apply; Export report writes the HTML report.
    %   Without T a file dialog asks for a CSV, XLSX or TSV study. Use it to
    %   explore an assessment interactively; call assessMethodPerformance in
    %   scripts.
    %
    %   For PATworks models, use the Method performance view of
    %   patworks.app.Validation, which builds the study from a fitted
    %   model's test rows (same settings and criteria, undoable, same
    %   report); methodPerformanceApp remains supported for study tables
    %   from any method. See docs/APPS.md, "Moving from methodPerformanceApp
    %   to Validation".
    %
    %   APP = methodPerformanceApp(T, Name=Value) passes every option to
    %   assessMethodPerformance (Units, IndependentUnit, BiasLimit, ...).
    %
    %   Options:
    %       Visible - "on" (default) or "off" (create the app hidden)
    %       ...     - any assessMethodPerformance option
    %
    %   Result:
    %       APP.Figure - the app window; APP.Figure.UserData.Assessment holds the
    %                    last valid assessment
    %       APP.Scope, APP.Apply, APP.Settings - controls (for scripted use)
    %
    %   Example:
    %       reference = repelem((10:5:30)', 4);
    %       result = reference + repmat([-0.06; -0.02; 0.02; 0.06], 5, 1);
    %       study = table(reference, result, (1:20)', VariableNames=["Reference" "Result" "ReportID"]);
    %       app = patworks.validation.methodPerformanceApp(study, Units="mg/mL", Visible="off");
    %       disp(app.Figure.UserData.Assessment.Conclusion)
    %       delete(app.Figure)
    %
    %   See also patworks.app.Validation, assessMethodPerformance,
    %       plotMethodPerformance, writeMethodPerformanceReport
    arguments
        study = []
    end
    arguments (Repeating)
        varargin
    end
    if isempty(study) && nargin==0
        [file,folder] = uigetfile({'*.csv;*.xlsx;*.tsv','Study tables'});
        if isequal(file,0), app = []; return; end
        study = fullfile(folder,file);
    end
    if mod(numel(varargin),2)~=0
        error('patworks:validation:Options','Supply Name=Value pairs.');
    end
    visibleOpt = "on";
    keepMask = true(1,numel(varargin));
    for idx = 1:2:numel(varargin)
        if strcmp(string(varargin{idx}),"Visible")
            visibleOpt = string(varargin{idx+1});
            mustBeMember(visibleOpt,["on","off"]);
            keepMask(idx:idx+1) = false;
        end
    end
    args = varargin(keepMask);
    initial = patworks.validation.assessMethodPerformance(study,args{:});
    fig = uifigure('Name','PATworks | Analytical method performance','Visible','off', ...
        'Position',[100 80 1120 730]);
    if isprop(fig,'Theme'), fig.Theme = 'light'; end
    try
        grid = uigridlayout(fig,[4 1]); grid.RowHeight = {55,25,'1x',26};
        controls = uigridlayout(grid,[2 5]); controls.RowHeight = {17,25};
        controls.Padding = [0 0 0 0]; controls.RowSpacing = 2;
        controls.ColumnWidth = {'2x','1x','2x',85,105};
        for colHeading = ["Precision scope","Scans per result","Condition","",""]
            uilabel(controls,'Text',colHeading);
        end
        scope = uidropdown(controls,'Items',{'scan','repeatability','intermediate','reproducibility'}, ...
            'Value',char(initial.Options.Scope));
        scans = uieditfield(controls,'numeric','Limits',[1 Inf], ...
            'RoundFractionalValues','on','Value',initial.Options.ScansPerResult);
        cohort = uidropdown(controls,'Items',cellstr(initial.Agreement.Condition));
        apply = uibutton(controls,'Text','Apply','ButtonPushedFcn',@recalculate);
        uibutton(controls,'Text','Export report','ButtonPushedFcn',@exportReport);
        headline = uilabel(grid,'FontWeight','bold');
        tabs = uitabgroup(grid);
        summaryTab = uitab(tabs,'Title','Performance');
        charts = uigridlayout(summaryTab,[1 2]);
        errors = uiaxes(charts); precision = uiaxes(charts);
        tableTab = uitab(tabs,'Title','Evidence');
        evidence = uigridlayout(tableTab,[2 1]); evidence.RowHeight = {26,'1x'};
        fields = ["TestedLevels","Criteria","Levels","Precision","Agreement","Components","Sensitivity", ...
            "SignalResponse","PrecisionByLevel","LowLevels","SystemSuitability","SystemChecks","Reports","Observations"];
        whichTable = uidropdown(evidence,'Items',cellstr(fields),'Value','Levels','ValueChangedFcn',@refreshTable);
        evidenceTable = uitable(evidence);
        settingsTab = uitab(tabs,'Title','Study settings');
        panel = uigridlayout(settingsTab,[2 1]); panel.RowHeight = {32,'1x'};
        uilabel(panel,'Text','Edit values and select Apply. Leave optional criteria blank to omit them.');
        keys = ["Units","SignalUnits","IndependentUnit","ErrorLimit","ProjectedErrorLimit", ...
            "BiasLimit","PrecisionLimit","LinearityLimit","SlopeLimits","InterceptLimits", ...
            "CheckLimit","VarianceRatio","Confidence","Coverage","NumSimulations","Seed"];
        values = strings(numel(keys),1);
        for k = 1:numel(keys)
            value = initial.Options.(keys(k));
            if isstring(value), values(k) = value;
            elseif all(isfinite(value)), values(k) = strjoin(string(value)," "); end
        end
        settings = uitable(panel,'Data',table(keys',values,VariableNames=["Setting","Value"]), ...
            'ColumnEditable',[false true],'ColumnWidth',{190,'auto'});
        designTab = uitab(tabs,'Title','Study design'); infoGrid = uigridlayout(designTab,[1 1]);
        info = uitextarea(infoGrid,'Editable','off');
        status = uilabel(grid,'Text','');
        fig.UserData = struct('Assessment',initial);
        cohort.ValueChangedFcn = @refresh;
        refresh();
        fig.Visible = visibleOpt;
    catch exception
        delete(fig); rethrow(exception);
    end
    app = struct('Figure',fig,'Scope',scope,'Apply',apply,'Settings',settings);

    function recalculate(~,~)
        try
            o = fig.UserData.Assessment.Options;
            for row = 1:numel(keys)
                key = keys(row); s = strtrim(string(settings.Data.Value(row)));
                if isstring(o.(key))
                    o.(key) = s;
                elseif s==""
                    o.(key) = nan(size(o.(key)));
                else
                    tokens = split(replace(s,","," "));
                    valuesIn = str2double(tokens(strlength(tokens)>0));
                    if any(~isfinite(valuesIn)), error('patworks:validation:Setting','Invalid numeric setting %s.',key); end
                    o.(key) = valuesIn(:)';
                end
            end
            o.Scope = string(scope.Value); o.ScansPerResult = scans.Value;
            nextArgs = namedargs2cell(o);
            updated = patworks.validation.assessMethodPerformance(study,nextArgs{:});
            fig.UserData.Assessment = updated;
            refresh();
        catch problem
            status.Text = "Settings not applied. "+string(problem.message);
        end
    end
    function refresh(varargin)
        a = fig.UserData.Assessment;
        patworks.validation.internal.drawPerformance(a,string(cohort.Value),errors,precision);
        patworks.app.internal.AppTheme.plotInPixels([errors precision]);
        headline.Text = "Method assessment | "+a.Conclusion;
        info.Value = ["Observations: "+a.Design.Rows+"     Reportable units: "+a.Design.Reports; ...
            "Missing results: "+a.Design.MissingResults+"     Missing references: "+a.Design.MissingReferences; ...
            "Factors: "+strjoin(a.Design.Factors,", ");a.Design.Notes];
        status.Text = "Error is result minus reference ("+a.Options.Units+"). N/E indicates insufficient evidence.";
        refreshTable();
    end
    function refreshTable(varargin)
        a = fig.UserData.Assessment; t = a.(whichTable.Value);
        evidenceTable.Data = t(t.Condition==string(cohort.Value),:);
    end
    function exportReport(~,~)
        parent = uigetdir(pwd,'Choose the parent folder for a new method report');
        if isequal(parent,0), return; end
        dest = fullfile(parent,"method-performance-"+string(datetime('now','Format','yyyyMMdd-HHmmss-SSS')));
        try
            saved = patworks.validation.writeMethodPerformanceReport(fig.UserData.Assessment,dest);
            status.Text = "Saved "+saved.HTMLFile;
        catch problem
            status.Text = string(problem.message);
        end
    end
end
