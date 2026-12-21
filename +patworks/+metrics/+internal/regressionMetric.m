function perOutput = regressionMetric(name,truth,prediction,weights)
    %regressionMetric - One regression metric per column, scale- and offset-stable
    %   V = regressionMetric(NAME, Y, P, W) returns the metric NAME ("mse",
    %   "rmse", "mae", "r2", "sep", "slope" or "syx") of every column of P
    %   against Y (n-by-m, finite). W is [] (equal weights) or n-by-1
    %   positive weights (drop zero-weight rows first). evaluate and the
    %   vectorised path scorer both call this, so they agree exactly.
    %   The moments come from agreementMoments (binary rescaling and a local
    %   origin), so the results neither overflow nor underflow at extreme
    %   units and a large common offset does not cancel.
    switch name
        case "r2"
            parts = "reference";
        case "sep"
            parts = "spread";
        case {"slope","syx"}
            parts = "line";
        otherwise
            parts = strings(1,0);
    end
    m = patworks.metrics.internal.agreementMoments(truth,prediction,weights,parts);
    count = size(truth,1);
    nEff = m.EffectiveCount;
    switch name
        case "mse"
            perOutput = m.MSE;
        case "rmse"
            perOutput = m.RMS;
        case "mae"
            perOutput = m.MAE;
        case "r2"
            if count>1
                perOutput = m.R2;
                % A constant reference: 1 for perfect predictions, else 0.
                perOutput(m.Constant & m.AllExact) = 1;
                perOutput(m.Constant & ~m.AllExact) = 0;
            else
                perOutput = NaN(1,size(truth,2));
            end
        case "sep"
            perOutput = m.ErrorSD;
            perOutput(count<2 | ~(nEff>1)) = NaN;
        case "slope"
            perOutput = m.Slope;
            perOutput(count<2 | m.Constant) = NaN;
        case "syx"
            perOutput = m.LineSD;
            perOutput(count<3 | ~(nEff>2) | m.Constant | ~isfinite(m.Slope)) = NaN;
    end
end
