function [rows,details] = nextReferenceSample(Xcal,ycal,Xpool,predictedPool,options)
    %nextReferenceSample - Choose the next sample to send for reference analysis
    %   ROWS = patworks.modelSelection.nextReferenceSample(XCAL, YCAL, XPOOL, YPOOL)
    %   ranks the unassayed candidates XPOOL by how much they would add to the
    %   current calibration (XCAL with references YCAL) and returns the rows of
    %   the best one. The default improved greedy sampling (iGS; Wu, Lin and
    %   Huang 2019, Inf. Sci.) prefers candidates that are far from every
    %   calibration sample both in X and in predicted response. Use it to build
    %   a calibration one assay at a time; use selectSamples to choose a whole
    %   set at once from spectra alone, and selectAssayBatch for a batch.
    %
    %   Inputs:
    %       XCAL, XPOOL - calibration and candidate predictors in the same
    %                     coordinates, e.g. PLS scores transform(MODEL, X)
    %       YCAL        - measured reference value of each calibration row
    %       YPOOL       - the current model's prediction for each candidate row
    %
    %   Options:
    %       Method            - "igs" (default: product of X and Y distances to the
    %                           same calibration sample), "gsx" (X distance only)
    %                           or "gsy" (predicted-response distance only)
    %       CalibrationGroups - specimen ID of each calibration row; replicate scans
    %                           are averaged (they must share one reference value)
    %       PoolGroups        - specimen ID of each candidate row; ROWS then holds
    %                           every scan of the chosen specimen
    %
    %   Result:
    %       ROWS    - rows of XPOOL to assay next
    %       DETAILS - Ranking (table of every candidate: SpecimenID, Predicted,
    %                 Score, LimitingCalibrationID, PredictorDistance,
    %                 ResponseDistance), SelectedID, TopTieCount, Method, Grouped
    %
    %   Notes:
    %       Measure the chosen sample, refit the model and call again; the
    %       ranking depends on the current model. Distances are Euclidean, so
    %       use scores or comparably scaled variables. Ties go to the first pool
    %       row.
    %
    %   Example:
    %       d = patworks.datasets.load("barley");
    %       cal = d.role("calibration"); pool = d.role("unassayed");
    %       model = fit(patworks.regression.PLS(NumComponents=5), cal);
    %       scoresCal = transform(model, cal.X);
    %       scoresPool = transform(model, pool.X);
    %       rows = patworks.modelSelection.nextReferenceSample(scoresCal, cal.Y, scoresPool, predict(model, pool));
    %       fprintf("Assay %s next\n", pool.SampleID(rows));
    %
    %   See also selectSamples, selectAssayBatch, patworks.metrics.spectralDistance
    arguments
        Xcal
        ycal
        Xpool
        predictedPool
        options.Method (1,1) string {mustBeMember(options.Method,["igs","gsy","gsx"])} = "igs"
        options.CalibrationGroups = []
        options.PoolGroups = []
    end
    Xcal = patworks.internal.matrix(Xcal);
    Xpool = patworks.internal.matrix(Xpool);
    if size(Xcal,2)~=size(Xpool,2)
        error('patworks:modelSelection:ReferenceWidth', ...
            'Calibration and pool predictors must have the same width.');
    end
    ycal = responseColumn(ycal,size(Xcal,1));
    predictedPool = responseColumn(predictedPool,size(Xpool,1));
    grouped = ~isempty(options.CalibrationGroups);
    if xor(isempty(options.CalibrationGroups),isempty(options.PoolGroups))
        error('patworks:modelSelection:ReferenceGroups', ...
            'Supply specimen IDs for both the calibration and candidate rows.');
    end
    [Xcal,ycal,calIDs] = specimenData(Xcal,ycal,options.CalibrationGroups,true);
    [Xpool,predictedPool,poolIDs,codes] = specimenData(Xpool,predictedPool,options.PoolGroups,false);
    if grouped
        if ~strcmp(class(calIDs),class(poolIDs))
            error('patworks:modelSelection:ReferenceGroups', ...
                'Use the same numeric ID type or text IDs for both populations.');
        end
        if any(ismember(poolIDs,calIDs))
            error('patworks:modelSelection:ReferenceOverlap', ...
                'A specimen cannot appear in both calibration and candidate pools.');
        end
    end

    % Keep the limiting reference and both distances for each candidate.
    % Streaming one reference at a time bounds working memory on wide pools.
    n = size(Xpool,1);
    scores = inf(n,1);
    limitingUnit = zeros(n,1);
    predictorDistance = zeros(n,1);
    responseDistance = zeros(n,1);
    for k = 1:size(Xcal,1)
        dx = patworks.metrics.spectralDistance(Xpool,Xcal(k,:));
        dy = abs(predictedPool-ycal(k));
        switch options.Method
            case "igs"
                distance = dx.*dy;
            case "gsy"
                distance = dy;
            case "gsx"
                distance = dx;
        end
        if any(~isfinite(distance))
            error('patworks:modelSelection:ReferenceNumerics', ...
                'Rescale predictors or responses so the acquisition distances are finite.');
        end
        better = distance<scores;
        scores(better) = distance(better);
        limitingUnit(better) = k;
        predictorDistance(better) = dx(better);
        responseDistance(better) = dy(better);
    end
    unit = (1:n)';
    counts = accumarray(codes,1);
    ranking = table(unit,poolIDs,counts,predictedPool,scores,calIDs(limitingUnit), ...
        predictorDistance,responseDistance,'VariableNames', ...
        {'PoolUnit','SpecimenID','ScanCount','Predicted','Score','LimitingCalibrationID', ...
        'PredictorDistance','ResponseDistance'});
    ranking = sortrows(ranking,{'Score','PoolUnit'},{'descend','ascend'});
    rows = find(codes==ranking.PoolUnit(1));
    details = struct('Method',options.Method,'Ranking',ranking,'SelectedID',ranking.SpecimenID(1), ...
        'TopTieCount',nnz(scores==ranking.Score(1)),'Grouped',grouped);
end

function y = responseColumn(y,n)
    if ~isnumeric(y) || ~isreal(y) || ~isvector(y) || numel(y)~=n || ...
            issparse(y) || any(~isfinite(y(:)))
        error('patworks:modelSelection:ReferenceResponse', ...
            'Supply one finite numeric response or prediction per spectrum.');
    end
    y = double(y(:));
end

function [X,y,ids,codes] = specimenData(X,y,groups,measured)
    n = size(X,1);
    if isempty(groups)
        codes = (1:n)';
        ids = codes;
        return
    end
    codes = patworks.modelSelection.internal.splitLabelCodes(groups,n, ...
        'Specimen IDs','patworks:modelSelection:ReferenceGroups');
    first = accumarray(codes,(1:n)',[],@min);
    ids = groups(first);
    ids = ids(:);
    if ~isnumeric(ids) && ~islogical(ids), ids = string(ids); end
    counts = accumarray(codes,1);
    averages = sparse(codes,(1:n)',1./counts(codes),numel(first),n);
    X = full(averages*X);
    if measured
        if any(y~=y(first(codes)))
            error('patworks:modelSelection:ReferenceConflict', ...
                'Replicates of one calibration specimen have different reference values.');
        end
        y = y(first);
    else
        y = full(averages*y);
    end
end
