function destination=exportPlan(plan,filename)
    %exportPlan - Write a new CSV run sheet or portable JSON declaration
    %   DESTINATION = exportPlan(PLAN,FILENAME) writes a CSV run sheet for
    %   .csv or a native JSON declaration for .json. Existing files and
    %   folders are rejected; the parent folder must already exist.
    %   JSON retains factors, coding, model terms, run identities, execution
    %   order, diagnostics and generation provenance. Nonfinite diagnostic
    %   quantities are represented as JSON null with explicit rank flags.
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
            value=struct('FormatVersion',"1.0",'Factors',plan.Schema.toStruct(), ...
                'Model',plan.Model,'Terms',plan.Terms,'ModelInfo',plan.ModelInfo, ...
                'Provenance',plan.Provenance,'Diagnostics',plan.Diagnostics);
            value.Runs=num2cell(table2struct(sheet));
            value.CodedRuns=num2cell(table2struct(plan.CodedRuns));
            value.CodedRunOrder="StandardOrder";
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
