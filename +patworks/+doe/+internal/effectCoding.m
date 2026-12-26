function [matrix, coding] = effectCoding(schema, runs, model, terms, stated)
    %effectCoding - Model matrix in effect coding, if it is the same model
    %   [MATRIX, CODING] = effectCoding(SCHEMA, RUNS, MODEL, TERMS, STATED)
    %   returns the model matrix with CategoryCoding="effect" and CODING
    %   "effect". STATED is the matrix of the same terms in treatment coding,
    %   with full column rank.
    %
    %   Both codings describe the same model as long as every product with a
    %   category comes with its lower-order terms. Explicit terms can leave
    %   those out. MATRIX is then STATED and CODING "treatment".
    %
    %   See also patworks.doe.modelMatrix, patworks.doe.aliasMatrix, termSumsOfSquares
    matrix = patworks.doe.modelMatrix(schema, runs, Model=model, Terms=terms, ...
        CategoryCoding="effect");
    coding = "effect";
    [basis, ~] = qr(stated, "econ");
    outside = matrix - basis*(basis.'*matrix);
    if rank(matrix) < size(matrix, 2) || norm(outside, "fro") > 1e-8*norm(matrix, "fro")
        matrix = stated;
        coding = "treatment";
    end
end
