function [rows,details] = nextReferenceSample(Xcal,ycal,Xpool,predictedPool,options)
    %nextReferenceSample - Choose the next calibration specimen to assay
    %   ROWS = nextReferenceSample(XCAL,YCAL,XPOOL,PREDICTEDPOOL) applies
    %   improved greedy sampling (iGS) for one response. XCAL and XPOOL
    %   hold predictors or scores in the same fitted coordinate system.
    %   YCAL holds measured references. PREDICTEDPOOL holds the current
    %   calibration model's predictions for the unassayed candidates.
    %
    %   ROWS = nextReferenceSample(...,Method="gsy") maximizes the nearest
    %   response distance. Method="gsx" uses the nearest predictor distance.
    %   The default "igs" maximizes the smallest product of distances to
    %   the same calibration specimen. Ties follow the original pool order.
    %
    %   ROWS = nextReferenceSample(...,CalibrationGroups=A,PoolGroups=B)
    %   compares specimen centroids and mean predictions. Each specimen
    %   must have one reference value across its calibration scans.
    %   ROWS contains every original pool row for the chosen specimen.
    %
    %   [ROWS,DETAILS] = nextReferenceSample(...) returns the ranking and
    %   the calibration specimen limiting each score. Obtain the measured
    %   reference and update the model before querying the next specimen.
    %
    %   See also selectSamples, patworks.metrics.spectralDistance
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
