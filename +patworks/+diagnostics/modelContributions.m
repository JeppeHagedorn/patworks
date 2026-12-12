function result = modelContributions(model,X,options)
    %modelContributions - Split each sample's Q and T² over the model's input variables
    %   DATA = patworks.diagnostics.modelContributions(MODEL, X) returns, for
    %   every sample and model-input variable, the signed residual (Q
    %   amplitude) and normalized-score amplitude (T² amplitude), and their
    %   squares, whose row sums are the sample's Q and T². Use it to find
    %   where in the spectrum an unusual sample differs; use
    %   patworks.plot.contributions to plot one sample.
    %
    %   DATA = modelContributions(SIMCAMODEL, X, Class=LABEL) does the same
    %   for one class model of a fitted patworks.classification.SIMCA: Q and
    %   T² are those of that class's PCA (centred, and scaled when the SIMCA
    %   has Scale=true, with that class's mean and SD), so the row sums equal
    %   the QResiduals and HotellingT2 columns of that class in
    %   diagnostics(SIMCAMODEL, X).
    %
    %   Inputs:
    %       MODEL - fitted PCA or PLS (or another model accepted by
    %               patworks.outliers.QResiduals), or a fitted SIMCA (with
    %               Class=), or a Pipeline ending in one
    %       X     - numeric spectra in raw units; the pipeline prefix is applied
    %
    %   Options:
    %       Axis       - one coordinate per raw variable; passed through the
    %                    prefix to DATA.Axis ([] = 0-based indices)
    %       Metadata   - metadata for the fitted preprocessing (struct())
    %       Convention - "native" only; "vendor" is retired and errors
    %       Class      - SIMCA only (required there): the class whose PCA
    %                    model is used, a label of MODEL.Classes
    %
    %   Result (struct):
    %       QContributions, T2Contributions - N-by-P squared amplitudes
    %       QAmplitude, T2Amplitude         - N-by-P signed amplitudes
    %       QResiduals, HotellingT2         - N-by-1 row sums
    %       Axis      - model-input axis (after a RangeSelector, the kept
    %                   window); also as XAxis
    %       Scores, DefinedT2, ValidComponents, Convention, Units
    %       Class     - SIMCA only: the class label used
    %
    %   Notes:
    %       Contributions are in model-input (preprocessed) units. Square the
    %       signed amplitudes before summing. The T² split uses the orthonormal
    %       polar factor of the loadings: one well-defined allocation, not a
    %       unique physical attribution. T² is that of
    %       patworks.outliers.HotellingT2 (score variances on an N-1
    %       divisor, also for PLS). Guide: docs/DIAGNOSTICS.md.
    %       Formerly patworks.inspector.modelContributions; that name still works.
    %       XAxis= is a deprecated alias of Axis= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       C = patworks.diagnostics.modelContributions(model, test.X, Axis=d.Axis);
    %       [~, worst] = max(C.QResiduals);
    %       [~, where] = max(C.QContributions(worst, :));
    %       fprintf("Test sample %d: largest Q contribution at %g %s\n", worst, C.Axis(where), d.AxisUnits);
    %
    %   See also patworks.plot.contributions, patworks.outliers.QResiduals,
    %   patworks.outliers.HotellingT2, patworks.diagnostics.latentDiagnostics
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Convention {mustBeTextScalar,mustBeMember(options.Convention,["native","vendor"])} = "native"
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
        options.Axis = []
        options.Class = []
        options.XAxis   % deprecated alias of Axis
    end
    options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.diagnostics.modelContributions", []);
    if options.Convention~="native"
        error('patworks:diagnostics:NativeOnly', ...
            'External contribution conventions are retired. Use Convention="native".');
    end
    X=patworks.internal.matrix(X);
    [estimator,prefix,classIndex]=contributionModel(model,options.Class);
    metadata=options.Metadata;
    if ~isempty(options.Axis)
        if ~isvector(options.Axis) || numel(options.Axis)~=size(X,2)
            error('patworks:diagnostics:InvalidAxis','Supply one coordinate per raw input variable.');
        end
        metadata.XAxis=reshape(options.Axis,1,[]);
    end
    for index=1:numel(prefix)
        X=prefix{index}.transform(X,Metadata=metadata);
        metadata=prefix{index}.transformMetadata(metadata);
    end
    axis=0:size(X,2)-1;
    if isfield(metadata,'XAxis') && ~isempty(metadata.XAxis)
        axis=reshape(metadata.XAxis,1,[]);
        if numel(axis)~=size(X,2)
            error('patworks:diagnostics:InvalidAxis','The transformed axis does not match model inputs.');
        end
    end
    if ~isempty(classIndex)
        % One SIMCA class model: its PCA in class-centred (and scaled) units.
        classModel=estimator.ClassModels{classIndex};
        if size(X,2)~=numel(classModel.Mean)
            error('patworks:estimator:FeatureMismatch','Predictor width differs from fitted SIMCA.');
        end
        X=(X-classModel.Mean)./classModel.Scale;
        loadings=classModel.Loadings;
        scores=X*loadings;
        qAmplitude=X-scores*loadings.';
        variances=reshape(classModel.Eigenvalues(1:classModel.NumComponents),1,[]);
        whitening=[];
    else
        if ismethod(estimator,'transformLatent')
            scores=estimator.transformLatent(X);
        else
            scores=estimator.transform(X);
        end
        qAmplitude=patworks.outliers.internal.residualSpectrum(X,estimator);
        if patworks.outliers.internal.modelKind(estimator)=="pca"
            variances=estimator.ExplainedVariance(:).';
        else
            variances=var(estimator.XScores,0,1);   % N-1 divisor, as HotellingT2
        end
        loadings=estimator.XLoadings;
        whitening=[];
        if isprop(estimator,'ScoreWhitening') && ~isempty(estimator.ScoreWhitening)
            whitening=estimator.ScoreWhitening;
        end
    end
    valid=isfinite(variances) & variances>0;
    defined=all(valid);
    if defined && isempty(loadings)
        % A class model with no component: T² is 0 for every sample.
        tAmplitude=zeros(size(X));
        t2=zeros(size(X,1),1);
    elseif defined
        [left,singular,right]=svd(loadings.','econ');
        values=diag(singular);
        if any(values<=max(size(loadings))*eps(max(values)))
            error('patworks:diagnostics:RankDeficientLoadings', ...
                'A wavelength T2 decomposition requires independent retained loadings.');
        end
        polar=left*right.';
        if ~isempty(whitening)
            tAmplitude=((scores-estimator.ScoreMean)*whitening)*polar;
        else
            tAmplitude=(scores./sqrt(variances))*polar;
        end
        t2=sum(tAmplitude.^2,2);
    else
        tAmplitude=NaN(size(X));
        t2=NaN(size(X,1),1);
    end
    qUnits="original estimator-input units";
    if ~isempty(classIndex)
        qUnits="class-centred estimator-input units";
        if estimator.Scale
            qUnits="class-autoscaled estimator-input units";
        end
    end
    result=struct('QAmplitude',qAmplitude,'T2Amplitude',tAmplitude, ...
        'QContributions',qAmplitude.^2,'T2Contributions',tAmplitude.^2, ...
        'QResiduals',sum(qAmplitude.^2,2),'HotellingT2',t2, ...
        'Scores',scores,'Axis',axis,'XAxis',axis,'Convention',string(options.Convention), ...
        'DefinedT2',defined,'ValidComponents',valid, ...
        'Units',struct('QAmplitude',qUnits,'T2Amplitude',"dimensionless normalized-score amplitudes"));
    if ~isempty(classIndex)
        result.Class=estimator.Classes(classIndex);
    end
end

function [estimator,prefix,classIndex]=contributionModel(model,label)
    % The latent model and its prefix; for SIMCA also the class model index.
    classIndex=[];
    final=model;prefix={};
    while isa(final,'patworks.Pipeline') && ~isempty(final.Steps)
        prefix=[prefix,final.Steps(1:end-1)]; %#ok<AGROW>
        final=final.Steps{end};
    end
    if ~isa(final,'patworks.classification.SIMCA')
        if ~isempty(label)
            error('patworks:diagnostics:ClassOption', ...
                'Class= selects a class model of a fitted SIMCA; this model is a %s.',class(final));
        end
        [estimator,prefix]=patworks.outliers.internal.extractModel(model);
        return
    end
    if ~isequal(model.IsFitted,true) || ~final.IsFitted
        error('patworks:estimator:NotFitted','Supply a fitted model or pipeline.');
    end
    if isempty(label)
        error('patworks:diagnostics:ClassRequired', ...
            'A SIMCA model has one PCA per class: give Class= (one of its Classes).');
    end
    labels=string(final.Classes);
    if ischar(label),label=string(label);end
    if ~isscalar(label) || ismissing(string(label))
        error('patworks:diagnostics:UnknownClass','Class must be one class label.');
    end
    classIndex=find(labels==string(label),1);
    if isempty(classIndex)
        error('patworks:diagnostics:UnknownClass','Unknown class "%s" (the model has %s).', ...
            string(label),strjoin(labels,", "));
    end
    estimator=final;
end
