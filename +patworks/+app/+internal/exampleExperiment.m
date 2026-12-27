function example = exampleExperiment()
    %exampleExperiment - The simulated experiment of the DOE windows opened without data
    %   EXAMPLE = patworks.app.internal.exampleExperiment() returns a planned
    %   experiment with its 17 results: a face-centred composite plan for the
    %   temperature, pH and time of a reaction, with the yield and an
    %   impurity (both in %). The results are simulated.
    %
    %   EXAMPLE is a struct with
    %       Plan          - the plan of patworks.doe.design
    %       Results       - table RunID, Yield, Impurity in standard order, in
    %                       the form of patworks.doe.joinResults
    %       ResponseUnits - one unit per response
    %       Goals, Limits - goals to open with: the yield as high as possible
    %                       and at least 85 %, the impurity at most 1.3 %
    %       Code          - string row, the lines that make the variables plan
    %                       and results from public functions
    %
    %   The results are stored with the coded setting of their run, so they
    %   follow the plan whatever its row order is.
    %
    %   See also patworks.app.ResponseSurface, patworks.doe.design
    factors = patworks.doe.FactorSchema(["Temperature" "pH" "Time"], ...
        Bounds=[40 80; 5 8; 10 60], Units=["degC" "" "min"]);
    plan = patworks.doe.design(factors, Family="central-composite", CenterPoints=3, ...
        Model="quadratic", Seed=2300);

    % Coded temperature, pH and time, then yield and impurity. The last three
    % rows are the centre runs.
    data = [ ...
        -1 -1 -1  65.0  0.82
         1 -1 -1  78.4  1.30
        -1  1 -1  68.7  0.97
         1  1 -1  77.2  1.64
        -1 -1  1  75.8  0.95
         1 -1  1  79.8  2.70
        -1  1  1  81.8  1.13
         1  1  1  81.9  3.31
        -1  0  0  79.8  0.72
         1  0  0  84.5  2.05
         0 -1  0  83.4  1.11
         0  1  0  85.1  1.66
         0  0 -1  82.2  0.68
         0  0  1  90.1  1.57
         0  0  0  87.0  1.19
         0  0  0  88.3  1.15
         0  0  0  87.5  0.98];
    coded = round(plan.CodedRuns{:, :});
    values = zeros(size(data, 1), 2);
    unused = true(size(data, 1), 1);
    for k = 1:size(coded, 1)
        row = find(unused & all(data(:, 1:3) == coded(k, :), 2), 1);
        values(k, :) = data(row, 4:5);
        unused(row) = false;
    end
    results = table(plan.RunIDs, values(:, 1), values(:, 2), ...
        VariableNames=["RunID" "Yield" "Impurity"]);

    yieldText = "[" + strjoin(compose("%.1f", values(:, 1)), "; ") + "]";
    impurityText = "[" + strjoin(compose("%.2f", values(:, 2)), "; ") + "]";
    code = [ ...
        "% Simulated example: replace with your own plan and measurements", ...
        "factors = patworks.doe.FactorSchema([""Temperature"" ""pH"" ""Time""], ...", ...
        "    Bounds=[40 80; 5 8; 10 60], Units=[""degC"" """" ""min""]);", ...
        "plan = patworks.doe.design(factors, Family=""central-composite"", CenterPoints=3, ...", ...
        "    Model=""quadratic"", Seed=2300);", ...
        "results = table(plan.RunIDs, ...", ...
        "    " + yieldText + ", ...", ...
        "    " + impurityText + ", ...", ...
        "    VariableNames=[""RunID"" ""Yield"" ""Impurity""]);"];
    example = struct('Plan', plan, 'Results', results, 'ResponseUnits', ["%" "%"], ...
        'Goals', ["maximize" "limit"], 'Limits', [85 Inf; -Inf 1.3], 'Code', code);
end
