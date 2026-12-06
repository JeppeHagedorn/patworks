function r = replayReferenceRun(intensity,scans,library,initial,assays,options)
    %replayReferenceRun - Replay what a reference-scan calibration predicted during a run
    %   R = patworks.monitoring.replayReferenceRun(X, SCANS, S, INITIAL, ASSAYS)
    %   converts each scan of one run to differential absorbance against a
    %   reference scan, fits the library spectra S to it (CLS) and turns the
    %   component scores into predictions per analyte. Offline assays update
    %   the calibration only from the first scan after both their sample was
    %   taken and their result was available, so the replay shows what could
    %   have been predicted at each moment. Use it to audit or reconstruct a
    %   run; use traceRunPrediction to explain one of its predictions.
    %
    %   Inputs:
    %       X       - scans-by-channels intensity spectra (one row per SCANS row)
    %       SCANS   - table with unique ScanID and strictly increasing ScanTime
    %                 (numbers, durations or datetimes)
    %       S       - library: one row per component, in differential absorbance
    %       INITIAL - table, one row per analyte: Analyte, Component (row of
    %                 S), Slope, Intercept; prediction = Slope*score + Intercept
    %       ASSAYS  - table: AssayID, Analyte, SampleTime, AvailableTime, Value,
    %                 Role ("calibration" or "evaluation"); optional
    %                 AnchorScanID; use table() for none
    %
    %   Options:
    %       ReferenceScanID   - scan used as reference ([] = the first scan;
    %                           earlier scans are "awaiting reference")
    %       MinAssays         - calibration assays needed before the slope and
    %                           intercept are refitted, at least 2 (4)
    %       PredictionWindow  - odd number of scans; above 1, the prediction is
    %                           the end point of a line through the trailing raw
    %                           predictions, after the first refit (1)
    %       LibraryVariables  - input column of each library column ([] = all)
    %       ScanAxis, LibraryAxis - physical axes, checked to agree (give both
    %                           or neither; [] = channel indices only)
    %       SpectralMethod    - "direct" (default) or "centered-gradient"
    %                           (centred, optionally smoothed derivative)
    %       SpectralWindow    - LOESS window in channels for
    %                           "centered-gradient" (1 = no smoothing)
    %
    %   Result (struct):
    %       Predictions  - one row per scan and analyte: ScanID, ScanTime,
    %                      Version, ComponentScore, RawPrediction, Prediction,
    %                      Status, ...
    %       Calibrations - one row per calibration version with Slope,
    %                      Intercept, FirstScanRow and the AssayIDs used
    %       Updates      - each assay event and whether it changed the version
    %       Assays       - ASSAYS with the matched scan and eligibility Status
    %       Scans, Reference, ReferenceIntensity, ComponentScores, Grid,
    %       LibraryModel, Initial, MinAssays, EndpointWeights
    %
    %   Notes:
    %       Assays are matched to the last scan at or before SampleTime. A result
    %       available exactly at a scan time first affects the next scan.
    %       Evaluation assays never update the calibration. See the timing rules
    %       in docs/MONITORING.md (reference runs).
    %
    %   Example:
    %       x = linspace(0, 1, 30); S = exp(-((x - 0.5)/0.1).^2);
    %       t = (0:0.5:10).'; conc = 1 + 0.1*t;
    %       X = 10.^(-conc*S);
    %       scans = table("scan-" + (1:21).', t, VariableNames=["ScanID" "ScanTime"]);
    %       initial = table("A", 1, 1, 0, VariableNames=["Analyte" "Component" "Slope" "Intercept"]);
    %       assays = table("a" + (1:4).', repmat("A", 4, 1), (1:4).', (2:5).', 1.05*(1 + 0.1*(1:4).'), repmat("calibration", 4, 1), VariableNames=["AssayID" "Analyte" "SampleTime" "AvailableTime" "Value" "Role"]);
    %       R = patworks.monitoring.replayReferenceRun(X, scans, S, initial, assays);
    %       disp(R.Calibrations(:, ["Version" "FirstScanTime" "Slope" "Intercept"]))
    %
    %   See also patworks.monitoring.traceRunPrediction, patworks.regression.CLS,
    %   patworks.monitoring.ResidualControlChart
    arguments
        intensity {mustBeNumeric,mustBeReal,mustBeNonempty}
        scans table
        library
        initial table
        assays table
        options.ReferenceScanID = []
        options.LibraryVariables = []
        options.ScanAxis = []
        options.LibraryAxis = []
        options.SpectralMethod (1,1) string {mustBeMember(options.SpectralMethod, ...
            ["direct","centered-gradient"])} = "direct"
        options.SpectralWindow (1,1) double {mustBeInteger,mustBePositive,mustBeFinite} = 1
        options.MinAssays (1,1) double {mustBeInteger,mustBeFinite,mustBeGreaterThanOrEqual(options.MinAssays,2)} = 4
        options.PredictionWindow (1,1) double {mustBeInteger,mustBePositive,mustBeFinite} = 1
    end
    if ~ismatrix(intensity) || issparse(intensity) || size(intensity,1)~=height(scans)
        error('patworks:monitoring:RunScans','Provide one full intensity row per scan.');
    end
    if mod(options.PredictionWindow,2)~=1
        error('patworks:monitoring:RunWindow','PredictionWindow must be an odd number of scans.');
    end
    library = patworks.internal.matrix(library);
    requireColumns(scans,["ScanID","ScanTime"]);
    scans = scans(:,["ScanID","ScanTime"]);
    scans.ScanID = uniqueIDs(scans.ScanID,height(scans),"ScanID");
    [scans.ScanTime,clock] = runClock(scans.ScanTime);
    ref = 1;
    if ~isempty(options.ReferenceScanID)
        id = uniqueIDs(options.ReferenceScanID,1,"ReferenceScanID");
        ref = find(scans.ScanID==id,1);
        if isempty(ref), error('patworks:monitoring:RunReference','Unknown reference scan ID.'); end
    end
    initial = checkInitial(initial,size(library,1));
    [scans,scores,fit,grid] = patworks.monitoring.internal.referenceScores( ...
        double(intensity),scans,ref,library,options);
    assays = matchAssays(assays,scans,clock,initial);
    weights = endpointWeights(options.PredictionWindow);
    q = height(initial);
    predictions = cell(q,1);
    calibrations = cell(q,1);
    updates = cell(q,1);
    for j = 1:q
        [predictions{j},calibrations{j},updates{j}] = replayAnalyte( ...
            scans,scores(:,initial.Component(j)),initial(j,:),assays,options.MinAssays,weights);
    end
    r = struct('Scans',scans,'Reference',scans(ref,["ScanID","ScanTime"]), ...
        'ReferenceIntensity',double(intensity(ref,:)),'Grid',grid,'LibraryModel',fit, ...
        'Initial',initial,'ComponentScores',scores,'Assays',assays,'Calibrations',vertcat(calibrations{:}), ...
        'Updates',vertcat(updates{:}),'Predictions',vertcat(predictions{:}), ...
        'MinAssays',options.MinAssays,'EndpointWeights',weights);
