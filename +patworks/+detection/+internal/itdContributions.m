function [C,residual,signed,sv] = itdContributions(X,targets,P,directions,factors)
    %itdContributions - Fit nonnegative target amounts in fixed geometry
    % Remove the free clutter block before fitting overlapping targets jointly.
    net = whiten(targets-(targets*P)*P',directions,factors);
    data = whiten(X-(X*P)*P',directions,factors);
    sv = svd(net,'econ');
    if sv(end) <= max(size(net))*eps(norm(targets,'fro'))
        error('patworks:detection:UnidentifiableTargets', ...
            'A target overlaps the clutter subspace or another target. Reduce clutter rank or revise the library.');
    end
    signed = (net'\data')';
    C = signed;
    if size(targets,1)==1
        C = max(C,0);
    else
        constrained = any(C<0,2);
        if any(constrained)
            C(constrained,:) = patworks.regression.internal.mixtureBlock(net',data(constrained,:)', ...
                true(size(targets,1),1),[],[],1,1e-12,500)';
        end
    end
    residual = data-C*net;
end

function Y = whiten(X,V,f)
    Y = X;
    if ~isempty(f)
        Y = X+((X*V).*(f'-1))*V';
    end
end
