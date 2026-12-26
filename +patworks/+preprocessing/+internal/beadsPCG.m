function [baseline,signal] = beadsPCG(spectra,model)
    % H=B/A=I-(A-B)/A. Solve in the signal coordinates to avoid the
    % condition number of A on both sides of the normal equations.
    [factor,c] = patworks.preprocessing.internal.beadsFilter(model);
    n = size(spectra,2);
    d = model.FilterOrder;
    C = spdiags(repmat(c,n,1),-d:d,n,n);
    solve = @(z) factor.'\(factor\z);
    high = @(z) z-C*solve(z);
    transposeHigh = @(z) z-solve(C*z);
    normal = @(z) transposeHigh(high(z));
    e = ones(n,1);
    D = [spdiags([-e e],[0 1],n-1,n);spdiags([e -2*e e],0:2,n-2,n)];
    lambda = model.Lambdas;
    penalty = [lambda(2)*ones(n-1,1);lambda(3)*ones(n-2,1)];
    baseline = zeros(size(spectra,1),model.NumFeaturesIn);
    signal = baseline;
    keep = model.FittedPadding+(1:model.NumFeaturesIn);
    for row=1:size(spectra,1)
        y = spectra(row,:).';
        rhs = normal(y)-lambda(1)*(1-model.Asymmetry)/2;
        x = y;
        for iteration=1:model.MaxIterations
            weights = penalty./sqrt((D*x).^2+1e-6);
            diagonal = lambda(1)*(1+model.Asymmetry)/2./max(abs(x),1e-6);
            M = spdiags(diagonal,0,n,n)+D.'*spdiags(weights,0,numel(weights),numel(weights))*D;
            lower = chol(M+speye(n),'lower');
            x = solveSignal(rhs,@(u) M*u+normal(u),lower,M);
        end
        low = C*solve(y-x);
        baseline(row,:) = low(keep).';
        signal(row,:) = x(keep).';
    end
end

function x = solveSignal(rhs,apply,L,M)
    % Solve (M+H'*H)x=rhs with preconditioner M+I. Recheck the true
    % residual to catch stagnation or recurrence drift. It is accepted
    % below 1e-9 relative, or at the rounding level of the system: forming
    % M*x alone has an error of the order eps*norm(|M|*|x|) (Higham 2002,
    % Accuracy and Stability of Numerical Algorithms, Sec. 3.5), which
    % exceeds 1e-9*norm(rhs) for spectra in counts (a few thousand and
    % above) because M has absolute floors of 1e-6. The factor 16 is a margin;
    % residuals of up to about 3 times that level were observed. The exported
    % Python and Java code (io.internal.rowRuntime) applies the same rule.
    x = zeros(size(rhs));
    if all(rhs==0)
        return
    end
    r = rhs;
    normRhs = norm(rhs);
    previous = 0;
    for k=1:max(64,2*numel(r))
        z = L.'\(L\r);
        rz = r.'*z;
        if k==1
            direction = z;
        else
            direction = z+(rz/previous)*direction;
        end
        u = apply(direction);
        curvature = direction.'*u;
        if ~isfinite(rz) || ~isfinite(curvature) || curvature<=0 || rz<=0
            break
        end
        alpha = rz/curvature;
        x = x+alpha*direction;
        r = r-alpha*u;
        if norm(r)<=5e-14*normRhs
            trueResidual = norm(rhs-apply(x));
            if trueResidual<=1e-9*normRhs || ...
                    trueResidual<=16*eps*norm(abs(M)*abs(x))
                return
            end
            break
        end
        previous = rz;
    end
    error('patworks:preprocessing:BEADSConvergence', ...
        'BEADS could not verify the signal solve. Inspect the spectrum and model settings.');
end
