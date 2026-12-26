function reference=classicReference()
    %classicReference - Classical-design reference fixture in fixed shapes
    %   REFERENCE = doetest.classicReference() decodes
    %   tests/fixtures/doe_classic_reference.json. The shapes jsondecode
    %   returns depend on the content (a list of one is a scalar, an empty
    %   list or null is []), so every test reads the fixture through this
    %   function. Fields:
    %     FractionalFactorial - struct column: Generators (string), Values
    %       (runs by factors, -1/+1), Terms, Generator, Chains,
    %       DefiningRelation (string columns), Resolution (Inf: full factorial)
    %     CentralComposite - struct column: NumFactors, Values
    %     BoxBehnken - struct column: NumFactors, NumRuns, Tabulated, Blocks
    %       (blocks by moving factors), Values, and from the paper Design,
    %       BlockSize, CenterPoints, Balanced, VarianceIntercept,
    %       VarianceLinear, VarianceQuadratic, VarianceInteraction,
    %       CovarianceQuadratic (all empty for a size without a table)
    %     BoxBehnkenExample - scalar struct: Values, Y, Coefficients,
    %       CoefficientTolerance, ResidualSumOfSquares
    folder=fullfile(fileparts(fileparts(mfilename('fullpath'))),'fixtures');
    raw=jsondecode(fileread(fullfile(folder,'doe_classic_reference.json')));

    items=entries(raw.FractionalFactorial); fractions=cell(numel(items),1);
    for k=1:numel(items)
        item=items{k}; resolution=double(item.Resolution);
        if resolution==0, resolution=Inf; end     % no defining word
        fractions{k}=struct('Generators',string(item.Generators), ...
            'Values',coded(item.Rows),'Terms',textColumn(item.Terms), ...
            'Generator',textColumn(item.Generator),'Chains',textColumn(item.Chains), ...
            'DefiningRelation',textColumn(item.DefiningRelation),'Resolution',resolution);
    end

    items=entries(raw.CentralComposite); composites=cell(numel(items),1);
    for k=1:numel(items)
        item=items{k};
        composites{k}=struct('NumFactors',double(item.NumFactors),'Values',coded(item.Rows));
    end

    items=entries(raw.BoxBehnken); boxes=cell(numel(items),1);
    for k=1:numel(items)
        item=items{k};
        boxes{k}=struct('NumFactors',double(item.NumFactors),'NumRuns',double(item.NumRuns), ...
            'Tabulated',logical(item.Tabulated),'Blocks',double(item.Blocks), ...
            'Values',coded(item.Rows),'Design',numberColumn(item.Design), ...
            'BlockSize',numberColumn(item.BlockSize), ...
            'CenterPoints',numberColumn(item.CenterPoints), ...
            'Balanced',logical(numberColumn(item.Balanced)), ...
            'VarianceIntercept',numberColumn(item.VarianceIntercept), ...
            'VarianceLinear',numberColumn(item.VarianceLinear), ...
            'VarianceQuadratic',numberColumn(item.VarianceQuadratic), ...
            'VarianceInteraction',numberColumn(item.VarianceInteraction), ...
            'CovarianceQuadratic',numberColumn(item.CovarianceQuadratic));
    end

    example=raw.BoxBehnkenExample;
    reference=struct('FractionalFactorial',vertcat(fractions{:}), ...
        'CentralComposite',vertcat(composites{:}),'BoxBehnken',vertcat(boxes{:}), ...
        'BoxBehnkenExample',struct('Values',coded(example.Rows), ...
        'Y',numberColumn(example.Y),'Coefficients',numberColumn(example.Coefficients), ...
        'CoefficientTolerance',double(example.CoefficientTolerance), ...
        'ResidualSumOfSquares',double(example.ResidualSumOfSquares)));
end
function list=entries(value)
    % Objects with equal keys decode to a struct array, others to a cell.
    if isstruct(value), list=num2cell(reshape(value,[],1)); else, list=reshape(value,[],1); end
end
function values=coded(rows)
    % Rows written as "-0+" to a matrix of -1, 0 and +1.
    characters=char(reshape(string(rows),[],1));
    values=double(characters=='+')-double(characters=='-');
end
function value=textColumn(value)
    % Cell of character vectors, one text or [] to a string column.
    value=reshape(string(value),[],1);
end
function value=numberColumn(value)
    % Scalar, vector or [] (JSON null) to a double column.
    value=reshape(double(value),[],1);
end
