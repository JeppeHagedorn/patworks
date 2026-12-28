function destination=exportPlan(plan,filename,options)
    %exportPlan - Write a plan to a new CSV run sheet or a JSON record
    %   FILE = patworks.doe.exportPlan(PLAN, FILENAME) writes the run sheet
    %   (planRunSheet) to a .csv file, or the full plan record (factors,
    %   coding, model terms, potential terms, run IDs, execution order,
    %   prediction runs, error structure, diagnostics and provenance) to a
    %   .json file. Use CSV for the laboratory and JSON as a portable record of
    %   how the plan was made.
    %
    %   Inputs:
    %       PLAN     - struct from patworks.doe.design or patworks.doe.addRuns
    %       FILENAME - new file ending in .csv or .json
    %
    %   Options:
    %       ResponseNames - names of the results to be measured. The .csv file
    %                       gets one empty column for each, after the factors,
    %                       to fill in at the instrument. Not for .json
    %                       (default none)
    %       Rounds        - runs in the .csv file: "all" (default), "last", or
    %                       the numbers of the rounds (see planRunSheet). A
    %                       .json file always holds all rounds
    %
    %   Notes:
    %       Existing files are never overwritten (error), and the parent folder
    %       must exist. JSON is a record, not a saved MATLAB model; save
    %       fitted models in a MAT file. Nonfinite diagnostics are written as
    %       null, and so is the infinite resolution of a full factorial.
    %       PredictionRuns in the JSON file is the list given to design ([] when
    %       the plan is for the whole feasible region; absent for a plan made by
    %       version 1.2.0 or earlier, which has no Region).
    %       For a plan with rounds, or with states of runs read by joinResults,
    %       the JSON file also has RoundNumber, RunStates, MadeRuns and History,
    %       and its FormatVersion is "2.1" instead of "2.0". The first three
    %       are in standard order. Runs holds the planned settings, MadeRuns
    %       those that were used. With rounds, ConstraintFunction is the text of
    %       the condition that new runs must keep now ("" for none); Provenance
    %       tells how design made the first round.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       file = string(tempname) + ".csv";
    %       patworks.doe.exportPlan(plan, file);
    %       head(readtable(file))
    %       delete(file);
    %
    %   See also design, addRuns, planRunSheet, joinResults, joinSpectra
    arguments
        plan (1,1) struct
        filename {mustBeTextScalar}
        options.ResponseNames {mustBeText} = strings(1,0)
        options.Rounds = "all"
    end
    destination=string(filename);
    if strlength(destination)==0 || isfile(destination) || isfolder(destination)
        error('patworks:doe:FileExists','Choose a new nonempty destination; existing paths are never overwritten.');
    end
    [folder,~,extension]=fileparts(destination);
    if strlength(folder)>0 && ~isfolder(folder)
        error('patworks:doe:ExportFolder','The export parent folder must exist.');
    end
    sheet=patworks.doe.planRunSheet(plan,Rounds=options.Rounds);
    responses=resultColumns(options.ResponseNames,sheet);
    switch lower(extension)
        case ".csv"
            for name=responses, sheet.(name)=strings(height(sheet),1); end
            writetable(sheet,destination,'Encoding','UTF-8');
        case ".json"
            if ~isempty(responses)
                error('patworks:doe:ResultColumns', ...
                    'ResponseNames adds columns to a .csv run sheet; a .json record has none.');
            end
            if isnumeric(options.Rounds) || string(options.Rounds)~="all"
                error('patworks:doe:Rounds', ...
                    'Rounds chooses the runs of a .csv run sheet; a .json record holds all of them.');
            end
            provenance=plan.Provenance;
            if isfield(provenance,'Confounding') && istable(provenance.Confounding)
                provenance.Confounding=num2cell(table2struct(provenance.Confounding));
                provenance.DefiningRelation=cellstr(provenance.DefiningRelation);  % a list also for one word
            end
            diagnosed=plan.Diagnostics;
            if isfield(diagnosed,'PotentialTerms')
                diagnosed.PotentialTerms=num2cell(table2struct(diagnosed.PotentialTerms));
            end
            value=struct('FormatVersion',"2.0",'Factors',plan.Schema.toStruct(), ...
                'Model',plan.Model,'Terms',plan.Terms,'ModelInfo',plan.ModelInfo, ...
                'Provenance',provenance,'Diagnostics',diagnosed);
            for name=plan.Schema.Names                % the sheet has those of MadeRuns
                settings=plan.PhysicalRuns.(name);
                sheet.(name)=settings(plan.RunOrder);
            end
            value.Runs=num2cell(table2struct(sheet));
            value.CodedRuns=num2cell(table2struct(plan.CodedRuns));
            value.CodedRunOrder="StandardOrder";
            if isfield(plan,'Region')
                value.PredictionRuns=num2cell(table2struct(plan.Region.PredictionRuns));
            end
            if isfield(plan,'ErrorStructure'), value.ErrorStructure=plan.ErrorStructure; end
            if isfield(plan,'PotentialTerms'), value.PotentialTerms=plan.PotentialTerms; end
            value=addRounds(value,plan);
            encoded=jsonencode(value,'PrettyPrint',true);
            [file,message]=fopen(destination,'w','n','UTF-8');
            if file<0
                error('patworks:doe:ExportWrite','Cannot open the export: %s',message);
            end
            cleanup=onCleanup(@() fclose(file)); %#ok<NASGU>
            fprintf(file,'%s\n',encoded);
        otherwise
            error('patworks:doe:ExportFormat','Use a .csv or .json destination.');
    end
