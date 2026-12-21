function report = writeModel(plan,filename,domain)
    filename = string(filename);
    [folder,name,ext] = fileparts(filename);
    if ~ismember(ext,[".py",".java"])
        error('patworks:io:ExportExtension','Choose a .py or .java file.');
    end
    if strlength(folder)==0
        folder = string(pwd);
    end
    if ~isfolder(folder)
        error('patworks:io:ExportFolder','Choose an existing destination folder.');
    end
    if isfile(filename) || isfolder(filename)
        error('patworks:io:ExportExists','Choose a new file. The destination already exists.');
    end
    if ext==".java"
        if isempty(regexp(name,'^[A-Z][A-Za-z0-9_]*$','once')) || ...
                ismember(name,["String","Double","Math","Integer","Metadata","Assessment","IllegalArgumentException","IllegalStateException"])
            error('patworks:io:ExportName','Choose a Java class name such as BeerModel.java.');
        end
    else
        reserved = split("False None True and as assert async await break class continue def del elif else except finally for from global if import in is lambda nonlocal not or pass raise return try while with yield");
        if isempty(regexp(name,'^[a-zA-Z_][a-zA-Z0-9_]*$','once')) || ...
                ismember(name,reserved) || ismember(lower(name),["math","numbers"])
            error('patworks:io:ExportName','Choose a Python module name such as beer_model.py.');
        end
    end
    [steps,operation,width,outputs,schema,svm] = plan{:};
    if ext==".py"
        language = "Python";
        source = patworks.io.internal.emitPython(steps,operation,width,schema,domain);
    else
        language = "Java";
        source = patworks.io.internal.emitJava(steps,operation,width,name,schema,domain);
    end
    if operation=="decision"
        source = patworks.io.internal.classInterface(source,svm.Classes,~isempty(schema),language);
    end
    tmp = string(tempname(folder));
    clean = onCleanup(@() removeTemporary(tmp));
    fid = fopen(tmp,'w','n','UTF-8');
    if fid<0
        error('patworks:io:ExportWrite','Could not create source in the destination folder.');
    end
    count = fprintf(fid,'%s',char(source));
    status = fclose(fid);
    if status~=0 || count~=strlength(source)
        error('patworks:io:ExportWrite','Incomplete source file. Check free space and permissions.');
    end
    if isfile(filename) || isfolder(filename)
        error('patworks:io:ExportExists','The destination appeared during export.');
    end
    [ok,message] = movefile(tmp,filename);
    if ~ok
        error('patworks:io:ExportWrite','Could not publish source. %s',message);
    end
    report = struct('File',filename,'Language',language,'Operation',operation, ...
        'NumFeaturesIn',width,'NumOutputs',outputs,'SourceVersion',string(patworks.version()));
    report.SVM = svm;
    report.Domain = [];
    if ~isempty(domain)
        report.Domain = domain.Summary;
    end
    report.RequiredMetadata = strings(1,0);
    report.Alignment = "positional";
    if ~isempty(schema)
        report.RequiredMetadata = reshape(string(fieldnames(schema.Schema)),1,[]);
        report.Alignment = schema.Alignment;
    end
end

function removeTemporary(tmp)
    if isfile(tmp)
        delete(tmp);
    end
end