end

function requireColumns(t,names)
    absent = setdiff(names,string(t.Properties.VariableNames));
    if ~isempty(absent)
        error('patworks:monitoring:RunColumns','Missing table columns: %s.',strjoin(absent,', '));
    end
end

function id = uniqueIDs(input,n,name)
    if ischar(input) && isrow(input) && n==1, input=string(input); end
    id = patworks.internal.rowIdentifierStrings(input,n,name,'patworks:monitoring:RunID');
    if numel(unique(id))~=n || any(strlength(strip(id))==0)
        error('patworks:monitoring:RunID','%s must be present and unique.',name);
    end
end

function t = checkInitial(t,k)
    requireColumns(t,["Analyte","Component","Slope","Intercept"]);
    t.Analyte = uniqueIDs(t.Analyte,height(t),"Analyte");
    validateattributes(t.Component,{'numeric'},{'column','integer','>=',1,'<=',k});
    validateattributes(t.Slope,{'numeric'},{'column','real','finite'});
    validateattributes(t.Intercept,{'numeric'},{'column','real','finite'});
    t.Slope = double(t.Slope); t.Intercept = double(t.Intercept);
end

function [t,clock] = runClock(t)
    if isnumeric(t), t=double(t); end
    if ~iscolumn(t) || isempty(t) || ismissing(t(1))
        error('patworks:monitoring:RunClock','Supply a nonempty column of scan times.');
    end
    clock = timeValues(t,t(1));
    if any(~isfinite(clock)) || any(diff(clock)<=0)
        error('patworks:monitoring:RunClock','Scan times must be finite and strictly increasing within a run.');
    end
