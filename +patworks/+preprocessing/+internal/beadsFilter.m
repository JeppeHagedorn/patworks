function [factor,c] = beadsFilter(model)
    n = model.NumFeaturesIn+2*model.FittedPadding;
    d = model.FilterOrder;
    b = 1;
    s = 1;
    for j=1:d
        b = conv(b,[-1 2 -1]);
        s = conv(s,[1 2 1]);
    end
    angle = 2*pi*model.Cutoff;
    c = ((1-cos(angle))/(1+cos(angle)))^d * s;
    A = spdiags(repmat(b+c,n,1),-d:d,n,n);
    [factor,status] = chol(A,'lower');
    if status~=0
        error('patworks:preprocessing:BEADSConvergence','The BEADS filter cannot be factored.');
    end
end
