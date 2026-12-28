function sheet=planRunSheet(plan,options)
    %planRunSheet - List the planned runs in execution order
    %   SHEET = patworks.doe.planRunSheet(PLAN) returns a table with one row
    %   per run in the order the experiments should be done. Use it as the
    %   laboratory run sheet; record each measurement against its RunID.
    %
    %   Inputs:
    %       PLAN - struct from patworks.doe.design or patworks.doe.addRuns
    %
    %   Options:
    %       Rounds - "all" (default), "last", or the numbers of the rounds to
    %                list. A plan that addRuns has not extended is round 1
    %
    %   Result (table, one row per run in execution order):
    %       RunID          - stable identifier of the run
    %       RoundNumber    - round of the run; only for a plan with rounds, as
    %                        addRuns makes them
    %       Block          - block label
    %       WholePlot      - number of the whole plot; only for a plan with
    %                        hard-to-change factors. Set these factors anew at
    %                        the start of every whole plot, also when the
    %                        setting does not change
    %       StandardOrder  - row of the run in PLAN.PhysicalRuns
    %       RunOrder       - execution position (1, 2, ...)
    %       RunType        - "design", "center" or "forced"; for runs of
    %                        addRuns "suggested", "added" or "confirmation"
    %       ReplicateGroup, ReplicateIndex - identical settings share a group
    %       one column per factor, physical values with units: the planned
    %                        setting, or the one that was used (PLAN.MadeRuns)
    %                        where joinResults has read another
    %       State, Note    - only for a plan with rounds. State holds what the
    %                        plan knows about the run. For a run without a
    %                        result write failed, withdrawn or skipped into it
    %                        and the reason into Note; see joinResults
    %
    %   Notes:
    %       PLAN.PhysicalRuns has the planned settings of all runs in standard
    %       order, also for a run that was made at another setting.
    %
    %       Rounds="last" is the sheet for the next runs. A sheet of all rounds
    %       repeats the known states and settings of the older runs, whose
    %       results stay in their own sheets.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8], Units=["degC",""]);
    %       plan = patworks.doe.design(factors, Replicates=2, Seed=42);
    %       sheet = patworks.doe.planRunSheet(plan)
    %
    %   See also design, addRuns, exportPlan, joinResults, joinSpectra
    arguments
        plan (1,1) struct
        options.Rounds = "all"
    end
    n=height(plan.PhysicalRuns); order=plan.RunOrder;
    if ~isequal(sort(order),(1:n).') || numel(unique(plan.RunIDs))~=n
        error('patworks:doe:RunIdentity','Plan IDs and execution order must identify every run exactly once.');
    end
    sheet=table(plan.RunIDs(order),plan.Blocks(order),order,(1:n).', ...
        plan.RunTypes(order),plan.ReplicateGroup(order),plan.ReplicateIndex(order), ...
        VariableNames={'RunID','Block','StandardOrder','RunOrder', ...
        'RunType','ReplicateGroup','ReplicateIndex'});
    if isfield(plan,'WholePlots') && ~isempty(plan.WholePlots) && ...
            ~any(plan.Schema.Names=="WholePlot")      % a factor of an older plan
        sheet=addvars(sheet,plan.WholePlots(order),After='Block',NewVariableNames='WholePlot');
    end
    hasRounds=isfield(plan,'RoundNumber');
    if hasRounds
        sheet=addvars(sheet,plan.RoundNumber(order),After='RunID',NewVariableNames='RoundNumber');
    end
    numPlanColumns=width(sheet);
    settings=plan.PhysicalRuns;
    if isfield(plan,'MadeRuns'), settings=plan.MadeRuns; end   % reading the sheet back keeps them
    sheet=[sheet,settings(order,:)];
    units=[repmat({''},1,numPlanColumns),cellstr(plan.Schema.Units)];
    if hasRounds
        % Before any result column: spreadsheets drop empty cells at the end of
        % a row, and there joinResults expects results only.
        sheet.State=plan.RunStates(order);
        sheet.Note=strings(n,1);
        units=[units,{'',''}];
    end
    sheet.Properties.VariableUnits=units;
    listed=runsOfRounds(plan,options.Rounds,n);
    if ~all(listed), sheet=sheet(listed(order),:); end
end

function listed=runsOfRounds(plan,rounds,n)
    % Which rows of the plan belong to the chosen rounds.
    number=ones(n,1);
    if isfield(plan,'RoundNumber'), number=plan.RoundNumber; end
    if (ischar(rounds) || isstring(rounds)) && isscalar(string(rounds)) && ...
            any(string(rounds)==["all","last"])
        listed=true(n,1);
        if string(rounds)=="last", listed=number==max(number); end
        return
    end
    if ~isnumeric(rounds) || ~isreal(rounds) || ~isvector(rounds)
        error('patworks:doe:Rounds','Rounds must be "all", "last" or the numbers of rounds.');
    end
    unknown=rounds(~ismember(rounds,number));
    if ~isempty(unknown)
        error('patworks:doe:Rounds','The plan has no round %g; its rounds are 1 to %d.', ...
            unknown(1),max(number));
    end
    listed=ismember(number,rounds);
end
