function names = sheetColumns(part)
    %sheetColumns - Columns of a run sheet that are neither factors nor results
    %   NAMES = sheetColumns() returns, as a string row, every column that
    %   planRunSheet or exportPlan can add besides the factors. No response may
    %   have one of these names.
    %
    %   NAMES = sheetColumns("rounds") returns only those of a plan with
    %   rounds: RoundNumber, State and Note. FactorSchema accepts them as
    %   factor names, as in version 1.3.0, and so it does WholePlot. A plan
    %   with such a factor is still read: test for the names of the factors
    %   first, then for these. addRuns refuses a factor with one of the three.
    %
    %   See also patworks.doe.planRunSheet, patworks.doe.joinResults,
    %   patworks.doe.FactorSchema
    arguments
        part (1,1) string {mustBeMember(part, ["all", "rounds"])} = "all"
    end
    names = ["RoundNumber", "State", "Note"];
    if part == "all"
        names = ["RunID", "Block", "WholePlot", "StandardOrder", "RunOrder", "RunType", ...
            "ReplicateGroup", "ReplicateIndex", names];
    end
end
