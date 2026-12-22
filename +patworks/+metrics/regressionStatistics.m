function result = regressionStatistics(observed,predicted,options)
    %regressionStatistics - Summarize prediction errors per response, cohort and batch
    %   R = patworks.metrics.regressionStatistics(Y, YP) compares observed
    %   values Y with predictions YP (rows = samples, columns = responses) and
    %   returns a table with RMSE, MAE, bias, SEP, Syx, R², slope, intercept,
    %   RPD and the reference SD per response. Use it for the full validation table of a test set or of
    %   cross-validated predictions, optionally per cohort, batch or specimen;
    %   use rmse, sep, ... for a single number.
    %
    %   Options:
    %       Cohorts       - label per row (e.g. "calibration", "test"); one summary
    %                       per cohort (default: all rows are one cohort, "all")
    %       Batches       - batch label per row; adds R.ByBatch
    %       NumBootstraps - resample whole batches within each cohort for
    %                       percentile intervals in R.Intervals (default 0; needs
    %                       Batches)
    %       Confidence    - interval level (default 0.95)
    %       Seed          - seed of the local bootstrap stream (default 2300)
    %       SpecimenIDs   - physical specimen of each row (each row one scan); adds
    %                       statistics of the specimen-mean predictions
    %       ScanIDs       - scan identifier per row, checked for uniqueness per cohort
    %       Conditions    - acquisition condition per row; splits the repeatability
    %                       table (needs SpecimenIDs)
    %       ResponseNames - one name per response (default "Response 1", ...)
    %
    %   Result:
    %       Summary          - one row per cohort and response: Cohort, Response, N,
    %                          MissingPairs, RMSE, MAE, Bias, SEP, Syx, R2, Slope,
    %                          Intercept, RPD, ReferenceSD (NumBatches with
    %                          Batches); RPD is SD/RMSE (its variable
    %                          description says so, and the CSV files of
    %                          writeValidationReport and saved studies
    %                          head the column "RPD (SD/RMSE)")
    %       ByBatch          - the same per cohort, batch and response
    %       Intervals        - bootstrap limits per metric (with NumBootstraps);
    %                          its Metric "RPD" is also SD/RMSE
    %       SpecimenSummary  - statistics of the equally weighted specimen means
    %       SpecimenMeans    - one row per specimen and response
    %       Repeatability    - pooled within-specimen SD (with SpecimenIDs)
    %       Residuals        - YP - Y; also Observed, Predicted, Cohorts, Batches
    %
    %   Notes:
    %       RPD is the sample SD of the references divided by the RMSE, both
    %       on the same valid pairs of each response (SD/RMSE, as the default
    %       of patworks.metrics.rpd); ReferenceSD is that SD (divisor n - 1)
    %       in response units. Bias and residuals are prediction minus reference. SEP divides by
    %       n - 1 and Syx by n - 2; the slope is of predicted on observed. A pair
    %       with NaN in either value is skipped and counted in MissingPairs.
    %       All finite reference values of one specimen must agree. Sums of
    %       squares are formed per response after an exact power-of-two
    %       rescale and about a local origin, so the statistics do not depend
    %       on the units or on a large common offset.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       model = fit(patworks.regression.PLS(NumComponents=5), d.role("calibration"));
    %       test = d.role("test");
    %       cohort = "Instrument " + test.Samples.Instrument;
    %       r = patworks.metrics.regressionStatistics(test.Y, predict(model, test), Cohorts=cohort);
    %       disp(r.Summary)
    %
    %   See also rmse, sep, syx, slope, pairedModelComparison, patworks.plot.predicted
    arguments
        observed {mustBeNumeric,mustBeReal,mustBeNonempty}
        predicted {mustBeNumeric,mustBeReal,mustBeNonempty}
        options.Cohorts = []
        options.Batches = []
        options.SpecimenIDs = []
        options.ScanIDs = []
        options.Conditions = []
        options.ResponseNames = []
        options.NumBootstraps (1,1) double {mustBeInteger,mustBeFinite,mustBeNonnegative} = 0
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = .95
        options.Seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
    end
    if ~ismatrix(observed) || ~isequal(size(observed),size(predicted)) || ...
            issparse(observed) || issparse(predicted) || any(isinf(observed),'all') || any(isinf(predicted),'all')
        error('patworks:metrics:ValidationMatrices', ...
            'Observed and predicted must be matching dense matrices containing finite values or NaNs.');
    end
    observed = double(observed);
    predicted = double(predicted);
    [n,r] = size(observed);
    cohorts = labels(options.Cohorts,n,"Cohorts");
    if isempty(cohorts), cohorts = repmat("all",n,1); end
    batches = labels(options.Batches,n,"Batches");
    specimens = labels(options.SpecimenIDs,n,"SpecimenIDs");
    scanIDs = labels(options.ScanIDs,n,"ScanIDs");
    if ~isempty(scanIDs) && height(unique(table(cohorts,scanIDs),'rows'))~=n
        error('patworks:metrics:DuplicateScans', ...
            'Each cohort must contain at most one prediction per physical ScanID.');
    end
    conditions = labels(options.Conditions,n,"Conditions");
    if ~isempty(conditions) && isempty(specimens)
        error('patworks:metrics:ValidationSpecimens','Conditions require SpecimenIDs.');
    end
    names = labels(options.ResponseNames,r,"ResponseNames");
    if isempty(names), names = "Response "+(1:r)'; end
    if numel(unique(names))~=r
        error('patworks:metrics:ValidationLabels','Response names must be distinct.');
    end
    if options.NumBootstraps==1 || (options.NumBootstraps>0 && isempty(batches))
        error('patworks:metrics:ValidationBootstrap', ...
            'For intervals, supply one batch ID per observation and at least two bootstrap replicates.');
    end

    groups = unique(cohorts,'stable');
    cohortTables = cell(numel(groups),1);
    batchTables = cell(numel(groups),1);
    intervalTables = cell(numel(groups),1);
    stream = RandStream('mt19937ar','Seed',options.Seed);
    metricNames = ["RMSE","MAE","Bias","SEP","Syx","R2","Slope","Intercept","RPD"];
    for g = 1:numel(groups)
        rows = find(cohorts==groups(g));
        y = observed(rows,:);
        p = predicted(rows,:);
        [values,count,sd] = measures(y,p);
        cohortTables{g} = metricTable(groups(g),names,numel(rows),count,values,metricNames,sd);
        if isempty(batches), continue; end
        [batchNames,~,batchIDs] = unique(batches(rows),'stable');
        members = accumarray(batchIDs,(1:numel(rows))',[],@(x){x});
        perBatch = cell(numel(members),1);
        represented = zeros(r,1);
        for b = 1:numel(members)
            idx = members{b};
            [batchValues,batchCount,batchSD] = measures(y(idx,:),p(idx,:));
            represented = represented + (batchCount>0);
            t = metricTable(groups(g),names,numel(idx),batchCount,batchValues,metricNames,batchSD);
            perBatch{b} = addvars(t,repmat(batchNames(b),r,1),'After','Cohort','NewVariableNames','Batch');
        end
        batchTables{g} = vertcat(perBatch{:});
        cohortTables{g}.NumBatches = represented;
        if options.NumBootstraps>0
            intervalTables{g} = clusterIntervals(y,p,members,represented,values, ...
                groups(g),names,metricNames,stream,options.NumBootstraps,options.Confidence);
        end
    end
    result = struct('Summary',vertcat(cohortTables{:}),'ByBatch',table(),'Intervals',table(), ...
        'Observed',observed,'Predicted',predicted,'Residuals',predicted-observed, ...
        'ResponseNames',names,'Cohorts',cohorts,'Batches',batches, ...
        'NumBootstraps',options.NumBootstraps,'Confidence',options.Confidence,'Seed',options.Seed);
    if ~isempty(batches), result.ByBatch = vertcat(batchTables{:}); end
    if options.NumBootstraps>0, result.Intervals = vertcat(intervalTables{:}); end
    result.SpecimenMeans = table();
    result.SpecimenSummary = table();
    result.Repeatability = table();
    if ~isempty(specimens)
        if isempty(conditions), conditions = repmat("all",n,1); end
        [result.SpecimenMeans,result.SpecimenSummary,result.Repeatability] = ...
            specimenStatistics(observed,predicted,cohorts,batches,specimens,conditions,names,metricNames);
    end
end

function [details,summary,repeatability] = specimenStatistics(y,p,cohorts,batches,specimens,conditions,names,metrics)
    % Group within cohort, where the same specimen can have a separate
    % prediction for each independently fitted or evaluated model.
    idTable = table(cohorts,specimens,'VariableNames',{'Cohort','SpecimenID'});
    [ids,~,group] = unique(idTable,'rows','stable');
    members = accumarray(group,(1:numel(group))',[],@(v){v});
    count = zeros(height(ids),numel(names));
    reference = nan(size(count));
    prediction = nan(size(count));
    for i = 1:height(ids)
        rows = members{i};
        observed = y(rows,:);
        ref = patworks.metrics.internal.specimenReference(observed,ids.SpecimenID(i),names);
        estimates = p(rows,:);
        estimates(isnan(observed)) = NaN;
        count(i,:) = sum(~isnan(estimates),1);
        reference(i,:) = ref;
        prediction(i,:) = mean(estimates,1,'omitnan');
    end
    % MATLAB column order here gives a full specimen table per response.
    details = repmat(ids,numel(names),1);
    details.Response = reshape(repelem(names,height(ids)),[],1);
    details.Scans = repmat(cellfun(@numel,members),numel(names),1);
    details.ValidPairs = count(:);
    details.Observed = reference(:);
    details.MeanPrediction = prediction(:);
    details.Residual = prediction(:)-reference(:);
    cohortNames = unique(ids.Cohort,'stable');
    tables = cell(numel(cohortNames),1);
    for c = 1:numel(cohortNames)
        selected = ids.Cohort==cohortNames(c);
        [values,n,sd] = measures(reference(selected,:),prediction(selected,:));
        tables{c} = metricTable(cohortNames(c),names,nnz(selected),n,values,metrics,sd);
    end
    summary = vertcat(tables{:});

    cells = table(cohorts,conditions,specimens,'VariableNames',{'Cohort','Condition','SpecimenID'});
    if ~isempty(batches), cells.Batch = batches; end
    [design,~,unit] = unique(cells,'rows','stable');
    scans = accumarray(unit,(1:numel(unit))',[],@(v){v});
    nScans = zeros(height(design),numel(names));
    deviations = nan(size(p));
    for i = 1:height(design)
        rows = scans{i};
        estimates = p(rows,:);
        estimates(isnan(y(rows,:))) = NaN;
        nScans(i,:) = sum(~isnan(estimates),1);
        deviations(rows,:) = centredDeviations(estimates);
    end
    [strata,~,stratum] = unique(design(:,{'Cohort','Condition'}),'rows','stable');
    tables = cell(height(strata),1);
    for i = 1:height(strata)
        selected = stratum==i;
        counts = nScans(selected,:);
        df = sum(max(counts-1,0),1)';
        % Pool the squared deviations after an exact binary rescale, so the
        % pooled SD stays finite where the sum of squares itself would not.
        d = deviations(ismember(unit,find(selected)),:);
        d(isnan(d)) = 0;
        [~,k] = log2(max(abs(d),[],1));
        scaledSquares = sum(pow2(d,repmat(-k,size(d,1),1)).^2,1);
        ss = pow2(scaledSquares,2*k)';
        sd = nan(size(df));
        rootMean = pow2(sqrt(scaledSquares'./df),k');
        sd(df>0) = rootMean(df>0);
        tables{i} = [repmat(strata(i,:),numel(names),1), ...
            table(names,sum(counts,1)',sum(counts>1,1)',df,ss,sd, ...
            'VariableNames',{'Response','ValidScans','ReplicatedSets', ...
            'DegreesOfFreedom','WithinSumSquares','PooledSD'})];
    end
    repeatability = vertcat(tables{:});
end

function d = centredDeviations(x)
    % Deviations of each column from its mean (NaN entries ignored and kept),
    % formed after an exact power-of-two rescale and about a local origin so
    % that a large common offset does not cancel through a rounded mean.
    valid = ~isnan(x);
    z = x;
    z(~valid) = 0;
    [~,k] = log2(max(abs(z),[],1));
    z = pow2(z,repmat(-k,size(z,1),1));
    [~,first] = max(valid,[],1);
    z = z-z(sub2ind(size(z),first,1:size(z,2)));
    z(~valid) = 0;
    z = z-sum(z,1)./sum(valid,1);
    d = pow2(z,repmat(k,size(z,1),1));
    d(~valid) = NaN;
end

function out = labels(value,n,name)
    if isempty(value), out = strings(0,1); return; end
    if ischar(value) && isrow(value), value = string(value); end
    if ~(isnumeric(value) || islogical(value) || isstring(value) || iscellstr(value) || iscategorical(value)) || ...
            ~isvector(value) || numel(value)~=n || any(ismissing(value),'all') || ...
            (isnumeric(value) && (~isreal(value) || any(~isfinite(value),'all')))
        error('patworks:metrics:ValidationLabels','%s requires one valid label per entry.',name);
    end
    out = string(value(:));
    if any(strlength(strtrim(out))==0) || numel(unique(out))~=numel(unique(value(:)))
        error('patworks:metrics:ValidationLabels','Use nonempty, distinguishable labels for %s.',name);
    end
end

function [values,count,referenceSD] = measures(y,p)
    % Each response has its own valid pairs and its own binary scale; the
    % moments are formed about a local origin (agreementMoments), so the
    % statistics do not overflow, underflow or cancel at extreme units or
    % under a large common offset.
    valid = ~(isnan(y) | isnan(p));
    count = sum(valid,1)';
    m = patworks.metrics.internal.agreementMoments(y,p,valid,["spread","line"]);
    n = count';
    sep = m.ErrorSD;
    sep(n<2) = NaN;
    % Constant references have no identifiable regression slope or R2.
    undefined = m.Constant | n<2;
    slope = m.Slope;
    slope(undefined) = NaN;
    intercept = m.Intercept;
    intercept(undefined) = NaN;
    r2 = m.R2;
    r2(undefined) = NaN;
    syx = m.LineSD;
    syx(n<3 | ~isfinite(slope)) = NaN;
    % RPD (SD/RMSE) and its SD from the same masked moments; NaN below two
    % pairs (agreementMoments has no degrees of freedom left there).
    rpd = m.RPD;
    referenceSD = m.ReferenceSD;
    rpd(n<2) = NaN;
    referenceSD(n<2) = NaN;
    values = [m.RMS',m.MAE',m.Bias',sep',syx',r2',slope',intercept',rpd'];
end

function out = metricTable(cohort,names,total,count,values,metrics,referenceSD)
    out = [table(repmat(cohort,numel(names),1),names,count,total-count, ...
        'VariableNames',{'Cohort','Response','N','MissingPairs'}), ...
        array2table(values,'VariableNames',metrics)];
    out.ReferenceSD = referenceSD(:);
    % Say which denominator RPD uses wherever the table is shown.
    variables = out.Properties.VariableNames;
    descriptions = repmat({''},1,numel(variables));
    descriptions(strcmp(variables,'RPD')) = {'RPD = reference SD / RMSE (SD/RMSE)'};
    descriptions(strcmp(variables,'ReferenceSD')) = {'Sample SD of the references (divisor n - 1)'};
    out.Properties.VariableDescriptions = descriptions;
end

function out = clusterIntervals(y,p,members,represented,point,cohort,names,metrics,stream,B,confidence)
    [nResponses,nMetrics] = size(point);
    draws = nan(nResponses,nMetrics,B);
    if numel(members)>=2 && any(represented>=2)
        for rep = 1:B
            sampled = randi(stream,numel(members),numel(members),1);
            indices = vertcat(members{sampled});
            draws(:,:,rep) = measures(y(indices,:),p(indices,:));
        end
    end
    lower = nan(size(point));
    upper = nan(size(point));
    valid = zeros(size(point));
    tail = (1-confidence)/2;
    for response = 1:nResponses
        for metric = 1:nMetrics
            if represented(response)<2 || ~isfinite(point(response,metric)), continue; end
            samples = reshape(draws(response,metric,:),[],1);
            samples = samples(isfinite(samples));
            valid(response,metric) = numel(samples);
            if numel(samples)>=2
                lower(response,metric) = patworks.outliers.internal.linearPercentile(samples,tail);
                upper(response,metric) = patworks.outliers.internal.linearPercentile(samples,1-tail);
            end
        end
    end
    out = table(repmat(cohort,numel(point),1),repmat(names,nMetrics,1), ...
        repelem(metrics(:),nResponses),point(:),lower(:),upper(:),valid(:), ...
        'VariableNames',{'Cohort','Response','Metric','Estimate','Lower','Upper','ValidReplicates'});
    % The Metric value "RPD" is reference SD / RMSE, as in Summary.
    descriptions = repmat({''},1,width(out));
    descriptions{3} = 'Metric of the row; RPD = reference SD / RMSE (SD/RMSE)';
    out.Properties.VariableDescriptions = descriptions;
end
