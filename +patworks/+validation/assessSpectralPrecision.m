function result = assessSpectralPrecision(X,study,options)
    %assessSpectralPrecision - Repeatability and reproducibility of spectra and predicted results
    %   R = patworks.validation.assessSpectralPrecision(X,STUDY) estimates,
    %   at every wavelength, how much of the variation between replicate
    %   spectra of the same material comes from rescanning, from fresh
    %   preparations (or samples) and from day, analyst, instrument and
    %   laboratory changes. With a fixed Model it also projects every scan
    %   to the reported result and answers the planning question: will more
    %   scans per result help, or must the sampling or preparation change?
    %   Use assessMethodPerformance for scalar results with references.
    %
    %   X is an n-by-p matrix of spectra (one scan per row) or a
    %   patworks.SpectralData. STUDY is a table (or a CSV/XLSX file) with
    %   one row per scan; for a SpectralData it may be omitted, and its
    %   Samples table is used. Study columns (rename with ColumnMap):
    %       Material        - common material (required; Level is accepted).
    %                         Only scans of one material are contrasted, so
    %                         compositions never count as replicates
    %       ScanID          - unique scan identity (default: row number). With
    %                         a SpectralData, a STUDY that has ScanID is joined
    %                         one-to-one on the SampleID of X
    %       Preparation, Day, Analyst, Instrument, Lab - precision factors.
    %                         An equal Day, Analyst, Instrument or Lab label
    %                         is the same day, analyst, instrument or lab in
    %                         the whole study ("LabA-Day1" if days differ
    %                         between labs). A Preparation label is counted
    %                         within its material: a label reused in several
    %                         materials denotes separate preparations, one
    %                         per material. Within one material a Preparation
    %                         label under more than one Day or Lab, and in
    %                         the whole study a Day label under more than one
    %                         Lab, is an error (NestedIdentity): use labels
    %                         such as "Day1-P1"
    %       Condition       - separate assessments, e.g. "static", "moving"
    %       AcquisitionOrder - numeric, datetime or duration scan order used
    %                         by the averaging check (default: row order)
    %       ExclusionReason - nonempty text excludes the scan, with that reason
    %
    %   Options:
    %       Model           - fixed fitted model or Pipeline with predict, or a
    %                         p-by-q coefficient matrix; every scan is
    %                         predicted and the predictions get the same
    %                         analysis (default []: spectra only). Never refitted
    %       ResponseNames   - names of the q predicted responses (default
    %                         "Prediction" or "Prediction 1".."Prediction q")
    %       ResponseUnits   - units of the predictions (default "result units")
    %       Units           - spectral units, e.g. "absorbance" (default
    %                         "signal units")
    %       Axis            - 1-by-p axis values (default: from SpectralData or 1:p)
    %       AxisName, AxisUnits - axis label and units (default: from
    %                         SpectralData, else "Variable" and "")
    %       ScansPerResult  - scans averaged per preparation in the planning
    %                         grid; 1 is always added (default [1 2 4 8])
    %       PreparationsPerResult - preparations averaged per result in the
    %                         planning grid; 1 is always added (default 1)
    %       Scope           - precision scope used for planning: "scan",
    %                         "repeatability" (default), "intermediate" or
    %                         "reproducibility"
    %       TargetSD        - SD the reported result must not exceed, in
    %                         ResponseUnits with a Model, else in Units for the
    %                         root-mean-square SD over channels (default NaN:
    %                         none)
    %       Cost            - [preparation scan] cost of one preparation and
    %                         one scan in any common unit, e.g. minutes
    %                         (default [NaN NaN]: not used)
    %       BaselineCondition - condition the others are contrasted with
    %                         (default: the first condition)
    %       NumSimulations  - parametric bootstrap draws for the intervals of
    %                         the predicted responses (default 200; 0 = point
    %                         estimates; 1 is an error)
    %       Seed            - seed of those draws (default 150), private
    %                         mt19937ar stream: the global stream is untouched
    %       Confidence      - level of those intervals (default 0.95)
    %       SpectralIntervals - also bootstrap every wavelength: Lower/Upper SD
    %                         spectra in Components and Precision (default
    %                         false, for speed; NaN when false)
    %       MaxMemoryMB     - bound on the working arrays of one block of
    %                         channels in the spectral bootstrap (default 256)
    %       ByMaterial      - also estimate every material separately within
    %                         each condition, with a homogeneity summary
    %                         (default false)
    %       ColumnMap       - struct mapping canonical names to your headings,
    %                         e.g. struct('Material', "Blend", 'Preparation', "Cup")
    %
    %   Result (tables carry the Condition column; spectral values are
    %   1-by-p rows on Axis):
    %       Design          - Counts per condition, Sources (groups, varying,
    %                         estimable, aliasing), Notes, Alignment, OrderBasis
    %       Exclusions      - OriginalRow, ScanID, Condition and Reason of each
    %                         excluded scan
    %       Observations    - the scans used, with their identities (and
    %                         Prediction with a Model)
    %       Components      - per source: Variance (nonnegative), SignedVariance
    %                         (unconstrained moment estimate), SD, Lower and
    %                         Upper (SpectralIntervals), Boundary (signed
    %                         estimate below zero), MeanVariance and Share of
    %                         the channel-averaged single-scan variance
    %       Precision       - per Scope, Preparations and Scans: Variance and SD
    %                         spectra, Lower and Upper (SpectralIntervals),
    %                         RMSSD (root of the channel mean), Includes,
    %                         Estimable and Reason
    %       AveragingCheck  - observed variance of means of consecutive blocks
    %                         of m rescans against the projection s2_scan/m
    %       Contrasts       - each condition minus BaselineCondition per source,
    %                         on the materials measured in both
    %       Response        - the same tables for the predicted responses, with
    %                         bootstrap Lower/Upper SDs (empty tables without Model)
    %       Planning        - SD of the planning quantity at Scope for every
    %                         Preparations x Scans design, its scan share, floor,
    %                         cost and whether it meets TargetSD. The quantity
    %                         is each predicted response, or without a Model
    %                         "RMS over channels" (root of the mean variance).
    %                         Floor, scan share and scan counts are NaN when
    %                         the scan term is not separable (no rescans)
    %       Recommendation  - per condition and quantity: single-scan SD, floor,
    %                         first scan count meeting the target, suggested
    %                         design, cost-optimal scans per preparation and a
    %                         Decision sentence
    %       ByMaterial      - with ByMaterial=true: Components and Precision
    %                         (spectra) and Response.Components/Precision with
    %                         a Material column, and Homogeneity: per condition,
    %                         quantity and source the largest and smallest
    %                         material variance, their Ratio and, for
    %                         responses, a Check of their bootstrap intervals
    %                         (empty tables otherwise)
    %       Version, Options, Axis, AxisName, AxisUnits, Units, ResponseNames,
    %       ResponseUnits
    %
    %   Notes:
    %       Model. Scan i of material l is x_i = m_l + sum_f u_f(ID) + e_i at
    %       every wavelength: fixed material means, independent zero-mean
    %       random effects per Preparation, Day, Analyst, Instrument and Lab ID
    %       (Preparation IDs are counted within the material) and scan error
    %       e. For two scans of one material and condition the mean cancels
    %       and E[(x_i - x_j)^2]/2 = s2_scan + the s2_f of the factors whose
    %       IDs differ. Pairs are pooled by the factors they
    %       share and the components are the pair-weighted least-squares
    %       solution (method of moments, as in assessMethodPerformance; not a
    %       likelihood fit). SignedVariance is unconstrained and can be
    %       negative (for a balanced nested layout it is the ANOVA estimate);
    %       Variance is the nonnegative solution. Aliased factors are NaN and
    %       named in Design; their sum can still be estimable.
    %
    %       Reported result. A result that averages m scans on each of k
    %       preparations has repeatability variance s2_prep/k + s2_scan/(k m);
    %       intermediate adds the varying Day, Analyst and Instrument
    %       components, reproducibility adds Lab; scan is s2_scan/m. Only the
    %       scan term shrinks with m, so the floor for m -> Inf is s2_prep/k
    %       plus the higher-scope terms. With Cost = [cp cs] a result costs
    %       k(cp + m cs) and the cost-optimal scans per preparation is
    %       sqrt(s2_scan cp / (s2_prep cs)) (two-stage sampling, Cochran 1977).
    %       Scan counts above those observed are projections that assume
    %       independent rescans; AveragingCheck tests that where the data
    %       hold at least 2m scans of one preparation under identical
    %       conditions (ratio well above 1: drift or correlated rescans).
    %
    %       Spectra to result. The Model predicts every scan and the
    %       predictions get the same estimator. For a linear model with
    %       coefficients b this equals b' Sigma_f b with the full
    %       wavelength covariance of each source, which the per-wavelength
    %       variances alone cannot give. For a nonlinear pipeline (SNV, ...)
    %       it is the precision of single-scan predictions; averaging spectra
    %       before such a pipeline is not exactly the 1/m projection.
    %
    %       Conditions. Each condition is estimated separately. Contrasts use
    %       only materials measured in both and keep the sign. In a moving
    %       presentation every scan views new material, so its scan term
    %       includes sampling variance: the label "scan" means a different
    %       physical operation in each condition.
    %
    %       Materials. The pooled components assume a common variance for
    %       all materials of a condition. Scatter and path-length effects are
    %       multiplicative, so their variance grows with absorbance, and the
    %       pooled value of very different materials is an average that fits
    %       none of them. ByMaterial estimates each material alone (the same
    %       estimator on its scans); Homogeneity.Ratio is the largest over
    %       the smallest material variance, and Check is "different" when the
    %       bootstrap SD intervals of those two materials do not overlap (a
    %       conservative screen, not a formal test).
    %
    %       Intervals are parametric bootstrap percentile intervals for the
    %       predicted responses (draws ordered as in assessMethodPerformance,
    %       so the two agree on the same values) and, with
    %       SpectralIntervals, for every wavelength. Every column uses the
    %       same standard normal draws scaled by its own fitted variances, so
    %       a channel equal to a response gets the response's interval and
    %       the result does not depend on the channel blocks. The draws
    %       ignore the dependence between channels: the intervals hold per
    %       channel (pointwise), not as a simultaneous band.
    %
    %       References: ISO 5725-2:2019 and ISO 5725-3, precision of
    %       measurement methods. ICH Q2(R2) (2023), precision. Cochran WG
    %       (1977) Sampling Techniques, 3rd ed., Wiley, ch. 10 (two-stage
    %       sampling, optimum subsample size). Guide: docs/UNCERTAINTY.md.
    %
    %   Example:
    %       s = RandStream("mt19937ar", Seed=1);
    %       [scan, prep, material] = ndgrid(1:4, 1:3, 1:2);
    %       axis = linspace(1100, 2400, 150);
    %       band = exp(-((axis - 1700)/60).^2);
    %       prepID = findgroups(material(:), prep(:));
    %       packing = 0.02*randn(s, 6, 1);
    %       X = material(:)*band + packing(prepID) + 0.005*randn(s, 24, 150);
    %       study = table(material(:), prepID, VariableNames=["Material" "Preparation"]);
    %       rr = patworks.validation.assessSpectralPrecision(X, study, Axis=axis, ...
    %           AxisUnits="nm", Model=band'/(band*band'), TargetSD=0.05);
    %       disp(rr.Recommendation(:, ["Quantity" "SingleScanSD" "FloorSD" "Decision"]))
    %       patworks.validation.plotSpectralPrecision(rr, Visible="off");
    %
    %   See also plotSpectralPrecision, assessMethodPerformance,
    %       propagateSpectralUncertainty, patworks.SpectralData
    arguments
        X
        study = []
        options.Model = []
        options.ResponseNames (1,:) string = strings(1,0)
        options.ResponseUnits (1,1) string = "result units"
        options.Units (1,1) string = "signal units"
        options.Axis = []
        options.AxisName (1,1) string = ""
        options.AxisUnits (1,1) string = ""
        options.ScansPerResult (1,:) double {mustBeNonempty,mustBeInteger,mustBePositive,mustBeFinite} = [1 2 4 8]
        options.PreparationsPerResult (1,:) double {mustBeNonempty,mustBeInteger,mustBePositive,mustBeFinite} = 1
        options.Scope (1,1) string {mustBeMember(options.Scope, ...
            ["scan","repeatability","intermediate","reproducibility"])} = "repeatability"
        options.TargetSD (1,1) double = NaN
        options.Cost (1,2) double = [NaN NaN]
        options.BaselineCondition (1,1) string = ""
        options.NumSimulations (1,1) double {mustBeInteger,mustBeNonnegative,mustBeFinite} = 200
        options.Seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 150
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = .95
        options.ColumnMap (1,1) struct = struct()
        options.SpectralIntervals (1,1) logical = false
        options.MaxMemoryMB (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 256
        options.ByMaterial (1,1) logical = false
    end
    if options.NumSimulations==1
        error('patworks:validation:Simulations','Use zero for point estimates or at least two bootstrap draws.');
    end
    target = options.TargetSD;
    if ~isnan(target) && (~isreal(target) || ~isfinite(target) || target<=0)
        error('patworks:validation:Limit','TargetSD must be NaN (none) or a positive finite SD.');
    end
    cost = options.Cost;
    if ~(all(isnan(cost)) || isreal(cost) && all(isfinite(cost)) && all(cost>0))
        error('patworks:validation:Cost','Cost must be [NaN NaN] or two positive finite costs [preparation scan].');
    end
    options.ScansPerResult = unique([1,options.ScansPerResult]);
    options.PreparationsPerResult = unique([1,options.PreparationsPerResult]);

    [data,info] = alignStudy(X,study,options);
    [P,responseNames,modelText] = predictScans(options.Model,data,info,options.ResponseNames);
    keep = data.Reason=="";
    factors = info.Factors;
    sources = ["Scan",factors];
    used = data(keep,:);
    % Reused labels of nested factors would merge distinct effects. A
    % Preparation is numbered within its material, so it is checked there.
    nested = patworks.validation.internal.nestedIdentity(used, ...
        ["Preparation","Day","Material";"Preparation","Lab","Material";"Day","Lab",""]);
    if nested~=""
        error('patworks:validation:NestedIdentity','%s',nested);
    end
    conditions = unique(used.Condition,'stable');
    if isempty(conditions)
        error('patworks:validation:NoScans','No scans remain after exclusions; see the exclusion reasons.');
    end
    baseline = options.BaselineCondition;
    if baseline==""
        baseline = conditions(1);
    elseif ~ismember(baseline,conditions)
        error('patworks:validation:Condition','Unknown BaselineCondition %s.',baseline);
    end
    p = size(info.X,2);
    q = size(P,2);

    estimates = cell(numel(conditions),1);
    for c = 1:numel(conditions)
        rows = used.Condition==conditions(c);
        estimates{c} = estimateCondition(info.X(used.OriginalRow(rows),:),P(rows,:), ...
            used(rows,:),factors,options);
    end

    result = struct();
    result.Version = patworks.version;
    stored = rmfield(options,'Model');
    stored.Model = modelText;
    result.Options = stored;
    result.Axis = info.Axis;
    result.AxisName = info.AxisName;
    result.AxisUnits = info.AxisUnits;
    result.Units = options.Units;
    result.ResponseNames = responseNames;
    result.ResponseUnits = options.ResponseUnits;
    result.Design = designAudit(estimates,conditions,used,factors,info,options);
    excluded = data(~keep,:);
    result.Exclusions = table(excluded.OriginalRow,excluded.ScanID,excluded.Condition,excluded.Reason, ...
        VariableNames=["OriginalRow","ScanID","Condition","Reason"]);
    observations = used(:,["OriginalRow","ScanID","Condition","Material",factors,"Order"]);
    observations = renamevars(observations,"Order","AcquisitionOrder");
    if q>0, observations.Prediction = P; end
    result.Observations = observations;

    [result.Components,result.Precision,result.AveragingCheck] = deal(table());
    response = struct('Names',responseNames,'Units',options.ResponseUnits, ...
        'Components',table(),'Precision',table(),'AveragingCheck',table(),'Contrasts',table());
    for c = 1:numel(conditions)
        e = estimates{c};
        result.Components = [result.Components;spectralComponents(e,conditions(c),sources,p)];
        result.Precision = [result.Precision;spectralPrecision(e,conditions(c),p)];
        result.AveragingCheck = [result.AveragingCheck;averagingRows(e,conditions(c),1:p,"Mean over channels",true)];
        for r = 1:q
            response.Components = [response.Components;responseComponents(e,conditions(c),sources,p+r,responseNames(r))];
            response.Precision = [response.Precision;responsePrecision(e,conditions(c),p+r,responseNames(r))];
            response.AveragingCheck = [response.AveragingCheck;averagingRows(e,conditions(c),p+r,responseNames(r),false)];
        end
    end
    [result.Contrasts,response.Contrasts] = conditionContrasts(info.X,P,used,factors,conditions,baseline,options,sources,p,responseNames);
    result.Response = response;
    [result.Planning,result.Recommendation] = planning(estimates,conditions,p,responseNames,options);
    result.ByMaterial = materialBreakdown(info.X,P,used,factors,conditions,options,sources,p,responseNames);
end

%% ------------------------------------------------------------------ input
function [data,info] = alignStudy(X,study,options)
    % One row per scan of X, in the order of X, with validated identities.
    if isa(X,'patworks.SpectralData')
        matrix = X.X;
        axis = X.Axis; axisName = X.AxisName; axisUnits = X.AxisUnits;
        sampleIDs = X.SampleID; samples = X.Samples;
    elseif isnumeric(X) && isreal(X) && ismatrix(X)
        matrix = double(X);
        axis = 1:size(matrix,2); axisName = "Variable"; axisUnits = "";
        sampleIDs = []; samples = [];
    else
        error('patworks:validation:Input','X must be a real numeric matrix (scans in rows) or a SpectralData.');
    end
    [n,p] = size(matrix);
    if n<2 || p<1
        error('patworks:validation:Input','Supply at least two scans and one spectral variable.');
    end
    if ~isempty(options.Axis)
        axis = options.Axis;
        if ~isnumeric(axis) || ~isreal(axis) || numel(axis)~=p || any(~isfinite(axis(:)))
            error('patworks:validation:AxisMismatch','Axis must hold one finite value per spectral variable (%d).',p);
        end
        axis = reshape(double(axis),1,[]);
    end
    if options.AxisName~="", axisName = options.AxisName; end
    if options.AxisUnits~="", axisUnits = options.AxisUnits; end
    if isempty(study)
        if isempty(samples)
            error('patworks:validation:Input','Supply a study table with one row per scan.');
        end
        study = renameColumns(samples,options.ColumnMap);
        if ~ismember("ScanID",string(study.Properties.VariableNames))
            study.ScanID = study.SampleID;
        end
        alignment = "SpectralData Samples table (ScanID = SampleID)";
    else
        if isstring(study) && isscalar(study) || ischar(study) && isrow(study)
            study = readtable(study,TextType="string",VariableNamingRule="preserve");
        elseif ~istable(study)
            error('patworks:validation:Input','Supply the study as a table or a table filename.');
        end
        study = renameColumns(study,options.ColumnMap);
        alignment = "row order";
        if ~isempty(sampleIDs) && ismember("ScanID",string(study.Properties.VariableNames))
            keys = identifiers(study.ScanID,"ScanID",height(study),false);
            ids = identifiers(sampleIDs,"SampleID",n,false);
            [found,where] = ismember(ids,keys);
            if numel(unique(keys))~=numel(keys) || numel(unique(ids))~=n || ...
                    height(study)~=n || ~all(found)
                error('patworks:validation:ScanAlignment', ...
                    'Each SampleID of X must match exactly one study ScanID (%d scans, %d study rows, %d matched).', ...
                    n,height(study),nnz(found));
            end
            study = study(where,:);
            alignment = "joined on ScanID = SampleID";
        end
    end
    if height(study)~=n
        error('patworks:validation:ScanAlignment','The study has %d rows for %d scans; supply one row per scan.',height(study),n);
    end
    names = string(study.Properties.VariableNames);
    if ~ismember("Material",names)
        if ismember("Level",names)
            study.Material = study.Level;
        else
            error('patworks:validation:Material','Supply a Material column: only scans of a common material are contrasted.');
        end
    end
    names = string(study.Properties.VariableNames);
    factors = intersect(["Preparation","Day","Analyst","Instrument","Lab"],names,'stable');
    data = table((1:n)',VariableNames="OriginalRow");
    if ismember("ScanID",names)
        data.ScanID = identifiers(study.ScanID,"ScanID",n,false);
    else
        data.ScanID = compose("%d",(1:n)');
    end
    if numel(unique(data.ScanID))~=n
        error('patworks:validation:ScanID','Each physical observation requires a unique ScanID.');
    end
    if ismember("Condition",names)
        data.Condition = identifiers(study.Condition,"Condition",n,false);
    else
        data.Condition = repmat("all",n,1);
    end
    data.Material = identifiers(study.Material,"Material",n,true);
    for f = factors
        data.(f) = identifiers(study.(f),f,n,true);
    end
    orderBasis = "row order";
    data.Order = (1:n)';
    if ismember("AcquisitionOrder",names)
        data.Order = acquisitionOrder(study.AcquisitionOrder,n);
        orderBasis = "AcquisitionOrder";
    end
    reason = strings(n,1);
    if ismember("ExclusionReason",names)
        given = study.ExclusionReason;
        if ~iscolumn(given) || numel(given)~=n
            error('patworks:validation:Identity','ExclusionReason requires one entry per row.');
        end
        given = string(given);
        given(ismissing(given)) = "";
        reason = strtrim(given);
    end
    reason = addReason(reason,any(~isfinite(matrix),2),"non-finite spectral values");
    reason = addReason(reason,ismissing(data.Material),"missing Material");
    for f = factors
        reason = addReason(reason,ismissing(data.(f)),"missing "+f+" ID");
    end
    reason = addReason(reason,isnan(data.Order),"missing AcquisitionOrder");
    data.Reason = reason;
    info = struct('X',matrix,'Axis',axis,'AxisName',axisName,'AxisUnits',axisUnits, ...
        'Factors',factors,'Alignment',alignment,'OrderBasis',orderBasis,'Source',{X});
end

function reason = addReason(reason,flag,text)
    flag = flag(:) & reason=="";
    reason(flag) = text;
end

function order = acquisitionOrder(x,n)
    if ~iscolumn(x) || numel(x)~=n
        error('patworks:validation:AcquisitionOrder','AcquisitionOrder requires one value per row.');
    end
    if isdatetime(x)
        order = seconds(x-min(x));
    elseif isduration(x)
        order = seconds(x);
    elseif isnumeric(x) && isreal(x)
        order = double(x);
    else
        error('patworks:validation:AcquisitionOrder','AcquisitionOrder must be numeric, datetime or duration.');
    end
    order(isinf(order)) = NaN;
end

function labels = identifiers(x,name,n,allowMissing)
    if ischar(x), x = cellstr(x); end
    if ~iscolumn(x) || numel(x)~=n
        error('patworks:validation:Identity','%s requires one ID per row.',name);
    end
    if isnumeric(x) || islogical(x)
        labels = compose("%.17g",double(x));
        labels(~isfinite(double(x))) = missing;
    else
        labels = string(x);
    end
    empty = ismissing(labels);
    empty(~empty) = strlength(strtrim(labels(~empty)))==0;
    labels(empty) = missing;
    if ~allowMissing && any(empty)
        error('patworks:validation:Identity','%s requires a nonmissing ID per row.',name);
    end
end

function data = renameColumns(data,mapping)
    canonical = string(fieldnames(mapping));
    if isempty(canonical), return; end
    supported = ["Material","Level","ScanID","Condition","Preparation","Day","Analyst", ...
        "Instrument","Lab","AcquisitionOrder","ExclusionReason"];
    if ~all(ismember(canonical,supported))
        error('patworks:validation:Mapping','Use canonical study field names in ColumnMap (%s).',strjoin(supported,", "));
    end
    original = string(struct2cell(mapping));
    if numel(unique(original))~=numel(original) || ~all(ismember(original,string(data.Properties.VariableNames)))
        error('patworks:validation:Mapping','Each mapped source column must exist and be unique.');
    end
    data = renamevars(data,original,canonical);
end

function [P,names,text] = predictScans(model,data,info,names)
    % Predictions of every used scan by a fixed model; never refitted.
    keep = data.Reason=="";
    Xk = info.X(keep,:);
    if isempty(model)
        P = zeros(nnz(keep),0); names = strings(1,0); text = "";
        return
    end
    if isnumeric(model)
        if ~isreal(model) || size(model,1)~=size(info.X,2) || ~ismatrix(model) || isempty(model) || any(~isfinite(model(:)))
            error('patworks:validation:Model','Coefficients must be a finite p-by-q matrix (p = %d).',size(info.X,2));
        end
        P = Xk*double(model);
        text = "coefficients "+size(model,1)+"-by-"+size(model,2);
    else
        if ~(isobject(model) && isscalar(model) && ismethod(model,'predict'))
            error('patworks:validation:Model','Model must be a fitted model or Pipeline with predict, or a coefficient matrix.');
        end
        input = Xk;
        if isa(info.Source,'patworks.SpectralData')
            input = rows(info.Source,find(keep));
        end
        try
            P = double(predict(model,input));
        catch failure
            error('patworks:validation:Model','The model could not predict the study scans: %s',failure.message);
        end
        text = string(class(model));
    end
    if size(P,1)~=nnz(keep) || ~isreal(P) || any(~isfinite(P(:)))
        error('patworks:validation:Model','The model must return one finite prediction row per scan.');
    end
    q = size(P,2);
    if isempty(names)
        if q==1, names = "Prediction"; else, names = "Prediction "+(1:q); end
    elseif numel(names)~=q
        error('patworks:validation:Model','Supply one ResponseName per predicted response (%d).',q);
    end
end

%% -------------------------------------------------------------- estimation
function e = estimateCondition(Xc,Pc,rows,factors,options)
    % Components, scopes and the averaging check of one condition.
    n = height(rows);
    f = numel(factors);
    id = zeros(n,f);
    level = findgroups(rows.Material);
    for j = 1:f
        id(:,j) = findgroups(rows.(factors(j)));
        if factors(j)=="Preparation"
            % Preparation 1 of material A is not preparation 1 of material
            % B: number the (label, material) pairs, in label order, so
            % labels unique over the materials keep their numbers and draws.
            id(:,j) = findgroups((id(:,j)-1)*n+level);
        end
    end
    design = patworks.validation.internal.contrastDesign(id,level);
    Y = [Xc,Pc];
    moments = patworks.validation.internal.pairMoments(design,Y);
    [V,S] = patworks.validation.internal.fitComponents(design,moments);
    sources = ["Scan",factors];
    nGroups = [n,max(id,[],1)];
    if n==0, nGroups(:) = 0; end
    varying = nGroups>1;
    [W,labels,supported,reasons] = scopeWeights(sources,varying,options);
    projector = pinv(design.A)*design.A;
    componentEstimable = (vecnorm(eye(f+1)-projector,2,2)<1e-8)';
    scopeEstimable = vecnorm(W-W*projector,2,2)<1e-8 & supported;
    estimated = "Estimated from independent random effects at a common material level.";
    reasons(~scopeEstimable & reasons==estimated) = ...
        "Required contrasts are confounded or lack independent replicates.";
    S0 = S; S0(isnan(S0)) = 0;
    e = struct('Design',design,'V',V,'S',S,'SignedScopes',W*S0,'Scopes',W*V, ...
        'W',W,'Labels',{labels},'ScopeEstimable',scopeEstimable,'Reasons',reasons, ...
        'ComponentEstimable',componentEstimable,'Groups',nGroups,'Varying',varying, ...
        'Sources',sources,'Id',id,'Level',level,'N',n,'Materials',numel(unique(rows.Material)), ...
        'Projector',projector, ...
        'Pairs',round(sum(design.WeightedA(:,1).^2)),'Patterns',size(design.A,1), ...
        'Lower',nan(size(W,1),size(Y,2)),'Upper',nan(size(W,1),size(Y,2)), ...
        'ComponentLower',nan(f+1,size(Y,2)),'ComponentUpper',nan(f+1,size(Y,2)));
    e.Scopes(~scopeEstimable,:) = NaN;
    e.SignedScopes(~scopeEstimable,:) = NaN;
    e.Averaging = averagingCheck(Y,rows,id,level,V(1,:),componentEstimable(1),options.ScansPerResult);
    % Bootstrap intervals for the predicted responses (scalar quantities)
    % and, on request, for every wavelength.
    p = size(Xc,2);
    if options.NumSimulations>0
        for c = p+1:size(Y,2)
            [e.ComponentLower(:,c),e.ComponentUpper(:,c),e.Lower(:,c),e.Upper(:,c)] = ...
                bootstrapColumn(e,V(:,c),options);
        end
        if options.SpectralIntervals && p>0
            [e.ComponentLower(:,1:p),e.ComponentUpper(:,1:p),e.Lower(:,1:p),e.Upper(:,1:p)] = ...
                spectralBootstrap(e,V(:,1:p),options);
        end
    end
    % Bias-free views of NaN: the reported component values.
    e.Variance = V; e.Variance(~componentEstimable,:) = NaN;
    e.Signed = S; e.Signed(~componentEstimable,:) = NaN;
end

function [W,labels,supported,reasons] = scopeWeights(sources,varying,options)
    % One row of weights on [s2_scan, s2_factor...] per (Scope, k, m).
    % The rules and reasons are those of precisionStudy, extended to k
    % preparations per result.
    hasPrep = ismember("Preparation",sources);
    hasPrepVariation = any(sources=="Preparation" & varying);
    hasWithin = any(ismember(sources,["Day","Analyst","Instrument"]) & varying);
    hasLabs = any(sources=="Lab" & varying);
    scopes = ["scan","repeatability","intermediate","reproducibility"];
    support = [hasPrep,hasPrepVariation,hasPrepVariation && hasWithin,hasPrepVariation && hasLabs];
    W = zeros(0,numel(sources)); labels = table(strings(0,1),zeros(0,1),zeros(0,1), ...
        VariableNames=["Scope","Preparations","Scans"]);
    supported = false(0,1); reasons = strings(0,1);
    for s = 1:4
        ks = options.PreparationsPerResult;
        if s==1, ks = 1; end
        for k = ks
            for m = options.ScansPerResult
                w = zeros(1,numel(sources));
                w(1) = 1/(k*m);
                if s>=2, w(sources=="Preparation") = 1/k; end
                if s>=3, w(ismember(sources,["Day","Analyst","Instrument"]) & varying) = 1; end
                if s==4, w(sources=="Lab") = 1; end
                W(end+1,:) = w; %#ok<AGROW>
                labels(end+1,:) = {scopes(s),k,m}; %#ok<AGROW>
                supported(end+1,1) = support(s); %#ok<AGROW>
                reason = "Estimated from independent random effects at a common material level.";
                if ~hasPrep
                    reason = "Supply Preparation IDs to separate rescans from fresh preparations.";
                elseif s==3 && ~hasWithin
                    reason = "Vary day, analyst or instrument within a laboratory.";
                elseif s==4 && ~hasLabs
                    reason = "Measure common materials in multiple independently identified laboratories.";
                elseif s>=2 && ~hasPrepVariation
                    reason = "Prepare the material more than once to estimate the preparation component.";
                end
                reasons(end+1,1) = reason; %#ok<AGROW>
            end
        end
    end
end

function [cLo,cHi,sLo,sHi] = bootstrapColumn(e,estimate,options)
    % Parametric bootstrap of one scalar column with the draw order of
    % precisionStudy: per draw, scan errors for every row, then one effect
    % per ID of each factor in canonical order.
    p = numel(estimate); rowsW = size(e.W,1);
    cLo = nan(p,1); cHi = cLo; sLo = nan(rowsW,1); sHi = sLo;
    if ~any(estimate>0), return; end
    B = options.NumSimulations;
    stream = RandStream('mt19937ar','Seed',options.Seed);
    draws = zeros(e.N,B);
    for b = 1:B
        y = sqrt(estimate(1))*randn(stream,e.N,1);
        for j = 1:p-1
            effects = sqrt(estimate(j+1))*randn(stream,e.Groups(j+1),1);
            y = y+effects(e.Id(:,j));
        end
        draws(:,b) = y;
    end
    simulated = patworks.validation.internal.fitComponents(e.Design, ...
        patworks.validation.internal.pairMoments(e.Design,draws));
    tail = (1-options.Confidence)/2;
    component = quantile(simulated,[tail,1-tail],2);
    scope = quantile(e.W*simulated,[tail,1-tail],2);
    values = estimate; values(~e.ComponentEstimable) = NaN;
    component(~e.ComponentEstimable(:) | ~(values>0),:) = NaN;
    scopeValues = e.W*estimate;
    scope(~e.ScopeEstimable | ~(scopeValues>0),:) = NaN;
    cLo = sqrt(component(:,1)); cHi = sqrt(component(:,2));
    sLo = sqrt(scope(:,1)); sHi = sqrt(scope(:,2));
end

function [cLo,cHi,sLo,sHi] = spectralBootstrap(e,V,options)
    % Parametric bootstrap of every spectral column. The standard normal
    % draws of bootstrapColumn (the same stream, seed and order) are made
    % once and scaled per channel by the square roots of that channel's
    % fitted variances, so channel c with the estimates of a response gets
    % that response's draws, and nothing depends on the channel blocks.
    % Channels are processed in blocks whose working arrays stay below
    % MaxMemoryMB (estimate below; at least one channel per block).
    [k,p] = size(V); rowsW = size(e.W,1);
    cLo = nan(k,p); cHi = cLo; sLo = nan(rowsW,p); sHi = sLo;
    B = options.NumSimulations;
    n = e.N;
    if n==0 || p==0, return; end
    [scanDraws,effectDraws] = standardDraws(e,B,options.Seed);
    % Bytes per channel and draw: the draws and about five n-row
    % temporaries in pairMoments, the mask sums and targets, the signed
    % and constrained solutions, and the scope values with their sort.
    perColumn = 8*(6*n+2*numel(e.Design.Groups)+4*k+2*rowsW);
    block = max(1,floor(options.MaxMemoryMB*2^20/(B*perColumn)));
    tail = (1-options.Confidence)/2;
    for first = 1:block:p
        cols = first:min(first+block-1,p);
        c = numel(cols);
        root = sqrt(V(:,cols));
        draws = zeros(n,c,B);
        for b = 1:B
            y = scanDraws(:,b).*root(1,:);
            for j = 1:k-1
                z = effectDraws{j}(:,b);
                y = y+z(e.Id(:,j)).*root(j+1,:);
            end
            draws(:,:,b) = y;
        end
        simulated = patworks.validation.internal.fitComponents(e.Design, ...
            patworks.validation.internal.pairMoments(e.Design,reshape(draws,n,c*B)));
        clear draws
        scope = reshape(e.W*simulated,rowsW,c,B);
        simulated = reshape(simulated,k,c,B);
        component = quantile(simulated,[tail,1-tail],3);
        scope = quantile(scope,[tail,1-tail],3);
        values = V(:,cols);
        invalid = ~e.ComponentEstimable(:) | ~(values>0);
        lower = component(:,:,1); upper = component(:,:,2);
        lower(invalid) = NaN; upper(invalid) = NaN;
        cLo(:,cols) = sqrt(lower); cHi(:,cols) = sqrt(upper);
        invalid = ~e.ScopeEstimable | ~(e.W*values>0);
        lower = scope(:,:,1); upper = scope(:,:,2);
        lower(invalid) = NaN; upper(invalid) = NaN;
        sLo(:,cols) = sqrt(lower); sHi(:,cols) = sqrt(upper);
    end
end

function [scanDraws,effectDraws] = standardDraws(e,B,seed)
    % The standard normals of bootstrapColumn, in its order: per draw, one
    % scan error per row, then one effect per ID of each factor.
    stream = RandStream('mt19937ar','Seed',seed);
    f = numel(e.Groups)-1;
    scanDraws = zeros(e.N,B);
    effectDraws = cell(1,f);
    for j = 1:f
        effectDraws{j} = zeros(e.Groups(j+1),B);
    end
    for b = 1:B
        scanDraws(:,b) = randn(stream,e.N,1);
        for j = 1:f
            effectDraws{j}(:,b) = randn(stream,e.Groups(j+1),1);
        end
    end
end

function a = averagingCheck(Y,rows,id,level,scanVariance,scanEstimable,scans)
    % Pooled variance of means of consecutive blocks of m rescans within
    % cells of identical material and factor IDs, against s2_scan/m.
    [~,~,group] = unique([level,id],'rows');
    [~,order] = sortrows([group,rows.Order,rows.OriginalRow]);
    group = group(order); Y = Y(order,:);
    counts = accumarray(group,1);
    first = cumsum([1;counts(1:end-1)]);
    q = size(Y,2);
    a = struct('Scans',num2cell(scans(:)),'Cells',0,'Blocks',0,'DF',0, ...
        'Observed',nan(1,q),'Projected',nan(1,q));
    for t = 1:numel(scans)
        m = scans(t);
        ss = zeros(1,q); df = 0; blocks = 0; cells = 0;
        for c = find(counts>=2*m)'
            K = floor(counts(c)/m);
            block = Y(first(c)-1+(1:K*m),:);
            means = squeeze(mean(reshape(block,m,K,q),1));
            means = reshape(means,K,q);
            ss = ss+sum((means-mean(means,1)).^2,1);
            df = df+K-1; blocks = blocks+K; cells = cells+1;
        end
        a(t).Cells = cells; a(t).Blocks = blocks; a(t).DF = df;
        if df>0, a(t).Observed = ss/df; end
        if scanEstimable, a(t).Projected = scanVariance/m; end
    end
end

%% ----------------------------------------------------------------- tables
function t = spectralComponents(e,condition,sources,p)
    k = numel(sources);
    V = e.Variance(:,1:p); S = e.Signed(:,1:p);
    meanVariance = mean(V,2);
    share = meanVariance/sum(meanVariance);
    if any(isnan(meanVariance)), share(:) = NaN; end
    t = table(repmat(condition,k,1),sources',e.Groups',e.Varying',e.ComponentEstimable', ...
        V,S,sqrt(V),e.ComponentLower(:,1:p),e.ComponentUpper(:,1:p),S<0,meanVariance,share, ...
        VariableNames=["Condition","Source","Groups","Varying","Estimable","Variance", ...
        "SignedVariance","SD","Lower","Upper","Boundary","MeanVariance","Share"]);
end

function t = spectralPrecision(e,condition,p)
    k = height(e.Labels);
    V = e.Scopes(:,1:p);
    t = [table(repmat(condition,k,1),VariableNames="Condition"),e.Labels, ...
        table(e.ScopeEstimable,scopeTerms(e),V,sqrt(V),e.Lower(:,1:p),e.Upper(:,1:p), ...
        sqrt(mean(V,2)),e.Reasons, ...
        VariableNames=["Estimable","Includes","Variance","SD","Lower","Upper","RMSSD","Reason"])];
end

function text = scopeTerms(e)
    text = strings(size(e.W,1),1);
    for r = 1:size(e.W,1)
        parts = strings(0,1);
        for s = find(e.W(r,:)>0)
            if abs(e.W(r,s)-1)<1e-12
                parts(end+1) = e.Sources(s); %#ok<AGROW>
            else
                parts(end+1) = e.Sources(s)+"/"+round(1/e.W(r,s)); %#ok<AGROW>
            end
        end
        text(r) = strjoin(parts," + ");
    end
end

function t = responseComponents(e,condition,sources,column,name)
    k = numel(sources);
    v = e.Variance(:,column);
    t = table(repmat(condition,k,1),repmat(name,k,1),sources',e.Groups',e.ComponentEstimable', ...
        v,e.Signed(:,column),sqrt(v),e.ComponentLower(:,column),e.ComponentUpper(:,column), ...
        e.Signed(:,column)<0,VariableNames=["Condition","Response","Source","Groups","Estimable", ...
        "Variance","SignedVariance","SD","Lower","Upper","Boundary"]);
end

function t = responsePrecision(e,condition,column,name)
    k = height(e.Labels);
    v = e.Scopes(:,column);
    t = [table(repmat(condition,k,1),repmat(name,k,1),VariableNames=["Condition","Response"]),e.Labels, ...
        table(e.ScopeEstimable,scopeTerms(e),v,sqrt(v),e.Lower(:,column),e.Upper(:,column),e.Reasons, ...
        VariableNames=["Estimable","Includes","Variance","SD","Lower","Upper","Reason"])];
end

function t = averagingRows(e,condition,columns,name,spectral)
    a = e.Averaging;
    k = numel(a);
    observed = nan(k,1); projected = observed;
    for i = 1:k
        observed(i) = mean(a(i).Observed(columns));
        projected(i) = mean(a(i).Projected(columns));
    end
    t = table(repmat(condition,k,1),repmat(name,k,1),[a.Scans]',[a.Cells]',[a.Blocks]',[a.DF]', ...
        observed,projected,observed./projected,VariableNames=["Condition","Quantity","Scans", ...
        "Cells","Blocks","DF","ObservedVariance","ProjectedVariance","Ratio"]);
    if spectral
        t = renamevars(t,["ObservedVariance","ProjectedVariance"],["ObservedMeanVariance","ProjectedMeanVariance"]);
    end
end

function [spectral,response] = conditionContrasts(X,P,used,factors,conditions,baseline,options,sources,p,responseNames)
    % Each condition minus the baseline, on the materials measured in both.
    spectral = table(); response = table();
    q = size(P,2);
    for c = conditions(conditions~=baseline)'
        inBase = used.Condition==baseline; inOther = used.Condition==c;
        common = intersect(used.Material(inBase),used.Material(inOther));
        dropped = numel(setxor(unique(used.Material(inBase)),unique(used.Material(inOther))));
        keepBase = inBase & ismember(used.Material,common);
        keepOther = inOther & ismember(used.Material,common);
        k = numel(sources);
        if isempty(common)
            dB = nan(k,p+q); dS = dB; est = false(k,1);
        else
            local = options; local.NumSimulations = 0;
            a = estimateCondition(X(used.OriginalRow(keepBase),:),P(keepBase,:),used(keepBase,:),factors,local);
            b = estimateCondition(X(used.OriginalRow(keepOther),:),P(keepOther,:),used(keepOther,:),factors,local);
            dB = b.Variance-a.Variance; dS = b.Signed-a.Signed;
            est = (a.ComponentEstimable & b.ComponentEstimable)';
        end
        spectral = [spectral;table(repmat(baseline,k,1),repmat(c,k,1),sources', ...
            repmat(numel(common),k,1),repmat(dropped,k,1),est,dS(:,1:p),dB(:,1:p), ...
            mean(dS(:,1:p),2),mean(dB(:,1:p),2),VariableNames=["Baseline","Condition","Source", ...
            "Materials","UnmatchedMaterials","Estimable","SignedDifference","Difference", ...
            "MeanSignedDifference","MeanDifference"])]; %#ok<AGROW>
        for r = 1:q
            response = [response;table(repmat(baseline,k,1),repmat(c,k,1),repmat(responseNames(r),k,1), ...
                sources',repmat(numel(common),k,1),est,dS(:,p+r),dB(:,p+r), ...
                VariableNames=["Baseline","Condition","Response","Source","Materials","Estimable", ...
                "SignedDifference","Difference"])]; %#ok<AGROW>
        end
    end
end

%% ------------------------------------------------------------ by material
function by = materialBreakdown(X,P,used,factors,conditions,options,sources,p,responseNames)
    % The estimator of each condition, run on each material's scans alone.
    by = struct('Components',table(),'Precision',table(), ...
        'Response',struct('Components',table(),'Precision',table()),'Homogeneity',table());
    if ~options.ByMaterial, return; end
    q = numel(responseNames);
    for c = 1:numel(conditions)
        inCondition = used.Condition==conditions(c);
        materials = unique(used.Material(inCondition),'stable');
        estimates = cell(numel(materials),1);
        for m = 1:numel(materials)
            rows = inCondition & used.Material==materials(m);
            e = estimateCondition(X(used.OriginalRow(rows),:),P(rows,:),used(rows,:),factors,options);
            estimates{m} = e;
            by.Components = [by.Components;withMaterial(spectralComponents(e,conditions(c),sources,p),materials(m))];
            by.Precision = [by.Precision;withMaterial(spectralPrecision(e,conditions(c),p),materials(m))];
            for r = 1:q
                by.Response.Components = [by.Response.Components; ...
                    withMaterial(responseComponents(e,conditions(c),sources,p+r,responseNames(r)),materials(m))];
                by.Response.Precision = [by.Response.Precision; ...
                    withMaterial(responsePrecision(e,conditions(c),p+r,responseNames(r)),materials(m))];
            end
        end
        by.Homogeneity = [by.Homogeneity;homogeneity(estimates,materials,conditions(c),sources,p,responseNames)];
    end
end

function t = withMaterial(t,material)
    % Insert the Material column after Condition.
    t = [t(:,1),table(repmat(material,height(t),1),VariableNames="Material"),t(:,2:end)];
end

function t = homogeneity(estimates,materials,condition,sources,p,responseNames)
    % Largest and smallest material variance per source and quantity.
    k = numel(sources); count = numel(materials);
    quantities = ["Mean over channels",responseNames];
    t = table();
    for r = 1:numel(quantities)
        values = nan(k,count); lower = values; upper = values;
        spectra = cell(1,count);
        for m = 1:count
            e = estimates{m};
            if r==1
                spectra{m} = e.Variance(:,1:p);
                values(:,m) = mean(spectra{m},2);
            else
                column = p+r-1;
                values(:,m) = e.Variance(:,column);
                lower(:,m) = e.ComponentLower(:,column);
                upper(:,m) = e.ComponentUpper(:,column);
            end
        end
        for s = 1:k
            finite = find(isfinite(values(s,:)));
            largest = ""; smallest = ""; high = NaN; low = NaN; ratio = NaN;
            channelRatio = NaN; check = "not tested";
            if numel(finite)>=2
                [high,i] = max(values(s,finite)); [low,j] = min(values(s,finite));
                i = finite(i); j = finite(j);
                largest = materials(i); smallest = materials(j);
                ratio = high/low;
                if high==0, ratio = 1; end
                if r==1
                    channels = zeros(numel(finite),p);
                    for m = 1:numel(finite)
                        channels(m,:) = spectra{finite(m)}(s,:);
                    end
                    perChannel = max(channels,[],1)./min(channels,[],1);
                    perChannel(max(channels,[],1)==0) = 1;
                    channelRatio = median(perChannel);
                elseif isfinite(lower(s,i)) && isfinite(upper(s,j))
                    check = "consistent";
                    if lower(s,i)>upper(s,j), check = "different"; end
                end
            end
            t = [t;table(condition,quantities(r),sources(s),numel(finite),largest,high,smallest,low, ...
                ratio,channelRatio,check,VariableNames=["Condition","Quantity","Source","Materials", ...
                "LargestMaterial","LargestVariance","SmallestMaterial","SmallestVariance","Ratio", ...
                "MedianChannelRatio","Check"])]; %#ok<AGROW>
        end
    end
end

%% --------------------------------------------------------------- planning
function [plan,advice] = planning(estimates,conditions,p,responseNames,options)
    plan = table(); advice = table();
    q = numel(responseNames);
    if q>0
        quantities = responseNames;
    else
        quantities = "RMS over channels";
    end
    target = options.TargetSD; cost = options.Cost;
    for c = 1:numel(conditions)
        e = estimates{c};
        rows = e.Labels.Scope==options.Scope;
        W = e.W(rows,:); labels = e.Labels(rows,:);
        estimable = e.ScopeEstimable(rows);
        floorW = W; floorW(:,1) = 0;
        % The floor and the scan share need the scan term on its own: with
        % one scan per preparation, scan and preparation are aliased and
        % only their sum is estimable (NNLS would put it all on one).
        floorEstimable = estimable & vecnorm(floorW-floorW*e.Projector,2,2)<1e-8;
        scanEstimable = e.ComponentEstimable(1);
        for r = 1:numel(quantities)
            if q>0
                column = p+r;
                v = e.V(:,column);
                lower = e.Lower(rows,column); upper = e.Upper(rows,column);
            else
                v = mean(e.V(:,1:p),2);
                lower = nan(nnz(rows),1); upper = lower;
            end
            total = W*v; total(~estimable) = NaN;
            floorValue = floorW*v; floorValue(~floorEstimable) = NaN;
            share = (W(:,1)*v(1))./total;
            if ~scanEstimable, share(:) = NaN; end
            sd = sqrt(total);
            designCost = labels.Preparations.*(cost(1)+labels.Scans*cost(2));
            meets = sd<=target; meets(isnan(sd) | isnan(target)) = false;
            meetsUpper = upper<=target; meetsUpper(isnan(upper) | isnan(target)) = false;
            block = [table(repmat(conditions(c),height(labels),1),repmat(quantities(r),height(labels),1), ...
                VariableNames=["Condition","Quantity"]),labels, ...
                table(estimable,sd,lower,upper,share,sqrt(floorValue),designCost,meets,meetsUpper,e.Reasons(rows), ...
                VariableNames=["Estimable","SD","Lower","Upper","ScanShare","FloorSD","Cost", ...
                "MeetsTarget","MeetsTargetUpper","Reason"])];
            plan = [plan;block]; %#ok<AGROW>
            advice = [advice;recommend(block,v,e,options,conditions(c),quantities(r))]; %#ok<AGROW>
        end
    end
end

function t = recommend(block,v,e,options,condition,quantity)
    target = options.TargetSD; cost = options.Cost;
    one = block(block.Preparations==1,:);
    single = one.SD(one.Scans==1);
    best = one.SD(end); bestScans = one.Scans(end);
    floorSD = one.FloorSD(1);
    share = one.ScanShare(one.Scans==1);
    prepIndex = find(e.Sources=="Preparation",1);
    optimal = NaN;
    scanEstimable = e.ComponentEstimable(1);
    if all(isfinite(cost)) && ~isempty(prepIndex) && all(e.ComponentEstimable([1 prepIndex]))
        optimal = sqrt(v(1)*cost(1)/(v(prepIndex)*cost(2)));
    end
    firstScans = NaN; required = NaN; suggested = ""; basis = "";
    if isfinite(target)
        hit = find(one.MeetsTarget,1);
        if ~isempty(hit), firstScans = one.Scans(hit); end
        if isfinite(floorSD) && isfinite(single) && scanEstimable
            if floorSD<target
                required = ceil(v(1)/(one.Preparations(1)*(target^2-floorSD^2))-1e-9);
                required = max(required,1);
            else
                required = Inf;
            end
        end
        candidates = block(block.MeetsTarget,:);
        if ~isempty(candidates)
            if all(isfinite(cost))
                [~,i] = min(candidates.Cost);
                basis = "lowest cost";
            else
                [~,i] = sortrows([candidates.Preparations.*candidates.Scans,candidates.Preparations]);
                i = i(1);
                basis = "fewest scans, then fewest preparations";
            end
            suggested = candidates.Preparations(i)+" preparation(s) x "+candidates.Scans(i)+" scan(s)";
        end
    end
    decision = string(decide(one,single,best,bestScans,floorSD,share,target,firstScans,required,suggested,basis,options));
    if isfinite(single) && (~scanEstimable || ~isfinite(floorSD))
        decision = string(aliasedDecision(single,target,suggested,basis));
    end
    t = table(condition,quantity,options.Scope,target,single,bestScans,best,floorSD,share, ...
        firstScans,required,suggested,basis,optimal,decision,VariableNames=["Condition","Quantity", ...
        "Scope","TargetSD","SingleScanSD","MaxScans","MaxScansSD","FloorSD","ScanShare", ...
        "FirstScansMeetingTarget","RequiredScans","SuggestedDesign","SuggestedBasis", ...
        "OptimalScansPerPreparation","Decision"]);
end

function text = aliasedDecision(single,target,suggested,basis)
    % Scan and preparation terms are not separable: no scan planning.
    text = sprintf(['One scan of one preparation has SD %.4g, but the scan and preparation terms ', ...
        'cannot be separated: supply rescans of a preparation (at least two scans of one ', ...
        'preparation under identical conditions) before planning scans per result.'],single);
    if isfinite(target)
        if single<=target
            text = "Target met by one scan of one preparation. "+text;
        elseif suggested~=""
            text = string(text)+" Tested design that meets the target ("+basis+"): "+suggested+".";
        end
    end
end

function text = decide(one,single,best,bestScans,floorSD,share,target,firstScans,required,suggested,basis,options)
    if ~isfinite(single)
        text = "Not estimable at "+options.Scope+" scope: "+one.Reason(1);
        return
    end
    gain = 100*(1-best/single);
    if ~isfinite(target)
        text = sprintf(['Scan-to-scan variation is %.0f%% of the single-scan variance. ', ...
            '%d scans per preparation give SD %.4g (%.0f%% lower); the floor with more scans is %.4g.'], ...
            100*share,bestScans,best,gain,floorSD);
        return
    end
    if single<=target
        text = "Target met by one scan of one preparation.";
    elseif isfinite(firstScans)
        text = sprintf('More scans help: %d scans per preparation meet the target (SD %.4g).', ...
            firstScans,one.SD(one.Scans==firstScans));
    elseif isfinite(required)
        text = sprintf(['More scans help beyond the tested range: about %d scans per preparation ', ...
            'are needed (floor %.4g).'],required,floorSD);
        if suggested~=""
            text = string(text)+" Tested design that meets the target ("+basis+"): "+suggested+".";
        end
    elseif suggested~=""
        text = sprintf(['More scans of one preparation cannot meet the target (floor %.4g). ', ...
            'Average preparations instead: %s.'],floorSD,suggested);
    else
        text = sprintf(['The target is below the floor of every tested design (one-preparation floor %.4g). ', ...
            'Reduce preparation, sampling or between-occasion variation rather than adding scans.'],floorSD);
    end
end

%% ----------------------------------------------------------------- design
function d = designAudit(estimates,conditions,used,factors,info,options)
    names = ["Scans","Materials",factors+"s","Pairs","Patterns","MaxScansPerCell"];
    k = numel(conditions);
    counts = zeros(k,numel(names));
    sources = table(); notes = strings(0,1);
    for c = 1:k
        e = estimates{c};
        rows = used(used.Condition==conditions(c),:);
        [~,~,group] = unique([e.Level,e.Id],'rows');
        maxCell = max(accumarray(group,1));
        counts(c,:) = [e.N,e.Materials,e.Groups(2:end),e.Pairs,e.Patterns,maxCell];
        notesHere = aliasNotes(e);
        sources = [sources;table(repmat(conditions(c),numel(e.Sources),1),e.Sources',e.Groups', ...
            e.Varying',e.ComponentEstimable',notesHere,VariableNames=["Condition","Source", ...
            "Groups","Varying","Estimable","Note"])]; %#ok<AGROW>
        bad = e.Sources(~e.ComponentEstimable & e.Varying);
        if ~isempty(bad)
            notes(end+1,1) = conditions(c)+": "+strjoin(bad,", ")+ ...
                " cannot be separated. Repeat preparations/scans or cross the affected factors on common material."; %#ok<AGROW>
        end
        if ~ismember("Preparation",factors)
            notes(end+1,1) = conditions(c)+": no Preparation IDs, so rescans and fresh preparations are not separated."; %#ok<AGROW>
        end
        projected = options.ScansPerResult(options.ScansPerResult>maxCell);
        if ~isempty(projected)
            notes(end+1,1) = conditions(c)+": "+strjoin(string(projected),", ")+ ...
                " scans per result exceed the most rescans observed under identical conditions ("+maxCell+ ...
                "); their precision is a projection that assumes independent rescans."; %#ok<AGROW>
        end
        if numel(unique(rows.Material))<2 && e.N>0
            notes(end+1,1) = conditions(c)+": one material only; precision may depend on the material."; %#ok<AGROW>
        end
    end
    d = struct('Counts',[table(conditions,VariableNames="Condition"),array2table(counts,VariableNames=names)], ...
        'Sources',sources,'Notes',notes,'Alignment',info.Alignment,'OrderBasis',info.OrderBasis, ...
        'Factors',factors);
end

function notes = aliasNotes(e)
    % Name the sources whose design columns coincide (cannot be separated).
    k = numel(e.Sources);
    notes = strings(k,1);
    A = e.Design.A;
    for s = 1:k
        if ~e.Varying(s)
            notes(s) = "does not vary within a material";
        elseif isempty(A) || ~any(A(:,s))
            notes(s) = "no pair of scans of one material differs only in this source";
        elseif ~e.ComponentEstimable(s)
            twins = e.Sources(arrayfun(@(j)j~=s && isequal(A(:,j),A(:,s)),1:k));
            if isempty(twins)
                notes(s) = "not separable with this layout";
            else
                notes(s) = "aliased with "+strjoin(twins,", ");
            end
        end
    end
end
