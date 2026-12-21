function [summary,levels] = agreementStudy(reports,condition,options)
    %agreementStudy - Trueness and agreement statistics of results against references
    %   [SUMMARY,LEVELS] = agreementStudy(REPORTS,CONDITION,OPTIONS) is the
    %   agreement engine of patworks.validation.assessMethodPerformance.
    %   REPORTS is a table with Reference, Result, Error (= Result -
    %   Reference) and IndependentID; rows without a finite Reference and
    %   Result are left out. CONDITION labels the rows of the output.
    %   OPTIONS fields used: IndependentUnit ("" = no independent units),
    %   Confidence, Coverage, ErrorLimit, VarianceRatio (see the
    %   assessMethodPerformance help).
    %   SUMMARY (one row): reports, levels, overall bias and RMSE, the
    %   least-squares line Result = Intercept + Slope*Reference with
    %   cluster-robust intervals, the Deming line, the largest level
    %   departure from the line and the lack-of-fit F test.
    %   LEVELS (one row per reference level): counts, bias with a
    %   cluster-robust interval, recovery, RMSE, SD, RSD, a prediction
    %   interval for one future error, the fraction within ErrorLimit and
    %   the departure of the level mean from the fitted line.
    %
    %   Methods:
    %       - Interval of the slope and intercept: cluster-robust (sandwich)
    %         covariance with the CR1 small-sample factor
    %         m/(m-1)*(n-1)/(n-k), k = 2, and t with m-1 degrees of freedom
    %         (m independent units; Cameron & Miller 2015).
    %       - Deming regression with error-variance ratio lambda =
    %         var(error of Result)/var(error of Reference) (VarianceRatio),
    %         closed form below (Deming 1943; Linnet 1993).
    %       - Lack of fit: F = [sum_k n_k*Departure_k^2/(L-2)] /
    %         [pure-error SS/(n-L)] over L levels, upper-tail p from the
    %         regularized incomplete beta function (the F distribution).
    %
    %   References:
    %       Cameron, A.C., Miller, D.L. (2015). A practitioner's guide to
    %       cluster-robust inference. Journal of Human Resources 50, 317-372.
    %       Deming, W.E. (1943). Statistical Adjustment of Data. Wiley.
    %       Linnet, K. (1993). Evaluation of regression procedures for
    %       methods comparison studies. Clinical Chemistry 39, 424-432.
    eligible = isfinite(reports.Reference) & isfinite(reports.Result);
    data = reports(eligible,:);
    x = data.Reference; y = data.Result; e = data.Error;
    n = height(data);
    labels = unique(reports.Reference(isfinite(reports.Reference)));
    validLevels = numel(unique(x));
    independent = options.IndependentUnit~="";
    [slope,intercept,fitted] = fitLine(x,y);
    slopeCI = [NaN NaN]; interceptCI = slopeCI;
    if isfinite(slope) && independent && n>2 && ~any(ismissing(data.IndependentID))
        % Cluster sandwich covariance for the score of each independent
        % unit. Center x for numerical stability, then map back to x=0.
        g = findgroups(data.IndependentID);
        m = max(g);
        if m>=3
            X = [ones(n,1),x-mean(x)];
            score = X.*(y-fitted);
            S = [accumarray(g,score(:,1)),accumarray(g,score(:,2))];
            C = (X'*X)\(S'*S)/(X'*X) * m/(m-1)*(n-1)/(n-2);
            H = [1,-mean(x);0,1];
            se = sqrt(max(0,diag(H*C*H')));
            half = tCritical(options.Confidence,m-1)*se;
            slopeCI = slope+[-1 1]*half(2);
            interceptCI = intercept+[-1 1]*half(1);
        end
    end
    ds = NaN; di = NaN;
    if isfinite(options.VarianceRatio) && isfinite(slope)
        dx = x-mean(x); dy = y-mean(y);
        c = sum(dx.*dy); lambda = options.VarianceRatio;
        if c~=0
            d = sum(dy.^2)-lambda*sum(dx.^2);
            h = hypot(d,2*sqrt(lambda)*c);
            % Deming slope (Syy - lambda*Sxx + sqrt((Syy - lambda*Sxx)^2 +
            % 4*lambda*Sxy^2))/(2*Sxy); for d < 0 the same value is written
            % as 2*lambda*Sxy/(h - d) to avoid cancellation in d + h.
            if d>=0, ds = (d+h)/(2*c); else, ds = 2*lambda*c/(h-d); end
            di = mean(y)-ds*mean(x);
        end
    end
    count = numel(labels);
    levels = table(repmat(condition,count,1),labels,VariableNames=["Condition","Reference"]);
    names = ["AttemptedReports","MissingPairs","Reports","IndependentUnits","Bias","BiasLower","BiasUpper","RecoveryPercent", ...
        "RMSE","SD","RSDPercent","FutureLower","FutureUpper","FractionWithinLimit","Departure"];
    levels(:,names) = array2table(nan(count,numel(names)),VariableNames=names);
    pureSS = 0;
    for k = 1:count
        rows = x==labels(k);
        err = e(rows); value = y(rows); nr = numel(err);
        levels.AttemptedReports(k) = nnz(reports.Reference==labels(k));
        levels.MissingPairs(k) = levels.AttemptedReports(k)-nr;
        levels.Reports(k) = nr;
        if nr==0, continue; end
        % Scale- and offset-stable moments of the errors and results
        % (agreementMoments); the bias is the plain mean.
        errorMoments = patworks.metrics.internal.agreementMoments(zeros(nr,1),err,[],"spread");
        bias = errorMoments.Bias; levels.Bias(k) = bias;
        levels.RMSE(k) = errorMoments.RMS;
        errorSD = NaN;
        if nr>1, errorSD = errorMoments.ErrorSD; end
        % Pure-error SS of this level (errors about their level mean). The
        % SS is shift-invariant; subtracting err(1) first only reduces
        % round-off when the errors share a large offset.
        centered = err-err(1);
        pureSS = pureSS+sum((centered-mean(centered)).^2);
        if nr>1
            levels.SD(k) = errorSD;
            resultMoments = patworks.metrics.internal.agreementMoments(zeros(nr,1),value,[],"spread");
            if resultMoments.Bias~=0
                levels.RSDPercent(k) = 100*resultMoments.ErrorSD/abs(resultMoments.Bias);
            end
        end
        if labels(k)~=0, levels.RecoveryPercent(k) = 100*mean(value)/labels(k); end
        levels.Departure(k) = mean(value-fitted(rows));
        if isfinite(options.ErrorLimit)
            levels.FractionWithinLimit(k) = mean(abs(err)<=options.ErrorLimit);
        end
        if independent && ~any(ismissing(data.IndependentID(rows)))
            g = findgroups(data.IndependentID(rows)); m = max(g);
            levels.IndependentUnits(k) = m;
            if m<2, continue; end
            % Cluster-robust standard error of the level mean (CR1 with one
            % parameter: factor m/(m-1)), t with m-1 degrees of freedom.
            clusterSums = accumarray(g,err-bias);
            se = sqrt(m/(m-1)*sum(clusterSums.^2))/nr;
            h = tCritical(options.Confidence,m-1)*se;
            levels.BiasLower(k) = bias-h; levels.BiasUpper(k) = bias+h;
            % One observation per independent unit at this level is
            % required for the individual normal-theory prediction interval.
            if m==nr
                h = tCritical(options.Coverage,nr-1)*errorSD*sqrt(1+1/nr);
                levels.FutureLower(k) = bias-h; levels.FutureUpper(k) = bias+h;
            end
        end
    end
    maxDeparture = NaN; lackF = NaN; lackP = NaN;
    if validLevels>=3 && validLevels==count
        maxDeparture = max(abs(levels.Departure));
        if independent && n>count && ~any(ismissing(data.IndependentID)) && numel(unique(data.IndependentID))==n
            lackMS = sum(levels.Reports.*levels.Departure.^2)/(count-2);
            pureMS = pureSS/(n-count);
            if pureMS>0
                lackF = lackMS/pureMS;
                % P(F(L-2, n-L) > f) = I_x((n-L)/2, (L-2)/2), x = (n-L)/(n-L+(L-2)*f).
                lackP = betainc((n-count)/(n-count+(count-2)*lackF),(n-count)/2,(count-2)/2);
            end
        end
    end
    overallBias = NaN; overallRMSE = NaN;
    if n>0
        overall = patworks.metrics.internal.agreementMoments(zeros(n,1),e,[]);
        overallBias = overall.Bias; overallRMSE = overall.RMS;
    end
    summary = table(condition,n,validLevels,overallBias,overallRMSE,slope,intercept, ...
        slopeCI(1),slopeCI(2),interceptCI(1),interceptCI(2),ds,di,maxDeparture,lackF,lackP, ...
        VariableNames=["Condition","Reports","Levels","Bias","RMSE","Slope","Intercept", ...
        "SlopeLower","SlopeUpper","InterceptLower","InterceptUpper","DemingSlope","DemingIntercept", ...
        "MaxDeparture","LackOfFitF","LackOfFitP"]);
end

function [slope,intercept,fitted] = fitLine(x,y)
    % Ordinary least-squares line of y on x (NaN with fewer than 2 levels).
    % The slope and intercept come from agreementMoments, so they neither
    % overflow nor cancel at extreme units or under a large offset.
    slope = NaN; intercept = NaN; fitted = nan(size(x));
    if numel(unique(x))<2, return; end
    agreementLine = patworks.metrics.internal.agreementMoments(x,y,[],"line");
    slope = agreementLine.Slope;
    intercept = agreementLine.Intercept;
    fitted = mean(y)+slope*(x-mean(x));
end

function value = tCritical(probability,df)
    % Two-sided Student t critical value t_{(1+P)/2, df} without the
    % Statistics Toolbox: P(|T| > t) = I_x(df/2, 1/2) at x = df/(df + t^2).
    b = betaincinv(1-probability,df/2,.5);
    value = sqrt(df*(1-b)/b);
end
