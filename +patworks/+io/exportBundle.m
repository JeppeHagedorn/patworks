function info = exportBundle(model,folder,probes,options)
    %exportBundle - Export fitted Python and Java models with MATLAB verification rows
    %   INFO = patworks.io.exportBundle(MODEL,FOLDER,PROBES) creates a new
    %   folder with standalone source, a manifest and local verification
    %   programs. Supply finite double rows in model input units (NaN marks
    %   a missing channel when the pipeline starts with a FittedImputer;
    %   the bundle then also checks that Inf is refused).
    %   These rows and their model outputs travel with the source. Use
    %   synthetic or approved rows. No training data or response labels are required.
    %
    %   Supply Metadata=metadata when a fitted pipeline starts with
    %   FeatureSchema. Include the channel names, coordinates and units that
    %   the fitted schema requires. ModelID="lot-17-v2" records a traceable
    %   identifier in the manifest. ModelID defaults to "unassigned". Metadata
    %   defaults to an empty struct. Set AbsTol and RelTol to specify how
    %   closely each output must match MATLAB. Both default to 1e-10.
    %
    %   Run python -I -B verify.py or compile Calibration.java and Verify.java
    %   and run java Verify in the new folder. A pass establishes agreement
    %   on the supplied examples. Evaluate predictive accuracy separately.
    %
    %   Pass CalibrationX=Xcal to add assess for PLS, PCA or PCR. Supply
    %   the raw training rows in their original order and, for FeatureSchema,
    %   CalibrationMetadata=calMeta. Keep the NaN of the training rows when
    %   the pipeline starts with a FittedImputer. For a bare MissingX="em"
    %   model the NaN must sit where fit imputed them; they are completed
    %   with ImputedValues (patworks:io:ExportCalibrationMissing otherwise).
    %   Defaults are [] and an empty struct.
    %   LimitMethod chooses the T2 and Q limits: "parametric" writes the
    %   limits MATLAB applies to new samples (see Limits below),
    %   "percentile" takes them from the calibration distances. Only fitted
    %   parameters and aggregate limits are exported for these checks. A
    %   flag calls for review. It does not measure prediction uncertainty
    %   or guarantee future coverage.
    %
    %   Supply the unprocessed row to the fitted pipeline. Keep its axis and
    %   units together. SVR and LS-SVM expose predict. SVM-DA exposes decision
    %   (ordered scores) and classify (text label).
    %
    %   Confidentiality: the bundle contains every fitted parameter as plain
    %   numbers (loadings, coefficients, centring and scaling vectors,
    %   reference spectra of MSC, EMSC, EISC and PQN, fitted baselines and,
    %   with CalibrationX, aggregate calibration limits), the PROBES rows and
    %   their MATLAB outputs. These can reveal the mean and spread of the
    %   calibration spectra. A nonlinear SVR or SVM-DA stores its support
    %   vectors and a nonlinear LS-SVM every training spectrum
    %   (standardized): individual training rows. Those exports are refused
    %   unless AllowTrainingData=true; INFO.SVM.DataIncluded says what was
    %   written. Use synthetic or approved probe rows and share a bundle
    %   only with recipients allowed to see the calibration data.
    %
    %   Options:
    %       Metadata            - fitted identity fields of the probes
    %                             (default struct())
    %       ModelID             - identifier for the manifest
    %                             (default "unassigned")
    %       AbsTol, RelTol      - agreement tolerances of the verifiers
    %                             (default 1e-10 each). A BEADS step on
    %                             spectra in counts needs a larger AbsTol;
    %                             see Export in the help of
    %                             patworks.preprocessing.BEADS
    %       CalibrationX        - raw training rows in fit order, for assess
    %                             (default [], no domain checks)
    %       CalibrationMetadata - metadata of CalibrationX (default struct())
    %       LimitMethod         - T2 and Q limits of assess: "parametric"
    %                             (default) or "percentile"
    %       Confidence          - confidence of the T2, Q and leverage
    %                             limits (default 0.95)
    %       AllowTrainingData   - allow an export that embeds individual
    %                             training rows (default false)
    %       AllowNonconvergedEM - allow a MissingX="em" PLS or PCA whose
    %                             imputation stopped at MaxIterations
    %                             (default false: patworks:io:NonconvergedEM)
    %
    %   Limits: with LimitMethod="parametric" (default) T2 is compared with the F
    %   prediction limit and Q with the Jackson-Mudholkar limit, computed by
    %   the code of patworks.outliers.HotellingT2 (PredictionLimit) and
    %   QResiduals, so assess flags a new complete sample as
    %   sampleDiagnostics and the Predict and Diagnostics windows do (those
    %   refuse rows with NaN). CalibrationX is needed for both methods (Q
    %   limit, leverage limit). The export stops with
    %   patworks:io:ExportLimit when a parametric limit is undefined: no
    %   residual variation is left in the calibration rows, or a PCR has
    %   FitIntercept=false (export that PCR with LimitMethod="percentile").
    %   The leverage limit is a calibration percentile with either method.
    %   The Domain field of the result names the rule and value of each
    %   limit.
    %
    %   Missing values: the generated code has no TSR or PMP, so an exported
    %   MissingX="em" model rejects NaN input. Only a leading mean, median
    %   or constant FittedImputer (after an optional FeatureSchema) carries
    %   gap handling into the bundle. INFO.EM and manifest.json list every
    %   MissingX="em" stage with Converged, TerminationReason,
    %   NumIterations and LastRelativeChange.
    %
    %   The export only writes text files: PATworks needs neither Python nor
    %   Java. The CI suite runs the generated verifiers of a representative
    %   set of bundles with Python 3 and a JDK (PortableExportRuntimeTest).
    %
    %   Example:
    %       x = reshape(sin(1:40),10,4);
    %       model = fit(patworks.regression.PLS(NumComponents=1),x,x(:,1));
    %       folder = string(tempname);
    %       info = patworks.io.exportBundle(model,folder,[1 0 1 0],ModelID="demo");
    %       disp(info.Operation)
    %       delete(fullfile(folder,"*.*"))
    %       rmdir(folder)
    %
    %   See also patworks.io.exportModel, patworks.io.FeatureSchema, patworks.Pipeline
    arguments
        model
        folder (1,1) string {mustBeNonmissing,mustBeNonzeroLengthText}
        probes
        options.CalibrationX = []
        options.CalibrationMetadata (1,1) struct = struct()
        options.Confidence (1,1) double {mustBeReal,mustBeFinite,mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
        options.Metadata (1,1) struct = struct()
        options.ModelID (1,1) string {mustBeNonmissing,mustBeNonzeroLengthText} = "unassigned"
        options.AbsTol (1,1) double {mustBeFinite,mustBeReal,mustBeNonnegative} = 1e-10
        options.RelTol (1,1) double {mustBeFinite,mustBeReal,mustBeNonnegative} = 1e-10
        options.AllowTrainingData (1,1) logical = false
        options.AllowNonconvergedEM (1,1) logical = false
        options.LimitMethod {mustBeTextScalar,mustBeMember(options.LimitMethod,["percentile","parametric"])} = patworks.io.internal.defaultLimitMethod()
    end
    [parent,name,ext] = fileparts(folder);
    if parent==""
        parent = string(pwd);
    end
    if name+ext=="" || ~isfolder(parent)
        error('patworks:io:ExportFolder','Choose a new folder under an existing directory.');
    end
    requireNew(folder)
    plan = cell(1,6);
    [plan{:}] = patworks.io.internal.exportPlan(model);
    [steps,op,width,outputs,schema,svm] = plan{:};
    patworks.io.internal.requireDisclosure(svm,options.AllowTrainingData);
    em = patworks.io.internal.exportEMCheck(model,options.AllowNonconvergedEM);
    % A leading imputer exists to accept NaN, so its probes may hold gaps.
    gaps = patworks.io.internal.leadingImputer(steps);
    validateattributes(probes,{'double'},{'2d','real','nonsparse','nonempty','ncols',width}, ...
        'patworks.io.exportBundle','probes');
    if any(isinf(probes),'all') || (~gaps && any(isnan(probes),'all'))
        error('patworks:io:ExportProbes', ...
            'Probes must be finite. NaN marks a missing channel only after a leading FittedImputer.');
    end
    meta = struct();
    if ~isempty(schema)
        for key = reshape(string(fieldnames(schema.Schema)),1,[])
            if ~isfield(options.Metadata,key)
                error('patworks:io:MissingFeatureMetadata','The check rows need %s.',key);
            end
            meta.(key) = options.Metadata.(key);
        end
    elseif ~isempty(fieldnames(options.Metadata))
        error('patworks:io:NoExportSchema', ...
            'This model uses positional inputs. Fit a leading FeatureSchema to enforce metadata.');
    end
    expected = runModel(model,op,probes,meta);
    if ~isreal(expected) || ~isequal(size(expected),[size(probes,1),outputs]) || any(~isfinite(expected(:)))
        error('patworks:io:ExportProbes','Verification requires one finite result per row and output.');
    end
    stage = string(tempname(parent));
    [ok,message,id] = mkdir(stage);
    if ~ok || ~isempty(id)
        error('patworks:io:ExportWrite','Could not create temporary folder. %s',message);
    end
    cleanup = onCleanup(@() removeStage(stage));
    [domain,diagnostics] = patworks.io.internal.exportDomain(model,options.CalibrationX, ...
        options.CalibrationMetadata,options.Confidence,string(options.LimitMethod),probes,meta);
    source = patworks.io.internal.writeModel(plan,fullfile(stage,"Calibration.py"),domain);
    patworks.io.internal.writeModel(plan,fullfile(stage,"Calibration.java"),domain);
    info = rmfield(source,{'File','Language'});
    info.FormatVersion = 1;
    info.MissingInputs = gaps;
    info.EM = em;
    if ~isempty(domain)
        info.FormatVersion = 2;
        info.VerificationColumns = ["T2","Q","Leverage","T2Limit","QLimit","LeverageLimit", ...
            "T2Flag","QFlag","LeverageFlag","OutsideDomain"];
        expected = [expected diagnostics];
    end
    info.ModelID = options.ModelID;
    info.MATLABRelease = string(version('-release'));
    info.AbsTol = options.AbsTol;
    info.RelTol = options.RelTol;
    info.Steps = {class(model)};
    if isa(model,'patworks.Pipeline')
        info.Steps = cellfun(@class,model.Steps,'UniformOutput',false);
    end
    info.RequiredMetadata = cellstr(source.RequiredMetadata);
    if ~isempty(schema)
        info.AxisTolerance = schema.AxisTolerance;
        info.FittedSchema = schema.Schema;
        meta = normalizeMetadata(meta,width);
    end
    info.Checks = writeCase(stage,"reference.tsv",probes,expected,meta,"");
    if ~isempty(schema)
        info.Checks = [info.Checks, headerChecks(stage,schema,probes(1,:),expected(1,:),meta)];
    end
    if gaps
        info.Checks = [info.Checks, infiniteCheck(stage,model,op,probes(1,:),meta)];
    end
    [py,java] = patworks.io.internal.bundleVerifier(info);
    writeText(stage,"verify.py",py)
    writeText(stage,"Verify.java",java)
    writeText(stage,"manifest.json",jsonencode(info,PrettyPrint=true))
    writeText(stage,"README.md",instructions(info))
    requireNew(folder)
    [ok,message] = movefile(stage,folder);
    if ~ok
        error('patworks:io:ExportWrite','Could not publish bundle. %s',message);
    end
end

function expected = runModel(model,op,x,meta)
    args = {};
    if ~isempty(fieldnames(meta))
        args = {'Metadata',meta};
    end
    if op=="decision"
        estimator = model;
        z = x;
        if isa(model,'patworks.Pipeline')
            estimator = model.Steps{end};
            for k=1:numel(model.Steps)-1
                step = model.Steps{k};
                z = transform(step,z,Metadata=meta);
                meta = step.transformMetadata(meta);
            end
        end
        expected = decisionFunction(estimator,z);
        [~,best] = max(expected,[],2);
        truth = predict(model,x,args{:});
        if ~isequal(string(truth(:)),reshape(string(estimator.Classes(best)),[],1))
            error('patworks:io:ExportProbes','Class predictions disagree with pairwise decision scores.');
        end
    elseif op=="predict"
        expected = predict(model,x,args{:});
    else
        expected = transform(model,x,args{:});
    end
end

function meta = normalizeMetadata(meta,width)
    for k = reshape(string(fieldnames(meta)),1,[])
        if k=="XAxis"
            meta.(k) = reshape(double(meta.(k)),1,[]);
        else
            meta.(k) = reshape(string(meta.(k)),1,[]);
        end
    end
    if isfield(meta,'FeatureUnits') && isscalar(meta.FeatureUnits)
        meta.FeatureUnits = repmat(meta.FeatureUnits,1,width);
    end
end

function checks = headerChecks(folder,schema,x,y,meta)
    % Establish the behavior of each modified header in MATLAB first.
    wrong = meta;
    if isfield(meta,'XAxisUnits')
        wrong.XAxisUnits = meta.XAxisUnits+"-changed";
        reason = "FeatureUnits";
    elseif isfield(meta,'FeatureUnits')
        wrong.FeatureUnits(1) = meta.FeatureUnits(1)+"-changed";
        reason = "FeatureUnits";
    else
        keys = fieldnames(meta);
        wrong = rmfield(meta,keys{1});
        reason = "MissingFeatureMetadata";
    end
    confirmRejection(schema,x,wrong,reason)
    checks = writeCase(folder,"invalid-header.tsv",x,[],wrong,reason);
    if numel(x)<2
        return
    end
    reversed = meta;
    for k = reshape(string(fieldnames(meta)),1,[])
        reversed.(k) = fliplr(meta.(k));
    end
    if schema.Alignment=="reorder"
        reason = "";
        aligned = transform(schema,fliplr(x),Metadata=reversed);
        if ~isequaln(aligned,transform(schema,x,Metadata=meta))
            error('patworks:io:ExportProbes','The reversed header changed the aligned check row.');
        end
    else
        reason = "FeatureAxis";
        if isfield(meta,'FeatureNames')
            reason = "FeatureOrder";
        end
        confirmRejection(schema,fliplr(x),reversed,reason)
        y = [];
    end
    checks(end+1) = writeCase(folder,"reversed.tsv",fliplr(x),y,reversed,reason);
end

function confirmRejection(schema,x,meta,reason)
    try
        transform(schema,x,Metadata=meta);
    catch problem
        if string(problem.identifier)=="patworks:io:"+reason
            return
        end
        rethrow(problem)
    end
    error('patworks:io:ExportProbes','The fitted schema accepted an invalid verification header.');
end

function check = infiniteCheck(folder,model,op,x,meta)
    % NaN marks a missing channel, Inf never does: MATLAB refuses such a row
    % first, then every generated operation must.
    rows = repmat(x,3,1);
    rows(1,1) = Inf;
    rows(2,end) = -Inf;
    rows(3,:) = NaN;
    rows(3,1) = Inf;
    for k=1:3
        accepted = true;
        try
            runModel(model,op,rows(k,:),meta);
        catch
            accepted = false;
        end
        if accepted
            error('patworks:io:ExportProbes','The fitted model accepted an infinite input value.');
        end
    end
    check = writeCase(folder,"nonfinite.tsv",rows,[],meta,"Nonfinite input or intermediate result");
end

function check = writeCase(folder,file,x,y,meta,rejection)
    keys = ["FeatureNames";"XAxis";"XAxisUnits";"FeatureUnits"];
    tab = string(char(9));
    lines = keys;
    for i=1:numel(keys)
        key = keys(i);
        if ~isfield(meta,key)
            continue
        end
        values = meta.(key);
        if key=="XAxis"
            tokens = compose("%.17g",values);
        else
            tokens = strings(size(values));
            for j=1:numel(values)
                tokens(j) = string(sprintf('%02x',unicode2native(char(values(j)),'UTF-8')));
            end
        end
        lines(i) = key+tab+join(tokens,tab,2);
    end
    % "Infinity" is the spelling Python and Java both read.
    numbers = join(replace(compose("%.17g",[x y]),"Inf","Infinity"),tab,2);
    writeText(folder,file,join([lines;numbers],newline))
    check = struct('File',file,'Rows',size(x,1),'Rejection',rejection);
end

function writeText(folder,file,content)
    bytes = unicode2native(char(string(content)+newline),'UTF-8');
    fid = fopen(fullfile(folder,file),'wb');
    if fid<0
        error('patworks:io:ExportWrite','Could not create %s.',file);
    end
    count = fwrite(fid,bytes,'uint8');
    status = fclose(fid);
    if count~=numel(bytes) || status~=0
        error('patworks:io:ExportWrite','Incomplete file %s. Check free space and permissions.',file);
    end
end

function requireNew(folder)
    if isfolder(folder) || isfile(folder)
        error('patworks:io:ExportExists','Choose a new folder. The destination already exists.');
    end
end

function removeStage(stage)
    if ~isfolder(stage)
        return
    end
    files = ["Calibration.py","Calibration.java","manifest.json","README.md", ...
        "verify.py","Verify.java","reference.tsv","invalid-header.tsv","reversed.tsv","nonfinite.tsv"];
    for path = fullfile(stage,files)
        if isfile(path)
            delete(path)
        end
    end
    rmdir(stage)
end

function text = limitNote(domain)
    % The limit rule of assess, for the receiver.
    if domain.LimitMethod=="parametric"
        text = "The T2 limit is the F prediction limit and the Q limit the Jackson-Mudholkar limit that " + ...
            "PATworks applies to new samples in MATLAB (LimitMethod=""parametric""). The leverage limit is a " + ...
            "calibration percentile, so a calibration row can lie exactly on it and its leverage flag may " + ...
            "then differ from MATLAB by rounding. The limits do not guarantee future coverage. ";
    else
        text = "The limits are calibration percentiles (LimitMethod=""percentile""), not the parametric limits of " + ...
            "the MATLAB windows, so a calibration row can lie exactly on one and " + ...
            "its flag may then differ from MATLAB by rounding. " + ...
            "Calibration percentiles give no guarantee of future coverage. ";
    end
end

function text = instructions(info)
    notice = "This positional model cannot check channel identity. Verify order and units upstream.";
    if ~isempty(info.RequiredMetadata)
        notice = "The header checks exercise the fitted "+info.Alignment+" alignment policy. " + ...
            "Metadata cannot detect swapped measurements under unchanged labels.";
    end
    note = "This export has no domain limits. Export with CalibrationX to enable assess on latent models.";
    if ~isempty(info.Domain)
        note = "Call Calibration.assess with the same raw input for the output and domain flags. " + ...
            "Review high T2 or leverage for extrapolation and high Q for an unusual residual. " + ...
            "Q uses the final estimator input after preprocessing and selection. " + ...
            limitNote(info.Domain) + ...
            "Accepted TSV rows append the diagnostic columns named in manifest.json.";
    end
    if ~isempty(info.SVM)
        note = "This SVM export contains "+info.SVM.DataIncluded+". Check sharing permissions.";
        if info.Operation=="decision"
            note = note+" Use classify for the winning text label and decision for the fitted class scores. " + ...
                "The manifest lists the class order. Scores are not calibrated probabilities.";
        end
    end
    inputs = "finite inputs";
    if info.MissingInputs
        inputs = "inputs (finite, or NaN for a missing channel, which the fitted imputer fills)";
    end
    if ~isempty(info.EM) && ~all([info.EM.Converged])
        note = note+" The MissingX=""em"" imputation of this model did not converge " + ...
            "(exported with AllowNonconvergedEM=true; see EM in manifest.json).";
    end
    text = join([
        "# PATworks calibration"
        ""
        "Check the ModelID, steps, fitted input contract and tolerances in manifest.json."
        "Only run source from a trusted sender. The folder contains the supplied probes and MATLAB outputs."
        ""
        "## Verify on the receiving computer"
        ""
        "Open a terminal here. For Python 3.8 or later (PATworks tests the export with Python 3.12) run `python -I -B verify.py`."
        "For Java use a JDK 8 or later (PATworks tests with JDK 17, compiling for Java 8). Run `javac Calibration.java Verify.java` and then `java -cp . Verify`."
        "A failed check exits with an error. Read the file, row and output number before using the model."
        "The reference test compares each output with MATLAB using abs(error) <= AbsTol + RelTol * abs(expected)."
        "The check programs contain the tolerances. Editing manifest.json cannot relax them."
        ""
        "## Use the model"
        ""
        "Call Calibration."+info.Operation+" with "+info.NumFeaturesIn+" "+inputs+" for "+info.NumOutputs+" outputs."
        "See verify.py and Verify.java for complete calling examples. Preserve the fitted channel units."
        notice
        note
        "A successful check establishes agreement on these rows. Validate performance with independent samples."
        ""
        "The first four TSV lines hold the header. Labels and units use UTF-8 bytes encoded as hex."
        "Each remaining line contains the input columns followed by expected outputs for accepted cases."
        "For deliberate rejections, manifest.json records the expected error and the file contains only inputs."
        ],newline);
end
