function cohort=latentPathCohort(X,geometry)
    %latentPathCohort - Apply fixed score geometry to one independent cohort
    %   C = latentPathCohort(X,G) returns all configured cumulative paths.
    %   Unidentified paths and unrepresentable row values remain NaN.
    %
    %   See also latentPathGeometry, patworks.diagnostics.latentDiagnostics
    if size(X,2)~=geometry.NumFeaturesIn
        error('patworks:estimator:FeatureMismatch','The fitted latent model needs its calibrated feature width.');
    end
    count=geometry.NumRequestedComponents;stable=geometry.NumStableComponents;
    n=size(X,1);q=NaN(n,count);t2=q;increments=q;scores=q;
    centered=(double(cast(X,geometry.InputDType))-geometry.Mean)./geometry.Scale;
    if stable>0
        raw=centered*geometry.Projection(:,1:stable);scores(:,1:stable)=raw;
        standardized=(raw-geometry.ScoreCenter(1:stable))./geometry.ScoreScales;
        whitened=standardized/geometry.ScoreCorrelationCholesky;
        increment=whitened.^2;total=cumsum(increment,2);
        increment(~isfinite(increment))=NaN;total(~isfinite(total))=NaN;
        increments(:,1:stable)=increment;t2(:,1:stable)=total;residual=centered;
        for component=1:stable
            residual=residual-raw(:,component)*geometry.Loadings(:,component).';
            values=sum((residual.*geometry.Scale).^2,2);values(~isfinite(values))=NaN;
            q(:,component)=values;
        end
    end
    cohort=struct('Q',q,'T2',t2,'T2Increment',increments,'Scores',scores, ...
        'DefinedQ',isfinite(q),'DefinedT2',isfinite(t2),'NumSamples',n);
end
