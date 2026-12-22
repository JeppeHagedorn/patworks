function [perOutput,m] = regressionMetric(name,truth,prediction,weights)
    %regressionMetric - One regression metric per column, scale- and offset-stable
    %   V = regressionMetric(NAME, Y, P, W) returns the metric NAME ("mse",
    %   "rmse", "mae", "r2", "sep", "slope", "syx", "rpd" or "rpdsep") of
    %   every column of P
    %   against Y (n-by-m, finite). W is [] (equal weights) or n-by-1
    %   positive weights (drop zero-weight rows first). evaluate and the
    %   vectorised path scorer both call this, so they agree exactly.
    %   The moments come from agreementMoments (binary rescaling and a local
    %   origin), so the results neither overflow nor underflow at extreme
    %   units and a large common offset does not cancel. [V, M] = ... also
    %   returns those moments (M.ReferenceSD and M.RMS or M.ErrorSD are the
    %   two terms of RPD).
    %
    %   RPD = s_y / RMSE and RPDSEP = s_y / SEP, where s_y is the sample SD
    %   of the references: sqrt(sum(w.*(y - ybar).^2) / (1 - sum(w.^2)))
    %   with normalised weights w (sum 1; equal weights give divisor n - 1),
    %   RMSE = sqrt(sum(w.*e.^2)) and SEP the SD of e = p - y with the same
    %   divisor as s_y.
    switch name
        case "r2"
            parts = "reference";
        case "sep"
            parts = "spread";
        case {"slope","syx"}
            parts = "line";
        case "rpd"
            parts = "reference";
        case "rpdsep"
            parts = ["reference","spread"];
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
        case "rpd"
            perOutput = m.RPD;
            perOutput(count<2 | ~(nEff>1)) = NaN;
        case "rpdsep"
            perOutput = m.RPDSEP;
            perOutput(count<2 | ~(nEff>1)) = NaN;
    end
end
