function m = agreementMoments(truth,prediction,weights,parts)
    %agreementMoments - Scale- and offset-stable moments of prediction errors
    %   M = agreementMoments(Y, P, W, PARTS) summarises, column by column,
    %   the agreement of predictions P with references Y (n-by-m doubles,
    %   finite wherever a row counts). W selects and weights the rows:
    %       []          every row, equal weights
    %       logical     n-by-m mask: rows that count in each column (equal
    %                   weights; excluded entries may hold NaN)
    %       numeric     n-by-1 nonnegative weights with a positive sum
    %                   (zero-weight rows are ignored)
    %   PARTS is a string array with any of "spread" (ErrorSD), "reference"
    %   (ReferenceSpread, ReferenceSD, R2, RPD; with "spread" also RPDSEP)
    %   and "line" (Slope, Intercept, LineSD; implies "reference"). The
    %   error moments are always returned.
    %
    %   Every quantity is formed in a binary-rescaled frame. A column is
    %   multiplied by 2^-k (pow2, exact) so its largest magnitude lies in
    %   [0.5, 1); before centring it is shifted to a local origin (its first
    %   counted value) and rescaled again. Squares and cross-products then
    %   neither overflow nor underflow, a large common offset does not
    %   cancel through a rounded mean, and results return to data units
    %   with exact pow2. Y, P and the errors P - Y keep separate exponents
    %   per column, so responses of very different scales stay exact. The
    %   line of P on Y is fitted through the errors E = P - Y (slope 1 plus
    %   the slope of E on Y) where max|E| <= max|P - P0| (the rounding of
    %   E is then the smaller error), which avoids cancellation when P
    %   tracks Y; otherwise on P directly (P shrunk towards a constant, in
    %   much smaller units, or carrying a bias large against its spread).
    %
    %   Fields (1-by-m): Count, EffectiveCount, Bias (mean of P - Y), MSE,
    %   RMS (root mean square error), MAE, AllExact (P == Y on every counted
    %   row), Constant (counted references all equal); "spread": ErrorSD (SD
    %   of P - Y with divisor n - 1, weighted: nEff/(nEff - 1)); "reference":
    %   ReferenceSpread (root mean square of Y about its mean), ReferenceSD
    %   (sample SD of Y, the same n - 1 or nEff/(nEff - 1) convention as
    %   ErrorSD), R2 (1 - MSE/ReferenceSpread^2), RPD (ReferenceSD/RMS) and,
    %   with "spread", RPDSEP (ReferenceSD/ErrorSD); the two ratios are
    %   formed in the rescaled frames, so they stay finite when Y and the
    %   errors differ by any power of two; "line": Slope and Intercept of P on Y
    %   and LineSD (SD about that line, divisor n - 2 or nEff/(nEff - 2)).
    %   An SD with no degrees of freedom left is NaN (never complex). Means
    %   are weighted; a column with no counted row gives NaN. Callers
    %   apply their own conventions for constant references and small n.
    if nargin<4, parts = strings(1,0); end
    withLine = any(parts=="line");
    withReference = withLine || any(parts=="reference");
    withSpread = any(parts=="spread");
    [n,cols] = size(truth);
    if isempty(weights)
        active = [];
        wn = 1;
        divisor = n;
        count = repmat(n,1,cols);
        effective = count;
        equal = true;
    elseif islogical(weights)
        active = weights;
        wn = double(active);
        count = sum(active,1);
        divisor = count;
        effective = count;
        equal = true;
    else
        w = double(weights(:));
        active = repmat(w>0,1,cols);
        count = repmat(nnz(w>0),1,cols);
        positive = w(w>0);
        equal = isempty(positive) || all(positive==positive(1));
        if equal
            wn = double(w>0);
            divisor = count;
            effective = count;
        else
            wn = w/sum(w);
            divisor = 1;
            effective = repmat(1/sum(wn.^2),1,cols);
        end
    end
    if equal
        dof = @(k) positiveOrNaN(count-k);
    else
        dof = @(k) positiveOrNaN((effective-k)./effective);
    end
    if isempty(active)
        first = ones(1,cols);
    else
        truth(~active) = 0;
        prediction(~active) = 0;
        [~,first] = max(active,[],1); % first counted row (1 if none)
    end
    origin = sub2ind([n cols],first,1:cols);

    m = struct('Count',count,'EffectiveCount',effective);
    m.AllExact = all(prediction==truth,1);
    if isempty(active)
        m.Constant = all(truth==truth(origin),1);
    else
        m.Constant = all(truth==truth(origin) | ~active,1);
    end

    % Errors share one exponent of Y and P so that P - Y rounds once, as in
    % data units; the errors are then rescaled by their own exponent.
    [~,kc] = log2(max(max(abs(truth),[],1),max(abs(prediction),[],1)));
    e = scaleColumns(prediction,-kc)-scaleColumns(truth,-kc);
    [e,ke] = normalise(e);
    kErr = kc+ke;
    squares = sum(wn.*e.^2,1);
    m.Bias = pow2(sum(wn.*e,1)./divisor,kErr);
    m.MSE = pow2(squares./divisor,2*kErr);
    m.RMS = pow2(sqrt(squares./divisor),kErr);
    m.MAE = pow2(sum(wn.*abs(e),1)./divisor,kErr);
    if withSpread || withLine
        [de,kd] = centred(e,active,origin,wn,divisor);
        kDev = kErr+kd;
        if withSpread
            m.ErrorSD = pow2(sqrt(sum(wn.*de.^2,1)./dof(1)),kDev);
        end
    end
    if ~withReference, return; end

    [ys,ky] = normalise(truth);
    [dy,ky2,y0,yMean] = centred(ys,active,origin,wn,divisor);
    kY = ky+ky2;
    syy = sum(wn.*dy.^2,1);
    m.ReferenceSpread = pow2(sqrt(syy./divisor),kY);
    m.R2 = 1-pow2(squares./syy,2*(kErr-kY));
    % Sample SD of the references and the RPD ratios. A ratio is formed
    % from the two rescaled moments and only then returned to data units
    % (pow2), so neither factor overflows or underflows on its own. No
    % degrees of freedom left (n < 2 or nEff <= 1) gives NaN; a zero
    % denominator gives Inf (NaN when the references are constant too).
    sdUnits = sqrt(syy./dof(1));
    m.ReferenceSD = pow2(sdUnits,kY);
    m.RPD = pow2(sdUnits./sqrt(squares./divisor),kY-kErr);
    if withSpread
        m.RPDSEP = pow2(sdUnits./sqrt(sum(wn.*de.^2,1)./dof(1)),kY-kDev);
    end
    if ~withLine, return; end

    % The line of P on Y is fitted in whichever frame has the smaller
    % rounding bound, column by column; slope, intercept and LineSD of a
    % column always come from the same frame.
    %   Error frame: P = Y + E, so the slope is 1 plus the slope of E on Y
    %   and the residuals about the two lines are the same. It avoids the
    %   cancellation in P - slope*Y when P tracks Y, but E = P - Y is
    %   rounded at its own magnitude before centring: absolute error about
    %   eps*max|E| (large when the predictions carry a large bias).
    %   Direct frame: P about its local origin, slope from P on Y and
    %   residuals P - slope*Y: absolute error about eps*max|P - P0|.
    % The error frame is kept where max|E| <= max|P - P0|. With no bias this
    % is about slope >= 1/2; a shrunk P (slope near 0, or P in much smaller
    % units) or a bias that is large against the spread of P selects the
    % direct frame.
    lineDof = dof(2);
    meanY = pow2(y0,ky)+pow2(yMean,kY);
    [ps,kp] = normalise(prediction);
    [dp,kp2,p0,pMean,pMax] = centred(ps,active,origin,wn,divisor);
    kP = kp+kp2;
    errorMax = max(abs(e),[],1);              % in units of 2^kErr
    viaErrors = pow2(errorMax,kErr-kP)<=pMax;  % both in units of 2^kP

    scaledExcess = sum(wn.*dy.*de,1)./syy; % in units of 2^(kDev - kY)
    excess = pow2(scaledExcess,kDev-kY);
    m.Slope = 1+excess;
    m.LineSD = pow2(sqrt(sum(wn.*(de-scaledExcess.*dy).^2,1)./lineDof),kDev);
    m.Intercept = m.Bias-excess.*meanY;

    useDirect = ~viaErrors;
    if any(useDirect)
        scaledDirect = sum(wn.*dy.*dp,1)./syy; % in units of 2^(kP - kY)
        direct = pow2(scaledDirect,kP-kY);
        lineSD = pow2(sqrt(sum(wn.*(dp-scaledDirect.*dy).^2,1)./lineDof),kP);
        meanP = pow2(p0,kp)+pow2(pMean,kP);
        intercept = meanP-direct.*meanY;
        m.Slope(useDirect) = direct(useDirect);
        m.LineSD(useDirect) = lineSD(useDirect);
        m.Intercept(useDirect) = intercept(useDirect);
    end
end

function [x,k] = normalise(x)
    % Exact power-of-two rescale: the largest magnitude per column lies in
    % [0.5, 1) (an all-zero column keeps exponent 0).
    [~,k] = log2(max(abs(x),[],1));
    x = scaleColumns(x,-k);
end

function [d,k,originValue,localMean,localMax] = centred(x,active,origin,wn,divisor)
    % Deviations from the weighted mean, formed about a local origin and
    % rescaled; X has entries of magnitude below one. Returns the deviations
    % in units of 2^k (relative to X), the origin value, the mean of
    % X - origin in those units and the largest |X - origin| (in [0.5, 1)
    % in those units, 0 for a constant column).
    originValue = x(origin);
    local = x-originValue;
    if ~isempty(active), local(~active) = 0; end
    [local,k] = normalise(local);
    localMax = max(abs(local),[],1);
    localMean = sum(wn.*local,1)./divisor;
    d = local-localMean;
end

function d = positiveOrNaN(d)
    % Divisor corrections n - k (or (nEff - k)/nEff): NaN where no degrees
    % of freedom are left, so a standard deviation is never complex.
    d(~(d>0)) = NaN;
end

function y = scaleColumns(x,k)
    y = pow2(x,repmat(k,size(x,1),1));
end
