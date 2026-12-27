function destination=exportPlan(plan,filename)
    %exportPlan - Write a plan to a new CSV run sheet or a JSON record
    %   FILE = patworks.doe.exportPlan(PLAN, FILENAME) writes the run sheet
    %   (planRunSheet) to a .csv file, or the full plan record (factors,
    %   coding, model terms, potential terms, run IDs, execution order,
    %   prediction runs, error structure, diagnostics and provenance) to a
    %   .json file. Use CSV for the laboratory and JSON as a portable record of
    %   how the plan was made.
    %
    %   Inputs:
    %       PLAN     - struct from patworks.doe.design
    %       FILENAME - new file ending in .csv or .json
    %
    %   Notes:
    %       Existing files are never overwritten (error), and the parent folder
    %       must exist. JSON is a record, not a saved MATLAB model; save
    %       fitted models in a MAT file. Nonfinite diagnostics are written as
    %       null, and so is the infinite resolution of a full factorial.
    %       PredictionRuns in the JSON file is the list given to design ([] when
    %       the plan is for the whole feasible region; absent for a plan made by
    %       version 1.2.0 or earlier, which has no Region).
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       file = string(tempname) + ".csv";
    %       patworks.doe.exportPlan(plan, file);
    %       head(readtable(file))
    %       delete(file);
    %
    %   See also design, planRunSheet, joinSpectra
    arguments
        plan (1,1) struct
        filename {mustBeTextScalar}
    end
    destination=string(filename);
    if strlength(destination)==0 || isfile(destination) || isfolder(destination)
        error('patworks:doe:FileExists','Choose a new nonempty destination; existing paths are never overwritten.');
    end
    [folder,~,extension]=fileparts(destination);
    if strlength(folder)>0 && ~isfolder(folder)
        error('patworks:doe:ExportFolder','The export parent folder must exist.');
    end
    sheet=patworks.doe.planRunSheet(plan);
    switch lower(extension)
        case ".csv"
            writetable(sheet,destination,'Encoding','UTF-8');
        case ".json"
            provenance=plan.Provenance;
            if isfield(provenance,'Confounding') && istable(provenance.Confounding)
                provenance.Confounding=num2cell(table2struct(provenance.Confounding));
                provenance.DefiningRelation=cellstr(provenance.DefiningRelation);  % a list also for one word
            end
            diagnosed=plan.Diagnostics;
            if isfield(diagnosed,'PotentialTerms')
                diagnosed.PotentialTerms=num2cell(table2struct(diagnosed.PotentialTerms));
            end
            value=struct('FormatVersion',"1.0",'Factors',plan.Schema.toStruct(), ...
                'Model',plan.Model,'Terms',plan.Terms,'ModelInfo',plan.ModelInfo, ...
                'Provenance',provenance,'Diagnostics',diagnosed);
            value.Runs=num2cell(table2struct(sheet));
            value.CodedRuns=num2cell(table2struct(plan.CodedRuns));
            value.CodedRunOrder="StandardOrder";
            if isfield(plan,'Region')
                value.PredictionRuns=num2cell(table2struct(plan.Region.PredictionRuns));
            end
            if isfield(plan,'ErrorStructure'), value.ErrorStructure=plan.ErrorStructure; end
            if isfield(plan,'PotentialTerms'), value.PotentialTerms=plan.PotentialTerms; end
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
