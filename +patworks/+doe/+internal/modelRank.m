function [count, tolerance, values] = modelRank(matrix, schema)
    %modelRank - Number of model terms that a set of runs can estimate
    %   [COUNT, TOLERANCE, VALUES] = modelRank(MATRIX, SCHEMA) returns the
    %   rank of the model matrix MATRIX (runs by terms, from modelMatrix), the
    %   singular values VALUES of MATRIX and the largest value TOLERANCE that
    %   counts as zero. Every part of the package that decides whether runs can
    %   estimate a model uses this rule, so the parts agree.
    %
    %   TOLERANCE is the larger of
    %     - the usual limit, max(size(MATRIX))*eps(max([VALUES; 1])), and
    %     - the rounding of the coded settings. A physical setting x is stored
    %       to within eps(x), so its coded value 2*(x-low)/(high-low)-1 is only
    %       known to about u = eps(max(abs([low high])))/(high-low). The limit
    %       4*sqrt(numel(MATRIX))*u bounds the change of a singular value when
    %       every entry is off by 4*u.
    %
    %   The second limit matters when the bounds are narrow against their
    %   distance from zero. With bounds [300 310] an exactly singular plan has
    %   a smallest singular value near 1e-14, above the usual limit, and would
    %   pass as estimable. Mixture parts and categories are not rescaled and
    %   add nothing, so narrow mixture bounds keep the usual limit.
    %
    %   See also planDiagnostics, exchangeDesign, patworks.doe.modelMatrix
    values = svd(matrix);
    tolerance = max(size(matrix))*eps(max([values; 1]));
    bounds = schema.Bounds(schema.Types == "continuous", :);
    if ~isempty(bounds)
        rounding = max(eps(max(abs(bounds), [], 2))./diff(bounds, 1, 2));
        tolerance = max(tolerance, 4*sqrt(numel(matrix))*rounding);
    end
    count = sum(values > tolerance);
end
