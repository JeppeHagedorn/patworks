function [F, dfNum, dfDen, scale] = mixedContrastTest(fit, C)
    %mixedContrastTest - Joint F test of several contrasts of a mixed-model fit
    %   [F, DFNUM, DFDEN, SCALE] = mixedContrastTest(FIT, C) tests that C*b is
    %   zero for the linearly independent rows of C. FIT is one element of the
    %   output of fitVarianceComponents. F already contains SCALE, the factor
    %   of Kenward and Roger (1997), and is compared with the F distribution on
    %   DFNUM and DFDEN degrees of freedom.
    %
    %   SCALE is 1 for one row, where DFDEN is that of mixedContrast, and in
    %   balanced experiments, where the test is the ANOVA F test.
    %   The published scale and degrees of freedom are chosen so that the mean
    %   of F is right. An F with two or fewer denominator degrees of freedom has
    %   no mean, and near that limit the formulas give scales close to zero and
    %   even negative degrees of freedom. Below 3 degrees of freedom SCALE is
    %   therefore 1 and DFDEN is 2*DFNUM/A2 with the A2 of the paper, which is
    %   exact in balanced experiments. This departs from the paper.
    %
    %   F and DFDEN are NaN when the model explains the response exactly.
    %
    %   References:
    %       Kenward, M.G. and Roger, J.H. (1997). Small sample inference for
    %         fixed effects from restricted maximum likelihood. Biometrics 53,
    %         983-997.
    %
    %   See also kenwardRoger, fitVarianceComponents, mixedContrast
    dfNum = size(C, 1);
    scale = 1;
    if ~fit.Defined
        F = NaN; dfDen = NaN;
        return
    end
    % U spans the tested contrasts of the rotated coefficients.
    [U, T] = qr((C/fit.R).', 0);
    standardized = T.'\(C*fit.Coefficients);
    F = standardized.'*((U.'*fit.Adjusted*U)\standardized)/dfNum;
    parts = numel(fit.Theta);
    traces = zeros(parts, 1);
    slopes = zeros(dfNum, dfNum, parts);
    for k = 1:parts
        slopes(:, :, k) = U.'*fit.Slope(:, :, k)*U;
        traces(k) = trace(slopes(:, :, k));
    end
    A1 = traces.'*fit.W*traces;
    A2 = 0;
    for i = 1:parts
        for j = 1:parts
            A2 = A2 + fit.W(i, j)*sum(slopes(:, :, i).*slopes(:, :, j), 'all');
        end
    end
    dfDen = 2*dfNum/A2;
    if dfNum == 1 || dfDen < 3, return; end

    B = (A1 + 6*A2)/(2*dfNum);
    g = ((dfNum + 1)*A1 - (dfNum + 4)*A2)/((dfNum + 2)*A2);
    denominator = 3*dfNum + 2*(1 - g);
    c1 = g/denominator;
    c2 = (dfNum - g)/denominator;
    c3 = (dfNum + 2 - g)/denominator;
    % The published 4 + (l+2)/(l*rho-1), without its division by t: t is
    % zero at exactly 4 degrees of freedom.
    e = 1 - A2/dfNum;
    t = 1 - c3*B;
    published = 4 + (dfNum + 2)*t/((e/(1 - c2*B))^2*(1 + c1*B) - t);
    if published < 3, return; end
    dfDen = published;
    scale = dfDen*e/(dfDen - 2);
    F = scale*F;
end