end

function values = timeValues(t,origin)
    if ~iscolumn(t)
        error('patworks:monitoring:RunClock','Times must be column vectors.');
    end
    if isnumeric(t) && isreal(t) && isnumeric(origin)
        values = double(t)-origin;
    elseif isdatetime(t) && isdatetime(origin) && (isempty(t.TimeZone)==isempty(origin.TimeZone))
        values = seconds(t-origin);
    elseif isduration(t) && isduration(origin)
        values = seconds(t-origin);
    else
        error('patworks:monitoring:RunClock','Use compatible numeric, duration or datetime clocks throughout.');
    end
    if any(isinf(values))
        error('patworks:monitoring:RunClock','Times must be finite or missing.');
    end
end

function a = matchAssays(a,scans,clock,initial)
    if width(a)==0
        emptyText = strings(0,1);
        emptyTime = scans.ScanTime([],:);
        a = table(emptyText,emptyText,emptyTime,emptyTime,zeros(0,1),emptyText, ...
            VariableNames=["AssayID","Analyte","SampleTime","AvailableTime","Value","Role"]);
    end
    requireColumns(a,["AssayID","Analyte","SampleTime","AvailableTime","Value","Role"]);
    n = height(a);
    if n>0
        a.AssayID = patworks.internal.rowIdentifierStrings(a.AssayID,n,"AssayID",'patworks:monitoring:RunID');
    else
        a.AssayID = strings(0,1);
    end
    a.Analyte = string(a.Analyte); a.Role = string(a.Role);
    if ~iscolumn(a.Analyte) || any(~ismember(a.Analyte,initial.Analyte)) || ...
            ~iscolumn(a.Role) || any(~ismember(a.Role,["calibration","evaluation"]))
        error('patworks:monitoring:RunAssays','Assays require a configured analyte and calibration or evaluation role.');
    end
    if any(strlength(strip(a.AssayID))==0) || height(unique(a(:,["Analyte","AssayID"])))~=n
        error('patworks:monitoring:RunID','AssayID must be present and unique within its analyte.');
    end
    validateattributes(a.Value,{'numeric'},{'column','real'});
    if any(isinf(a.Value)), error('patworks:monitoring:RunAssays','An assay value must be finite or missing.'); end
    sample = timeValues(a.SampleTime,scans.ScanTime(1));
    available = timeValues(a.AvailableTime,scans.ScanTime(1));
    if any(~isfinite(sample)) || any(available<sample)
        error('patworks:monitoring:RunClock','Sampling time is required and must precede or equal result availability.');
    end
    anchors = strings(n,1);
    if n>0 && ismember('AnchorScanID',a.Properties.VariableNames)
        ids = a.AnchorScanID;
        use = ~ismissing(ids) & strlength(strip(string(ids)))>0;
        if ~iscolumn(use), error('patworks:monitoring:RunID','AnchorScanID must be a column.'); end
        if any(use)
            anchors(use) = patworks.internal.rowIdentifierStrings(ids(use),nnz(use), ...
                'AnchorScanID','patworks:monitoring:RunID');
        end
    end
    a.MatchRule = repmat("at or before sample",n,1);
    a.MatchedScanRow = nan(n,1);
    a.MatchedScanID = repmat(string(missing),n,1);
    a.MatchedScanTime = repmat(scans.ScanTime(1),n,1);
    a.MatchedScanTime(:) = missing;
    a.FirstEligibleRow = nan(n,1);
    a.Status = strings(n,1);
    for k = 1:n
        if anchors(k)~=""
            a.MatchRule(k) = "explicit";
            idx = find(scans.ScanID==anchors(k),1);
        elseif sample(k)>=clock(1) && sample(k)<=clock(end)
            idx = find(clock<=sample(k),1,'last');
        else
            idx = [];
        end
        if isempty(idx)
            a.Status(k) = "unmatched scan";
            continue
        end
        a.MatchedScanRow(k) = idx;
        a.MatchedScanID(k) = scans.ScanID(idx);
        a.MatchedScanTime(k) = scans.ScanTime(idx);
        if scans.Status(idx)~="scored"
            a.Status(k) = "unusable matched scan";
        elseif isnan(a.Value(k))
            a.Status(k) = "missing result";
        elseif a.Role(k)=="evaluation"
            a.Status(k) = "evaluation only";
        elseif isnan(available(k))
            a.Status(k) = "unknown availability";
        else
            first = find(clock>max(clock(idx),available(k)),1);
            if isempty(first)
                a.Status(k) = "no subsequent scan";
            else
                a.FirstEligibleRow(k) = first;
                a.Status(k) = "eligible";
            end
        end
    end
