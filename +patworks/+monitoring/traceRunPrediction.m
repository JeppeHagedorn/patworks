function t = traceRunPrediction(run,scanID,analyte)
    %traceRunPrediction - Trace one prediction to its scans and assays
    %   T = patworks.monitoring.traceRunPrediction(R,ID,ANALYTE) selects
    %   a prediction from replayReferenceRun. T.Contributors gives the raw
    %   predictions, weights and calibration versions in its time window.
    %   T.Calibrations and T.Assays identify the fitted coefficients and
    %   their exact offline evidence, including assay and scan timestamps.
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