end

function value=addRounds(value,plan)
    % What addRuns and joinResults add to a plan. Lists stay lists with one
    % entry, so they are cells.
    present=isfield(plan,{'RoundNumber','RunStates','MadeRuns','History'});
    if any(present), value.FormatVersion="2.1"; end
    if present(1)
        value.RoundNumber=num2cell(plan.RoundNumber);
        value.ConstraintFunction="";
        if isfield(plan,'Region') && ~isempty(plan.Region.ConstraintFcn)
            value.ConstraintFunction=string(func2str(plan.Region.ConstraintFcn));
        end
    end
    if present(2), value.RunStates=cellstr(plan.RunStates); end
    if present(3), value.MadeRuns=num2cell(table2struct(plan.MadeRuns)); end
    if ~present(4), return; end
    value.History=cell(numel(plan.History),1);
    for k=1:numel(plan.History)
        entry=plan.History(k);
        entry.RunIDs=cellstr(entry.RunIDs);
        entry.PlannedRuns=num2cell(table2struct(entry.PlannedRuns));
        value.History{k}=entry;
    end
end

function names=resultColumns(names,sheet)
    % Names that can be columns of the run sheet, as a row.
    if ischar(names) && isempty(names), names=strings(1,0); end
    names=string(names);
    if ~isempty(names) && ~isvector(names)
        error('patworks:doe:ResultColumns','ResponseNames must be a list of names.');
    end
    names=reshape(names,1,[]);
    if any(ismissing(names) | strlength(strtrim(names))==0)
        error('patworks:doe:ResultColumns','Give every result column a name.');
    end
    % joinResults reads none of the first two as results, whether or not this
    % sheet has the column. A table keeps the other words for itself.
    taken=[string(sheet.Properties.VariableNames), ...
        patworks.doe.internal.sheetColumns(),"Properties","RowNames", ...
        "VariableNames","Row","Variables",":"];
    [~,first]=unique(names);
    used=names(ismember(names,taken)); repeated=names(setdiff(1:numel(names),first));
    if ~isempty(used)
        error('patworks:doe:ResultColumns', ...
            'The run sheet cannot take a result column with the name "%s".',used(1));
    elseif ~isempty(repeated)
        error('patworks:doe:ResultColumns','The result name "%s" is given twice.',repeated(1));
    elseif any(strlength(names)>namelengthmax)
        error('patworks:doe:ResultColumns','A result name has at most %d characters.',namelengthmax);
    end
end
