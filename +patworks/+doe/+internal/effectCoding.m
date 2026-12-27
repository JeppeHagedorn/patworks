function [matrix, coding] = effectCoding(schema, runs, model, terms, stated)
    %effectCoding - Model matrix in effect coding, if it is the same model
    %   [MATRIX, CODING] = effectCoding(SCHEMA, RUNS, MODEL, TERMS, STATED)
    %   returns the model matrix with CategoryCoding="effect" and CODING
    %   "effect". STATED is the matrix of the same terms in treatment coding,
    %   with full column rank by the rule of modelRank. Without categorical
    %   factors both are the same matrix.
    %
    %   Both codings describe the same model as long as every product with a
    %   category comes with its lower-order terms. Explicit terms can leave
    %   those out. MATRIX is then STATED and CODING "treatment".
    %
    %   This is the one rule for the columns that ResponseSurfaceModel.analyze,
    %   designPower and aliasMatrix compare. The power is therefore that of the
    %   test that analyze performs.
    %
    %   See also modelRank, termSumsOfSquares, patworks.doe.modelMatrix
    matrix = stated;
    coding = "effect";
    if ~any(schema.Types == "categorical"), return; end
    effects = patworks.doe.modelMatrix(schema, runs, Model=model, Terms=terms, ...
        CategoryCoding="effect");
    [basis, ~] = qr(stated, "econ");
    outside = effects - basis*(basis.'*effects);
    if patworks.doe.internal.modelRank(effects, schema) == size(effects, 2) && ...
            norm(outside, "fro") <= 1e-8*norm(effects, "fro")
        matrix = effects;
    else
        coding = "treatment";
    end
end
