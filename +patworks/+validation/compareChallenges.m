function comparison = compareChallenges(resultA, resultB, options)
    %compareChallenges - Compare two procedures challenged with the same disturbances
    %   C = patworks.validation.compareChallenges(RA, RB) compares two results
    %   of patworks.validation.challengeModel obtained on the same specimens,
    %   disturbance, severity grid, noise draw and assessment rules. A
    %   procedure that does not pass every severity inside the mandatory range
    %   is disqualified, however low its nominal RMSEP and however many other
    %   severities it passes; the qualified procedures are then ordered by
    %   nominal RMSEP. Use it to choose between two calibrations on
    %   robustness first and accuracy second.
    %
    %   Inputs:
    %       RA, RB - results of challengeModel for procedures A and B
    %
    %   Options:
    %       Names - names of the two procedures (default ["A" "B"])
    %
    %   Result (struct):
    %       Procedures  - table, one row per procedure: Procedure, Qualified,
    %                     MandatoryTested, MandatoryPassed,
    %                     FirstMandatoryFailure (the non-pass severity
    %                     closest to nominal, NaN if none), NominalRMSEP,
    %                     NominalCoverage, LowerPassing, UpperPassing, Rank
    %                     (NaN for a disqualified procedure)
    %       BySeverity  - table matched by severity: Severity, StatusA,
    %                     StatusB, CriterionA, CriterionB, CoverageA,
    %                     CoverageB, SilentA, SilentB (silent failed samples)
    %       Recommended - name of the best qualified procedure ("" when none
    %                     qualifies or the qualified ones cannot be ordered)
    %       Decision    - one sentence that states the outcome and why
    %       Rule        - the decision rule
    %
    %   Notes:
    %       The two results must share the data fingerprint and references,
    %       the disturbance and its combination, severity grid, axis, noise,
    %       seed, number of repeats and their quantile, criterion,
    %       limit, mandatory range, coverage rule and confidence;
    %       otherwise patworks:validation:ChallengeMismatch. Their required
    %       channels may differ (they belong to the procedure), and so may
    %       Response: it is a column index of each model's own predictions,
    %       which can differ between procedures; the response itself is
    %       matched through the references (when given). The number of
    %       severities or criteria passed is reported but never used to rank.
    %       Without references both qualified procedures share rank 1.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       gains = [-0.04 -0.02 0 0.02 0.04];
    %       a = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       b = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.regression.PLS(NumComponents=4)}), cal);
    %       ra = patworks.validation.challengeModel(a, test.X, "gain", gains, Limit=0.3, Y=test.Y);
    %       rb = patworks.validation.challengeModel(b, test.X, "gain", gains, Limit=0.3, Y=test.Y);
    %       c = patworks.validation.compareChallenges(ra, rb, Names=["PLS" "SNV+PLS"]);
    %       disp(c.Procedures), disp(c.Decision)
    %
    %   See also challengeModel, patworks.metrics.pairedModelComparison

    arguments
        resultA (1,1) struct
        resultB (1,1) struct
        options.Names {mustBeText, mustBeVector} = ["A" "B"]
    end
    names = reshape(string(options.Names), 1, []);
    if numel(names) ~= 2 || names(1) == names(2) || any(strlength(names) == 0)
        error('patworks:validation:InvalidNames', ...
            'Names must be two different, nonempty procedure names.');
    end
    requireChallenge(resultA, names(1));
    requireChallenge(resultB, names(2));
    requireSameDesign(resultA.Design, resultB.Design);

    results = {resultA, resultB};
    grid = resultA.Design.Severity;
    mandatoryRange = resultA.Design.MandatoryRange;
    inMandatory = grid >= mandatoryRange(1) & grid <= mandatoryRange(2);
    nominal = find(grid == 0, 1);

    [qualified, tested, passed, firstFailure, nominalRMSEP, nominalCoverage, ...
        lowerPassing, upperPassing] = deal(zeros(2, 1));
    for k = 1:2
        summary = results{k}.Summary;
        passes = summary.Status.' == "pass";
        tested(k) = nnz(inMandatory);
        passed(k) = nnz(inMandatory & passes);
        qualified(k) = passed(k) == tested(k);
        firstFailure(k) = NaN;
        failing = grid(inMandatory & ~passes);
        if ~isempty(failing)
            [~, closest] = min(abs(failing));
            firstFailure(k) = failing(closest);
        end
        nominalRMSEP(k) = summary.RMSEP(nominal);
        nominalCoverage(k) = summary.Coverage(nominal);
        lowerPassing(k) = results{k}.PassingRange(1);
        upperPassing(k) = results{k}.PassingRange(2);
    end
    qualified = logical(qualified);

    rank = NaN(2, 1);
    recommended = "";
    if all(qualified)
        if all(isfinite(nominalRMSEP))
            rank = 1 + (nominalRMSEP > nominalRMSEP([2; 1]));
            if nominalRMSEP(1) ~= nominalRMSEP(2)
                [~, best] = min(nominalRMSEP);
                recommended = names(best);
            end
        else
            rank = [1; 1];
        end
    elseif any(qualified)
        rank(qualified) = 1;
        recommended = names(qualified);
    end
    decision = decide(names, qualified, firstFailure, nominalRMSEP, recommended);

    procedures = table(names.', qualified, tested, passed, firstFailure, nominalRMSEP, ...
        nominalCoverage, lowerPassing, upperPassing, rank, 'VariableNames', {'Procedure', ...
        'Qualified', 'MandatoryTested', 'MandatoryPassed', 'FirstMandatoryFailure', ...
        'NominalRMSEP', 'NominalCoverage', 'LowerPassing', 'UpperPassing', 'Rank'});
    a = resultA.Summary;
    b = resultB.Summary;
    bySeverity = table(grid(:), a.Status, b.Status, a.CriterionValue, b.CriterionValue, ...
        a.Coverage, b.Coverage, a.NumSilentFailures, b.NumSilentFailures, 'VariableNames', ...
        {'Severity', 'StatusA', 'StatusB', 'CriterionA', 'CriterionB', 'CoverageA', ...
        'CoverageB', 'SilentA', 'SilentB'});

    comparison = struct( ...
        'Procedures', procedures, ...
        'BySeverity', bySeverity, ...
        'Recommended', recommended, ...
        'Decision', decision, ...
        'Rule', "A procedure that does not pass every severity in the mandatory range " + ...
            "is disqualified; qualified procedures are ordered by nominal RMSEP. " + ...
            "Counts of criteria or severities passed are never used to rank.", ...
        'Design', resultA.Design);
