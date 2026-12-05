function result = modelContributions(model,X,options)
    %modelContributions - Explain Q and T2 across model-input variables
    %   DATA = modelContributions(MODEL,X) returns signed QAmplitude and
    %   T2Amplitude matrices and their elementwise squared Contributions.
    %   Row sums of the squared contributions give QResiduals/HotellingT2.
    %   MODEL is a fitted PCA, PLS or compatible preprocessing pipeline.
    %
    %   DATA = modelContributions(...,Convention="native") uses original
    %   estimator-input residual units for Q and the existing native score
    %   variances for T2, or the full metric for rotated/sparse scores.
    %   T2 amplitudes use the orthonormal polar loading
    %   factor; they are not raw nonorthogonal PLS loading reconstructions.
    %
    %   Convention="native" is the supported convention; the retired
    %   "vendor" option raises patworks:NativeOnly. XAxis and Metadata
    %   propagate through fitted preprocessing only.
    %   Undefined retained score variances give NaN T2 with DefinedT2=false.
    %
    %   See also patworks.outliers.QResiduals, patworks.outliers.HotellingT2
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Convention {mustBeTextScalar,mustBeMember(options.Convention,["native","vendor"])} = "native"
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
        options.XAxis = []
    end
    if options.Convention~="native"
        error('patworks:NativeOnly', ...
            'External contribution conventions are retired. Use Convention="native".');
    end
    X=patworks.internal.matrix(X);
    [estimator,prefix]=patworks.outliers.internal.extractModel(model);
    metadata=options.Metadata;
    if ~isempty(options.XAxis)
        if ~isvector(options.XAxis) || numel(options.XAxis)~=size(X,2)
            error('patworks:inspector:InvalidAxis','Supply one coordinate per raw input variable.');
        end
        metadata.XAxis=reshape(options.XAxis,1,[]);
    end
    for index=1:numel(prefix)
        X=prefix{index}.transform(X,Metadata=metadata);
        metadata=prefix{index}.transformMetadata(metadata);
    end
    axis=0:size(X,2)-1;
    if isfield(metadata,'XAxis') && ~isempty(metadata.XAxis)
        axis=reshape(metadata.XAxis,1,[]);
        if numel(axis)~=size(X,2)
            error('patworks:inspector:InvalidAxis','The transformed axis does not match model inputs.');
        end
    end
    if ismethod(estimator,'transformLatent')
        scores=estimator.transformLatent(X);
    else
        scores=estimator.transform(X);
    end
    qAmplitude=patworks.outliers.internal.residualSpectrum(X,estimator);
    if patworks.outliers.internal.modelKind(estimator)=="pca"
        variances=estimator.ExplainedVariance(:).';
    else
        variances=var(estimator.XScores,1,1);
    end
    valid=isfinite(variances) & variances>0;
    defined=all(valid);
    if defined
        [left,singular,right]=svd(estimator.XLoadings.','econ');
        values=diag(singular);
        if any(values<=max(size(estimator.XLoadings))*eps(max(values)))
            error('patworks:inspector:RankDeficientLoadings', ...
                'A wavelength T2 decomposition requires independent retained loadings.');
        end
        polar=left*right.';
        if isprop(estimator,'ScoreWhitening') && ~isempty(estimator.ScoreWhitening)
            tAmplitude=((scores-estimator.ScoreMean)*estimator.ScoreWhitening)*polar;
        else
            tAmplitude=(scores./sqrt(variances))*polar;
        end
        t2=sum(tAmplitude.^2,2);
    else
        tAmplitude=NaN(size(X));
        t2=NaN(size(X,1),1);
    end
    qUnits="original estimator-input units";
    result=struct('QAmplitude',qAmplitude,'T2Amplitude',tAmplitude, ...
        'QContributions',qAmplitude.^2,'T2Contributions',tAmplitude.^2, ...
        'QResiduals',sum(qAmplitude.^2,2),'HotellingT2',t2, ...
        'Scores',scores,'XAxis',axis,'Convention',string(options.Convention), ...
        'DefinedT2',defined,'ValidComponents',valid, ...
        'Units',struct('QAmplitude',qUnits,'T2Amplitude',"dimensionless normalized-score amplitudes"));
end