end

function w = endpointWeights(window)
    if window==1, w=1; return; end
    t = (1:window).'; t=t-mean(t);
    w = 1/window+t(end)*t/sum(t.^2);
end

function [p,c,u] = replayAnalyte(scans,score,init,a,minAssays,w)
    n = height(scans);
    valid = a.Analyte==init.Analyte & isfinite(a.FirstEligibleRow);
    events = unique(a.FirstEligibleRow(valid));
    candidates = find(valid);
    [~,order] = sortrows(a(candidates,["FirstEligibleRow","SampleTime","AssayID"]));
    candidates = candidates(order);
    eventCount = numel(events);
    starts = zeros(eventCount+1,1); starts(1)=1;
    slopes = nan(size(starts)); slopes(1)=init.Slope;
    intercepts = nan(size(starts)); intercepts(1)=init.Intercept;
    members = cell(size(starts)); members{1}=strings(0,1);
    status = strings(eventCount,1);
    eligibleCount = zeros(eventCount,1); activeVersion = zeros(eventCount,1);
    count = 1;
    for e = 1:eventCount
        rows = candidates(a.FirstEligibleRow(candidates)<=events(e));
        eligibleCount(e) = numel(rows);
        x = score(a.MatchedScanRow(rows));
        if numel(rows)<minAssays
            status(e) = "too few assays";
        elseif max(x)-min(x)<=eps(max(abs(x)))
            status(e) = "indistinguishable anchor scores";
        else
            y = double(a.Value(rows)); centered = x-mean(x);
            scale = norm(centered);
            slope = ((centered/scale).'*(y-mean(y)))/scale;
            intercept = mean(y)-slope*mean(x);
            if isfinite(scale) && all(isfinite([slope intercept]))
                count = count+1;
                starts(count)=events(e); slopes(count)=slope; intercepts(count)=intercept;
                members{count}=a.AssayID(rows);
                status(e)="activated";
            else
                status(e)="unresolved calibration";
            end
        end
        activeVersion(e) = count-1;
    end
    first = starts(1:count); rows=(1:n).';
    c = table(repmat(init.Analyte,count,1),(0:count-1).',first,scans.ScanTime(first), ...
        repmat(init.Component,count,1),slopes(1:count),intercepts(1:count),members(1:count), ...
        VariableNames=["Analyte","Version","FirstScanRow","FirstScanTime","Component","Slope","Intercept","AssayIDs"]);
    u = table(repmat(init.Analyte,eventCount,1),events,scans.ScanTime(events),eligibleCount,status,activeVersion, ...
        VariableNames=["Analyte","ScanRow","ScanTime","EligibleCount","Status","ActiveVersion"]);
    which = discretize(rows,[first;Inf]);
    raw = slopes(which).*score+intercepts(which);
    status = scans.Status;
    status(status=="scored" & ~isfinite(raw)) = "prediction outside numeric range";
    raw(~isfinite(raw)) = NaN;
    prediction = raw; start = rows;
    for k = numel(w):n
        if which(k)>1 && numel(w)>1
            windowRows = k-numel(w)+1:k;
            if all(isfinite(raw(windowRows)))
                start(k) = windowRows(1);
                prediction(k) = w.'*raw(windowRows);
            end
        end
    end
    invalid = ~isfinite(prediction);
    status(invalid & isfinite(raw)) = "smoothed prediction outside numeric range";
    prediction(invalid)=NaN;
    p = table(rows,scans.ScanID,scans.ScanTime,repmat(init.Analyte,n,1), ...
        scans.ReferenceScanID,scans.ReferenceTime,which-1,score,raw,prediction,start,status, ...
        VariableNames=["ScanRow","ScanID","ScanTime","Analyte","ReferenceScanID","ReferenceTime", ...
        "Version","ComponentScore","RawPrediction","Prediction","WindowStartRow","Status"]);
end
