classdef DynamicOrthogonalProjection < patworks.Transformer
    %DynamicOrthogonalProjection - Project out variation estimated from virtual standards (DOP)
    %   OBJ = DynamicOrthogonalProjection() projects out two directions and
    %   chooses the kernel width from the calibration responses.
    %
    %   OBJ = DynamicOrthogonalProjection(NumComponents=K,KernelWidth=H)
    %   keeps at most K directions and uses the Gaussian kernel width H, in
    %   response units. KernelWidth=[] (default) uses Silverman's rule
    %   H = 1.06*std(YSource)*m^(-1/5) for m calibration samples (H = 1
    %   when the calibration responses are constant).
    %
    %   DOP needs no sample measured on both instruments. Fit with
    %       FITTED = FIT(OBJ,XNEW,YNEW,Metadata=struct( ...
    %           'XSource',XCAL,'YSource',YCAL))
    %   where XNEW/YNEW are a few spectra measured under the new conditions
    %   (secondary instrument) with their reference values, and XCAL/YCAL
    %   are the original (primary) calibration spectra and responses. The
    %   two sets need not have the same number of rows. A patworks.SpectralData
    %   XNEW supplies YNEW. The fitted projection is applied, like EPO, to
    %   every spectrum before the calibration model is refitted and before
    %   every prediction. An absent XSource gives a warning and identity.
    %
    %   Method (one pass). For new sample i with reference y_i, a virtual
    %   standard, i.e. the spectrum the sample would have given under the
    %   calibration conditions, is estimated by Nadaraya-Watson kernel
    %   regression of the calibration spectra on the calibration responses:
    %       w_ij  = exp(-(y_i - yc_j)^2/(2*H^2))
    %       xv_i  = sum_j w_ij*xc_j / sum_j w_ij
    %   The weights are evaluated relative to each row's largest weight, so
    %   the nearest calibration sample always keeps weight one and no row
    %   underflows. The uncentered differences D = XNEW - XV span the
    %   estimated effect of the new conditions; its first K right singular
    %   vectors P are removed from every spectrum x by
    %       x_DOP = x*(I - P*P')
    %   which is idempotent and orthogonal to the estimated subspace.
    %   The published method is designed to be updated on line as new
    %   reference values arrive ("dynamic"); refit with the enlarged set of
    %   new samples to do so. Only a single response column is supported.
    %
    %   Reference:
    %       Zeaiter, M., Roger, J.-M. and Bellon-Maurel, V. (2006). Dynamic
    %       orthogonal projection. A new method to maintain the on-line
    %       robustness of multivariate calibrations. Application to
    %       NIR-based monitoring of wine fermentations. Chemometrics and
    %       Intelligent Laboratory Systems, 80(2), 227-235.
    %
    %   Example:
    %       dop = patworks.adaptation.DynamicOrthogonalProjection(NumComponents=4);
    %       dop = dop.fit(Xnew, yNew, Metadata=struct( ...
    %           'XSource', Xcalibration, 'YSource', yCalibration));
    %       model = patworks.regression.PLS(NumComponents=5);
    %       model = model.fit(dop.transform(Xcalibration), yCalibration);
    %       yHat = model.predict(dop.transform(Xsecondary));
    %
    %   DynamicOrthogonalProjection functions:
    %       fit          - Build virtual standards and the difference subspace
    %       transform    - Remove the subspace from any spectra
    %       fitTransform - Fit and project the fitted spectra
    %
    %   DynamicOrthogonalProjection properties:
    %       NumComponents        - Maximum number of projected directions
    %       KernelWidth          - Requested kernel width, empty for automatic
    %       EffectiveKernelWidth - Kernel width used in the fit
    %       VirtualStandards     - Estimated calibration-condition spectra
    %       Loadings             - Orthonormal p-by-K projected directions
    %       SingularValues       - Singular values of the difference matrix
    %       SourceProvided       - Whether calibration spectra were supplied
    %       IsFitted             - Whether calibration has completed
    %       NumFeaturesIn        - Number of input spectral variables
    %       NumFeaturesOut       - Number of output spectral variables
    %
    %   See also TransferOrthogonalProjection, patworks.preprocessing.EPO

    properties (SetAccess = private)
        NumComponents = 2 % Maximum number of projected directions
        KernelWidth = [] % Requested kernel width, empty for automatic
        EffectiveKernelWidth = [] % Kernel width used in the fit
        VirtualStandards = [] % Estimated calibration-condition spectra
        Loadings = [] % Orthonormal p-by-K projected directions
        SingularValues = [] % Singular values of the difference matrix
        SourceProvided = false % Whether calibration spectra were supplied
    end

    methods
        function obj = DynamicOrthogonalProjection(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.KernelWidth = []
            end
            width = options.KernelWidth;
            if ~isempty(width) && ~(isnumeric(width) && isscalar(width) && ...
                    isreal(width) && isfinite(width) && width > 0)
                error('patworks:adaptation:InvalidKernelWidth', ...
                    'KernelWidth must be empty or a positive finite scalar.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.KernelWidth = double(width);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            obj.Loadings = zeros(size(X, 2), 0);
            obj.SingularValues = zeros(0, 1);
            obj.VirtualStandards = [];
            obj.EffectiveKernelWidth = [];
            obj.SourceProvided = isfield(metadata, 'XSource') && ...
                ~isempty(metadata.XSource);
            if ~obj.SourceProvided
                warning('patworks:adaptation:MissingSource', ...
                    'XSource is absent; the transformer will act as identity.');
                return
            end
            source = patworks.internal.matrix(metadata.XSource);
            if size(source, 2) ~= size(X, 2)
                error('patworks:adaptation:SourceWidth', ...
                    'Metadata.XSource must have the spectral width of X.');
            end
            y = responseVector(y, size(X, 1), 'MissingResponses', ...
                'Responses for the new-condition spectra');
            if ~isfield(metadata, 'YSource')
                error('patworks:adaptation:MissingSourceResponses', ...
                    'Metadata.YSource must hold one response per XSource row.');
            end
            sourceY = responseVector(metadata.YSource, size(source, 1), ...
                'MissingSourceResponses', 'Metadata.YSource');
            if obj.NumComponents > size(X, 1)
                error('patworks:adaptation:TooManyComponents', ...
                    'NumComponents cannot exceed the number of new-condition samples.');
            end
            width = obj.KernelWidth;
            if isempty(width)
                width = 1.06*std(sourceY)*numel(sourceY)^(-1/5);
                if ~(width > 0)
                    width = 1;
                end
            end
            obj.EffectiveKernelWidth = width;
            logWeights = -(y - sourceY.').^2 / (2*width^2);
            weights = exp(logWeights - max(logWeights, [], 2));
            weights = weights ./ sum(weights, 2);
            obj.VirtualStandards = weights*source;
            [obj.Loadings, obj.SingularValues] = ...
                patworks.adaptation.internal.differenceBasis( ...
                X - obj.VirtualStandards, obj.NumComponents);
        end

        function Y = transformCore(obj, X)
            Y = X - (X*obj.Loadings)*obj.Loadings.';
        end
    end
end

function y = responseVector(y, count, reason, label)
    if isempty(y)
        error(['patworks:adaptation:' reason], ...
            '%s must be supplied.', label);
    end
    if ~(isnumeric(y) || islogical(y)) || ~isreal(y) || ...
            ~(isvector(y) || isempty(y)) || numel(y) ~= count || any(~isfinite(y))
        error('patworks:adaptation:InvalidResponses', ...
            '%s must be a finite real vector with one value per spectrum.', label);
    end
    y = double(y(:));
end
