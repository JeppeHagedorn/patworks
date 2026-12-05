function [summary,levels] = agreementStudy(reports,condition,options)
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
        bias = mean(err); levels.Bias(k) = bias;
        levels.RMSE(k) = sqrt(mean(err.^2));
        centered = err-err(1);
        pureSS = pureSS+sum((centered-mean(centered)).^2);
        if nr>1
            levels.SD(k) = std(err);
            if mean(value)~=0, levels.RSDPercent(k) = 100*std(value)/abs(mean(value)); end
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
            clusterSums = accumarray(g,err-bias);
            se = sqrt(m/(m-1)*sum(clusterSums.^2))/nr;
            h = tCritical(options.Confidence,m-1)*se;
            levels.BiasLower(k) = bias-h; levels.BiasUpper(k) = bias+h;
            % One observation per independent unit at this level is
            % required for the individual normal-theory prediction interval.
            if m==nr
                h = tCritical(options.Coverage,nr-1)*std(err)*sqrt(1+1/nr);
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
                lackP = betainc((n-count)/(n-count+(count-2)*lackF),(n-count)/2,(count-2)/2);
            end
        end
    end
    summary = table(condition,n,validLevels,mean(e),sqrt(mean(e.^2)),slope,intercept, ...
        slopeCI(1),slopeCI(2),interceptCI(1),interceptCI(2),ds,di,maxDeparture,lackF,lackP, ...
        VariableNames=["Condition","Reports","Levels","Bias","RMSE","Slope","Intercept", ...
        "SlopeLower","SlopeUpper","InterceptLower","InterceptUpper","DemingSlope","DemingIntercept", ...
        "MaxDeparture","LackOfFitF","LackOfFitP"]);
end

function [slope,intercept,fitted] = fitLine(x,y)
    slope = NaN; intercept = NaN; fitted = nan(size(x));
    if numel(unique(x))<2, return; end
    dx = x-mean(x);
    slope = sum(dx.*(y-mean(y)))/sum(dx.^2);
    intercept = mean(y)-slope*mean(x);
    fitted = mean(y)+slope*dx;
end

function value = tCritical(probability,df)
    b = betaincinv(1-probability,df/2,.5);
    value = sqrt(df*(1-b)/b);
end
