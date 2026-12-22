function report = exportModel(model,filename,options)
    %exportModel - Write a fitted model as standalone Python or Java source
    %   REPORT = patworks.io.exportModel(MODEL,FILENAME) uses the .py or .java
    %   extension to choose the language. The output folder must exist. Choose
    %   a new filename and use a capitalized Java class name. REPORT gives the
    %   operation, dimensions, language, file and PATworks source version.
    %
    %   Supply numeric rows with the training channel order. Validate units and
    %   wavelength identity upstream for numeric models. When the pipeline
    %   begins with FeatureSchema, pass the fitted metadata fields with every
    %   prediction. Python takes a dictionary and Java takes the generated
    %   Metadata class. See REPORT.RequiredMetadata for the field names.
    %   Models include double PLS, PCR, MLR, PCA, SVR, LS-SVM and SVM-DA.
    %   Supported pipeline steps include MeanCenter,
    %   StandardScaler, SNV, MSC, EMSC, SavGol, MeanFilter, cropped
    %   SIMCADerivative, NorrisWilliamsDerivative, fitted channel selectors
    %   and PCA. Only row-wise spectral filters can be exported.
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
    %   Confidentiality: the source file contains every fitted parameter as
    %   plain numbers: loadings, coefficients, centring and scaling vectors,
    %   reference spectra (MSC, EMSC, EISC, PQN), fitted baselines and, with
    %   CalibrationX, aggregate calibration limits. These can reveal the mean
    %   and spread of the calibration spectra. A nonlinear SVR or SVM-DA
    %   stores its support vectors and a nonlinear LS-SVM every training
    %   spectrum (standardized): individual training rows. Those exports are
    %   refused unless AllowTrainingData=true; REPORT.SVM.DataIncluded says
    %   what was written. Share an export only with recipients allowed to
    %   see the calibration data.
    %
    %   Options:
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
    %   MissingX="em" model rejects any NaN input although MATLAB predicts
    %   such rows by TSR. To deploy gap handling, fit a Pipeline whose first
    %   step (after an optional FeatureSchema) is a mean, median or constant
    %   FittedImputer; its export accepts NaN for a missing channel
    %   and refuses Inf, as every export does.
    %   REPORT.EM lists every MissingX="em" stage with Converged,
    %   TerminationReason, NumIterations and LastRelativeChange.
    %
    %   The export only writes source text: PATworks needs neither Python
    %   nor Java, and the generated files need nothing but a standard
    %   Python 3 or a JDK 8 or later.
    %
    %   Example:
    %       x = reshape(sin(1:40),10,4);
    %       model = fit(patworks.regression.PLS(NumComponents=1),x,x(:,1));
    %       outputFile = string(tempname)+".py";
    %       info = patworks.io.exportModel(model,outputFile);
    %       disp(info.Operation)
    %       delete(outputFile)
    %
    %   See also patworks.io.exportBundle, patworks.Pipeline, patworks.regression.PLS,
    %   patworks.decomposition.PCA
    arguments
        model
        filename {mustBeTextScalar}
        options.CalibrationX = []
        options.CalibrationMetadata (1,1) struct = struct()
        options.Confidence (1,1) double {mustBeReal,mustBeFinite,mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
        options.AllowTrainingData (1,1) logical = false
        options.AllowNonconvergedEM (1,1) logical = false
        options.LimitMethod {mustBeTextScalar,mustBeMember(options.LimitMethod,["percentile","parametric"])} = patworks.io.internal.defaultLimitMethod()
    end
    plan = cell(1,6);
    [plan{:}] = patworks.io.internal.exportPlan(model);
    patworks.io.internal.requireDisclosure(plan{6},options.AllowTrainingData);
    em = patworks.io.internal.exportEMCheck(model,options.AllowNonconvergedEM);
    domain = patworks.io.internal.exportDomain(model,options.CalibrationX, ...
        options.CalibrationMetadata,options.Confidence,string(options.LimitMethod),[],struct());
    report = patworks.io.internal.writeModel(plan,filename,domain);
    report.EM = em;
end
