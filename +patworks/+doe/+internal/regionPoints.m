function region = regionPoints(schema, constraint)
    %regionPoints - Settings that cover the region of a factor schema
    %   REGION = regionPoints(SCHEMA, CONSTRAINT) returns coded settings (see
    %   FactorSchema.encode) that CONSTRAINT allows: a function handle that maps
    %   a table of settings to one logical value per row, or [] for none.
    %       Grid      - three levels per continuous factor, every label, and the
    %                   corners or the lattice of a mixture (see candidateGrid);
    %                   no rows when that would be more than 20000 settings
    %       Sample    - settings of predictionRegion: 2000 to 20000 that are
    %                   spread evenly over the region
    %       IsUniform - true when Sample is such an even spread. False when the
    %                   constraint or the bounds of a mixture leave too little
    %                   of the region to sample; Sample then repeats a grid, or
    %                   has no rows
    %   The settings are the same on every call. They serve to start a search
    %   (directSearch) and to measure the share of the region with some property.
    %
    %   Error: patworks:doe:Constraint when CONSTRAINT is no function handle or
    %   returns another shape.
    %
    %   See also predictionRegion, candidateGrid, directSearch
    if ~isempty(constraint) && ~isa(constraint, 'function_handle')
        error('patworks:doe:Constraint', 'ConstraintFcn must be a function handle.');
    end
    % The grid comes first: predictionRegion passes over a failing callback.
    crossed = patworks.doe.internal.candidateGrid(schema, 3, true, 20000, "auto");
    crossed = crossed(patworks.doe.internal.feasibleRuns(constraint, crossed), :);
    % The region does not depend on a model; the intercept alone is cheapest.
    basis = patworks.doe.internal.modelBasis(schema);
    described = patworks.doe.internal.predictionRegion(schema, ...
        struct('Terms', zeros(1, numel(basis.Names))), ConstraintFcn=constraint, Sample=true);
    region = struct('Grid', codesOf(schema, crossed), ...
        'Sample', codesOf(schema, described.Settings), ...
        'IsUniform', described.Source == "sampled");
end

function coded = codesOf(schema, settings)
    coded = zeros(0, numel(schema.Names));
    if ~isempty(settings), coded = table2array(schema.encode(settings)); end
end
