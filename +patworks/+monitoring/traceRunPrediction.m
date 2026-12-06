function t = traceRunPrediction(run,scanID,analyte)
    %traceRunPrediction - Show the scans, calibration and assays behind one replayed prediction
    %   T = patworks.monitoring.traceRunPrediction(R, SCANID, ANALYTE) picks
    %   the prediction of ANALYTE at scan SCANID from a replayReferenceRun
    %   result R and returns everything it depends on. Use it to explain or
    %   audit a single value of a replayed run.
    %
    %   Inputs:
    %       R       - result of replayReferenceRun
    %       SCANID  - the scan's ScanID
    %       ANALYTE - analyte name, as in R.Initial.Analyte
    %
    %   Result (struct):
    %       Prediction   - the row of R.Predictions
    %       Contributors - the raw predictions in its window with their Weight
    %                      (one row unless PredictionWindow > 1)
    %       Calibrations - the calibration versions used, with their AssayIDs
    %       Assays       - those assays, with sample, availability and matched
    %                      scan times
    %
    %   Example:
    %       x = linspace(0, 1, 30); S = exp(-((x - 0.5)/0.1).^2);
    %       t = (0:0.5:10).'; conc = 1 + 0.1*t;
    %       scans = table("scan-" + (1:21).', t, VariableNames=["ScanID" "ScanTime"]);
    %       initial = table("A", 1, 1, 0, VariableNames=["Analyte" "Component" "Slope" "Intercept"]);
    %       assays = table("a" + (1:4).', repmat("A", 4, 1), (1:4).', (2:5).', 1.05*(1 + 0.1*(1:4).'), repmat("calibration", 4, 1), VariableNames=["AssayID" "Analyte" "SampleTime" "AvailableTime" "Value" "Role"]);
    %       R = patworks.monitoring.replayReferenceRun(10.^(-conc*S), scans, S, initial, assays);
    %       T = patworks.monitoring.traceRunPrediction(R, "scan-15", "A");
    %       disp(T.Prediction(:, ["ScanID" "Version" "Prediction"])), disp(T.Assays.AssayID.')
    %
    %   See also patworks.monitoring.replayReferenceRun
    arguments
        run (1,1) struct
        scanID
        analyte (1,1) string
    end
    if ischar(scanID) && isrow(scanID), scanID=string(scanID); end
    id = patworks.internal.rowIdentifierStrings(scanID,1,"ScanID",'patworks:monitoring:RunID');
    p = run.Predictions(run.Predictions.Analyte==analyte,:);
    selected = p(p.ScanID==id,:);
    if height(selected)~=1
        error('patworks:monitoring:RunTrace','Unknown or ambiguous scan/analyte pair.');
    end
    rows = selected.WindowStartRow:selected.ScanRow;
    parts = p(rows,:);
    if numel(rows)==1, parts.Weight=1; else, parts.Weight=run.EndpointWeights; end
    if ~isfinite(selected.Prediction), parts=parts([],:); end
    c = run.Calibrations(run.Calibrations.Analyte==analyte & ismember(run.Calibrations.Version,parts.Version),:);
    ids = strings(0,1);
    if ~isempty(c), ids=vertcat(c.AssayIDs{:}); end
    a = run.Assays(run.Assays.Analyte==analyte & ismember(run.Assays.AssayID,ids),:);
    t = struct('Prediction',selected,'Contributors',parts,'Calibrations',c,'Assays',a);
end
