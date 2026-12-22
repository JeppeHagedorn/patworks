function step = exportRowStage(item,k,p)
    % Only fixed operation names reach generated source. Parameters come
    % from the fitted step and indices are converted to zero-based offsets.
    a = [];
    b = [];
    name = string(class(item));
    switch name
        case "patworks.preprocessing.WaveletDenoiser"
            op = "wavelet";
            a = [item.FittedLevel, double(item.Extension=="symmetric"), ...
                double(item.NoiseEstimate=="level"),double(item.ThresholdRule=="soft"), ...
                double(item.Threshold=="visu")];
            b = item.Filter;
        case {"patworks.preprocessing.IModPolyBaseline","patworks.preprocessing.BackgroundFit"}
            op = "polynomial";
            m = item.Order+1;
            background = endsWith(name,"BackgroundFit");
            if background
                if item.Asymmetry<=0 || item.Asymmetry>=1
                    error('patworks:io:UnsupportedExport', ...
                        'BackgroundFit requires asymmetry strictly between zero and one to keep positive weights.');
                end
                if size(item.BackgroundSpectra,2)~=1 || item.Baseline=="whittaker"
                    error('patworks:io:UnsupportedExport', ...
                        'BackgroundFit requires one background and polynomial or no baseline for export.');
                end
                if item.Baseline=="none"
                    m = 0;
                end
                a = [m,item.MaxIterations,item.Asymmetry,1,double(item.NonNegativeScale),double(item.RemoveBaseline)];
            else
                a = [m,item.MaxIterations,item.Tolerance,0,0,1];
            end
            b = linspace(-1,1,p).'.^(0:m-1);
            if background
                b = [b item.BackgroundSpectra];
            end

        case {"patworks.preprocessing.AirPLS","patworks.preprocessing.ArPLS","patworks.preprocessing.AsLS"}
            if item.Solver~="banded"
                error('patworks:io:UnsupportedExport','Adaptive baselines require the banded solver.');
            end
            op = "adaptive";
            if endsWith(name,"AsLS")
                a = [1 item.MaxIterations item.Asymmetry];
            elseif endsWith(name,"AirPLS")
                a = [2 item.MaxIterations 0];
            else
                a = [3 item.MaxIterations item.Tolerance];
            end
            penalty = item.Lambda*patworks.preprocessing.internal.whittakerPenalty(p,"banded");
            b = full(diag(penalty));
            for sub = 1:2
                values = zeros(p,1);
                if p>sub
                    values(sub+1:end) = full(diag(penalty,-sub));
                end
                b = [b;values]; %#ok<AGROW>
            end
        case "patworks.preprocessing.EISC"
            op = "eisc";
            [a,b] = item.fittedCorrectionMap();
        case "patworks.preprocessing.SpectralBandFeatures"
            % Interpolate exactly the two physical endpoints and retain the
            % measured interior coordinates, even on descending axes.
            op = "bands";
            [axis,order] = sort(item.InputAxis(:));
            [~,measures] = ismember(item.Measures,["area","height","position"]);
            a = [size(item.Bands,1),double(item.BaselineCorrection),measures(:).'];
            for j=1:size(item.Bands,1)
                low = item.Bands(j,1); high = item.Bands(j,2);
                targets = [low;axis(axis>low & axis<high);high];
                b(end+1,1) = numel(targets); %#ok<AGROW>
                for t=targets.'
                    left = find(axis<=t,1,'last');
                    right = find(axis>=t,1,'first');
                    frac = 0;
                    if left~=right
                        frac = (t-axis(left))/(axis(right)-axis(left));
                    end
                    b = [b;t;order(left)-1;order(right)-1;frac]; %#ok<AGROW>
                end
            end
        case "patworks.preprocessing.BEADS"
            if item.Solver~="pcg"
                error('patworks:io:UnsupportedExport', ...
                    'The original BEADS solver can exceed transfer tolerance. Retain the MATLAB model or refit and validate Solver="pcg".');
            end
            op = "beads";
            [factor,c] = patworks.preprocessing.internal.beadsFilter(item);
            d = item.FilterOrder;
            n = p+2*item.FittedPadding;
            diagonals = zeros(d+1,n);
            for j=0:d
                diagonals(j+1,j+1:end) = full(diag(factor,-j)).';
            end
            a = [d,item.FittedPadding,item.MaxIterations,double(item.Output=="denoised"), ...
                item.Asymmetry,item.Lambdas(:).',c];
            b = diagonals;
        case "patworks.preprocessing.ConstantBaseline"
            op = "subtractMean"; a = item.Indices-1;
        case "patworks.preprocessing.LinearBaseline"
            op = "subtractLine"; a = linspace(0,1,p);
        case "patworks.preprocessing.NonNegativeClip"
            op = "clip"; a = double(item.Mode=="zero");
        case "patworks.preprocessing.MinMaxScaler"
            op = "minmax"; a = [double(item.Clip) item.FeatureRange(:).'];
            b = [item.Scale(:);item.Offset(:)];
        case "patworks.preprocessing.RangeNormalizer"
            op = "range"; a = double(item.UseMin);
        case "patworks.preprocessing.VectorNormalizer"
            op = "vector"; a = item.LNorm;
        case "patworks.preprocessing.PoissonScaler"
            if item.Dimension=="variables"
                op = "divide"; a = item.Scale;
            else
                op = "poisson"; a = item.Offset;
            end
        case {"patworks.preprocessing.SubsetSNV","patworks.preprocessing.CenteredVectorNormalizer"}
            op = "center"; a = item.Indices-1;
            b = [double(endsWith(name,"SubsetSNV")),double(item.ZeroScale=="error")];
        case "patworks.preprocessing.PQN"
            op = "pqn"; a = item.UsableVariables-1;
            b = item.Reference(item.UsableVariables);
        case "patworks.preprocessing.RNV"
            op = "rnv"; a = [item.Percentile item.Epsilon];
        case "patworks.preprocessing.PeakNormalizer"
            op = "factor"; a = zeros(1,p); a(item.PointIndex) = 1; b = 1;
        case "patworks.preprocessing.BandNormalizer"
            op = "factor"; ids = item.Indices; m = numel(ids);
            if m==0
                error('patworks:io:UnsupportedExport','Cannot normalize by an empty band.');
            end
            axis = linspace(0,1,m);
            if ~isempty(item.FittedAxis)
                axis = reshape(item.FittedAxis(ids),1,[]);
            end
            b = 1;
            weights = ones(1,m)/m;
            if item.Aggregation~="mean"
                weights = zeros(1,m);
                if m>1
                    span = axis(end)-axis(1);
                    half = diff(axis)*sign(span)/2;
                    weights = [half 0]+[0 half];
                    b = abs(span);
                end
            end
            if item.BaselineCorrection
                f = linspace(0,1,m);
                if axis(end)~=axis(1)
                    f = (axis-axis(1))/(axis(end)-axis(1));
                end
                left = sum(weights.*(1-f)); right = sum(weights.*f);
                weights(1) = weights(1)-left;
                weights(end) = weights(end)-right;
                if m==1
                    weights = 0;
                end
            end
            a = zeros(1,p); a(ids) = weights;
        case "patworks.preprocessing.OPLEC"
            op = "factor"; a = item.Loadings*item.Alpha; b = -1;
        case "patworks.preprocessing.ReferenceBaseline"
            op = "reference"; a = item.Reference;
            if isempty(a)
                a = zeros(1,p);
            elseif item.ScaleReference
                ids = item.ScalingIndices;
                b = zeros(1,p);
                b(ids) = a(ids)/sum(a(ids).^2);
            end
        case "patworks.preprocessing.IntensityConverter"
            op = "intensity";
            switch item.InputUnit+">"+item.OutputUnit
                case {"absorbance>transmittance","pseudoabsorbance>reflectance"}
                    a = 1;
                case {"transmittance>absorbance","reflectance>pseudoabsorbance"}
                    a = 2;
                case "reflectance>kubelka_munk"
                    a = 3;
                case "kubelka_munk>reflectance"
                    a = 4;
            end
        case "patworks.preprocessing.MedianFilter"
            op = "median"; h = (item.Window-1)/2;
            a = patworks.preprocessing.internal.padRows(1:p,h,h,item.PaddingMode)-1;
            b = item.Window;
        case "patworks.preprocessing.HampelFilter"
            op = "hampel"; a = [(item.Window-1)/2 item.Threshold item.MinDeviation];
        case "patworks.preprocessing.TopHatBaseline"
            op = "topHat"; a = [item.FittedHalfWidth double(item.SmoothBaseline)];
        case "patworks.preprocessing.SNIPBaseline"
            op = "snip"; a = [item.FittedHalfWidth double(item.Decreasing) double(item.Transform=="lls")];
        case "patworks.preprocessing.RubberbandBaseline"
            op = "hull";
        case {"patworks.preprocessing.EPO","patworks.preprocessing.DirectOrthogonalization", ...
                "patworks.preprocessing.OPLSFilter","patworks.preprocessing.OSC","patworks.preprocessing.GLSW"}
            op = "project";
            if endsWith(name,"GLSW")
                mu = zeros(1,p);
                if item.ApplyMean
                    mu = item.Offset;
                end
                w = item.Basis;
                v = w.*(1-item.Attenuations(:).');
            else
                mu = item.MeanX;
                if endsWith(name,"OSC")
                    w = item.Weights; v = item.Loadings; op = "sequential";
                elseif endsWith(name,"EPO")
                    w = item.VExternal; v = w;
                else
                    w = item.XWeightsOrth; v = item.XLoadingsOrth;
                    if endsWith(name,"OPLSFilter")
                        op = "sequential";
                    end
                end
            end
            a = [mu(:);double(endsWith(name,"GLSW"))]; b = [w v];
        case "patworks.preprocessing.FeatureModeScaler"
            op = "fiber";
            mode = find(["none","mean","median"]==item.Center)-1;
            a = [item.Scale(:);mode];
            shape = [1 item.FittedShape];
            b = patworks.multiway.internal.TensorOps.unfold(reshape(0:p-1,shape),item.Mode+1,numel(shape));
        case "patworks.preprocessing.FittedImputer"
            if k~=1 || item.Strategy=="interpolate"
                error('patworks:io:UnsupportedExport', ...
                    ['Use a mean, median or constant imputer as the first step (after an ' ...
                     'optional FeatureSchema) for missing numeric channels.']);
            end
            op = "impute"; a = item.Statistics;
        case "patworks.preprocessing.WhittakerFilter"
            if ~isfinite(item.FittedLambda)
                error('patworks:io:UnsupportedExport','Spectrum-specific lambda needs the native adaptive solver.');
            end
            op = "bandSolve"; a = item.Weights;
            penalty = patworks.preprocessing.internal.whittakerPenalty(p,"banded");
            f = patworks.preprocessing.internal.factorWhittaker(item.FittedLambda*penalty,a,"banded");
            b = full(diag(f.Lower));
            for sub = 1:2
                values = zeros(p,1);
                if p>sub
                    values(sub+1:end) = full(diag(f.Lower,-sub));
                end
                b = [b;values]; %#ok<AGROW>
            end
        case "patworks.preprocessing.VSN"
            op = "vsn"; a = [item.Weights(:);double(item.ZeroScale=="error")];
            b = item.fittedBaselineMap();
        case "patworks.preprocessing.ModifiedSincFilter"
            if item.Dimension~=2
                error('patworks:io:UnsupportedExport','ModifiedSincFilter across sample rows needs a batch.');
            end
            op = "sinc"; a = fliplr(reshape(item.Kernel,1,[]));
            h = (numel(a)-1)/2;
            if item.PaddingMode~="interp"
                b = patworks.preprocessing.internal.padRows(1:p,h,h,item.PaddingMode)-1;
            end
        case {"patworks.preprocessing.GaussianSmoother","patworks.preprocessing.LOWESSSmoother", ...
                "patworks.preprocessing.SplineBaseline","patworks.preprocessing.PolynomialBaseline", ...
                "patworks.preprocessing.PSplineSmoother"}
            if (isprop(item,'RobustIterations') && item.RobustIterations>0) || ...
                    (isprop(item,'FittedLambda') && ~isfinite(item.FittedLambda))
                error('patworks:io:UnsupportedExport', ...
                    'Step %d (%s) adapts its weights to each spectrum. A fixed filter would change it.',k,name);
            end
            op = "fixed";
            [a,b] = fixedOperator(item,p);
        otherwise
            if name=="patworks.preprocessing.PCAImputer"
                error('patworks:io:UnsupportedExport', ...
                    ['Step %d (%s) fills gaps by trimmed score regression, which the ' ...
                     'generated code does not have. Fit and validate a pipeline that ' ...
                     'starts with a mean, median or constant FittedImputer instead.'],k,name);
            end
            error('patworks:io:UnsupportedExport', ...
                'Step %d (%s) cannot be exported. No steps have been skipped.',k,name);
    end
    if ~isreal(a) || ~isreal(b) || any(~isfinite(a(:))) || any(~isfinite(b(:)))
        error('patworks:io:InvalidExportState','Invalid fitted coefficients at step %d.',k);
    end
    step = struct('Kind',"row",'Offset',op,'Scale',double(a(:)),'Matrix',double(b(:)));
end

function [offsets,pairs] = fixedOperator(item,p)
    % Probe only whitelisted homogeneous linear maps. Keep every nonzero
    % weight, including tiny negative side lobes. Never refit a transform.
    blocks = cell(ceil(p/64),1);
    for j=1:numel(blocks)
        indices = (j-1)*64+1:min(j*64,p);
        basis = zeros(numel(indices),p);
        basis(sub2ind(size(basis),1:numel(indices),indices)) = 1;
        blocks{j} = sparse(transform(item,basis));
    end
    matrix = vertcat(blocks{:});
    [i,~,v] = find(matrix);
    offsets = [0 cumsum(full(sum(spones(matrix),1)))];
    pairs = [i-1;v];
end
