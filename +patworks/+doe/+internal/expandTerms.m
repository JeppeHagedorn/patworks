function matrix=expandTerms(schema,codes,terms,coding)
    %expandTerms - Model matrix from coded settings, without tables
    %   C = expandTerms(SCHEMA,CODES,TERMS) returns what patworks.doe.modelMatrix
    %   returns for the same runs and Terms. CODES is the numeric content of
    %   SCHEMA.encode(RUNS), one row per run and one column per factor of
    %   SCHEMA; TERMS is INFO.Terms of modelMatrix. Use it where many small sets
    %   of settings are evaluated, for example in a search. The inputs are not
    %   checked.
    %
    %   C = expandTerms(SCHEMA,CODES,TERMS,CODING) sets the columns of a
    %   categorical factor, "treatment" (default) or "effect"; see
    %   modelMatrix.
    %
    %   See also modelBasis, patworks.doe.modelMatrix
    if nargin<4, coding="treatment"; end
    about=patworks.doe.internal.modelBasis(schema);
    basis=codes(:,about.Source);
    for column=find(about.Category)
        value=basis(:,column);
        reference=double(value==1)*double(string(coding)=="effect");
        basis(:,column)=double(value==about.Level(column))-reference;
    end
    [q,d]=size(terms); matrix=ones(size(codes,1),q);
    for term=1:q
        for column=1:d
            exponent=terms(term,column);
            if exponent==0, continue; end
            if about.Category(column), exponent=1; end   % a label is present or not
            matrix(:,term)=matrix(:,term).*basis(:,column).^exponent;
        end
    end
end
