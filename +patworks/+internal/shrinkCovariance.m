function [factor, applied, logDeterminant] = shrinkCovariance(S, gamma, fallbackScale)
    %shrinkCovariance - Cholesky factor of a shrunk, well-conditioned covariance
    %   [R,G,LD] = shrinkCovariance(S,GAMMA) returns the upper Cholesky
    %   factor R of (1-G)*S + G*(trace(S)/p)*I (Friedman 1989), with G the
    %   smallest value of [GAMMA 1e-10 1e-8 1e-6 1e-4 1e-3 1e-2 0.1 0.5 1]
    %   not below GAMMA for which the factor exists and
    %   (min(diag(R))/max(diag(R)))^2 > 1e-12 (a cheap reciprocal
    %   condition estimate). LD is log(det) of the shrunk covariance.
    %   [...] = shrinkCovariance(S,GAMMA,F) uses F*I as the target when
    %   trace(S) is zero (a class with one sample); I when F is zero too.
    %
    %   See also chol
    if nargin < 3
        fallbackScale = 0;
    end
    p = size(S, 1);
    S = (S + S.') / 2;
    target = trace(S) / max(p, 1);
    if ~(target > 0)
        target = fallbackScale;
    end
    if ~(target > 0)
        target = 1;
    end
    ladder = [gamma, 1e-10, 1e-8, 1e-6, 1e-4, 1e-3, 1e-2, 0.1, 0.5, 1];
    ladder = ladder(ladder >= gamma);
    factor = [];
    applied = 1;
    for g = ladder
        shrunk = (1 - g) * S;
        shrunk(1:p+1:end) = shrunk(1:p+1:end) + g * target;
        [R, flag] = chol(shrunk);
        if flag == 0
            d = abs(diag(R));
            if p == 0 || (min(d) / max(d))^2 > 1e-12
                factor = R;
                applied = g;
                break
            end
        end
    end
    if isempty(factor)
        factor = sqrt(target) * eye(p);
        applied = 1;
    end
    logDeterminant = 2 * sum(log(abs(diag(factor))));
end