end

function requireChallenge(result, name)
    if ~isfield(result, 'Design') || ~isstruct(result.Design) || ...
            ~isfield(result.Design, 'Study') || ~isequal(result.Design.Study, "challengeModel") || ...
            ~isfield(result, 'Summary') || ~isfield(result, 'PassingRange')
        error('patworks:validation:InvalidChallengeResult', ...
            'The result for %s is not a result of patworks.validation.challengeModel.', name);
    end
end

function requireSameDesign(a, b)
    fields = ["Disturbance", "Combination", "Severity", "Axis", "AxisUnits", "EdgePolicy", "Criterion", ...
        "Limit", "MandatoryRange", "MinCoverage", "NoiseSD", "Seed", "NumRepeats", ...
        "RepeatQuantile", "Confidence", ...
        "NumSamples", "NumChannels", "DataFingerprint", "References"];
    different = fields(arrayfun(@(f) ~isequaln(a.(f), b.(f)), fields));
    if ~isempty(different)
        error('patworks:validation:ChallengeMismatch', ...
            ['The two challenges differ in %s. Compare procedures on the same specimens, ' ...
            'disturbances, seed and assessment rules.'], strjoin(different, ", "));
    end
end

function text = decide(names, qualified, firstFailure, nominalRMSEP, recommended)
    if ~any(qualified)
        text = sprintf("Neither procedure qualifies: %s fails at severity %g and %s at %g " + ...
            "inside the mandatory range.", names(1), firstFailure(1), names(2), firstFailure(2));
    elseif ~all(qualified)
        out = find(~qualified);
        text = sprintf("%s is disqualified (fails at severity %g inside the mandatory range", ...
            names(out), firstFailure(out));
        if isfinite(nominalRMSEP(out)) && isfinite(nominalRMSEP(3 - out)) && ...
                nominalRMSEP(out) < nominalRMSEP(3 - out)
            text = text + sprintf(", despite its lower nominal RMSEP %.4g < %.4g", ...
                nominalRMSEP(out), nominalRMSEP(3 - out));
        end
        text = text + sprintf("); %s is preferred.", recommended);
    elseif strlength(recommended) > 0
        text = sprintf("Both procedures qualify; %s has the lower nominal RMSEP.", recommended);
    else
        text = "Both procedures qualify; nominal RMSEP does not order them.";
    end
    text = string(text);
end
