classdef TransferOrthogonalProjection < patworks.Transformer
    %TransferOrthogonalProjection - Project out between-instrument variation (TOP)
    %   OBJ = TransferOrthogonalProjection() learns two directions of
    %   between-instrument variation from paired transfer standards.
    %
    %   OBJ = TransferOrthogonalProjection(NumComponents=K) keeps at most K
    %   directions. Directions that are numerically zero are dropped.
    %
    %   Fit with FITTED = FIT(OBJ,XSECONDARY,Metadata=struct('XSource',XPRIMARY))
    %   where row i of XSECONDARY and XPRIMARY are the same transfer sample
    %   measured on the secondary and the primary instrument. The fitted
    %   projection does not map one instrument onto the other: like EPO it
    %   is applied to every spectrum, from either instrument, before the
    %   calibration model is fitted and before every prediction. An absent
    %   source gives a warning and an identity transformation.
    %
    %   Method. For transfer sample i the instrument mean is
    %   m_i = (xP_i + xS_i)/2 and the deviations from it are +/- d_i/2 with
    %   d_i = xP_i - xS_i. The between-instrument subspace is spanned by the
    %   first K right singular vectors P (p-by-K) of the uncentered n-by-p
    %   difference matrix D = [d_1; ...; d_n] (equivalently of the stacked
    %   deviations from the per-sample instrument means, which differ only
    %   by a factor 1/2). D is not column-centered, so a common offset
    %   between the instruments is part of the subspace. Every spectrum x
    %   is then transformed as
    %       x_TOP = x*(I - P*P')
    %   which is idempotent and orthogonal to the learned subspace. This is
    %   the two-instrument case of the method; the published method also
    %   allows more than two instruments.
    %
    %   Reference:
    %       Andrew, A. and Fearn, T. (2004). Transfer by orthogonal
    %       projection: making near-infrared calibrations robust to
    %       between-instrument variation. Chemometrics and Intelligent
    %       Laboratory Systems, 72(1), 51-56.
    %
    %   Example:
    %       top = patworks.adaptation.TransferOrthogonalProjection(NumComponents=3);
    %       top = top.fit(XsecondaryStd, Metadata=struct('XSource', XprimaryStd));
    %       model = patworks.regression.PLS(NumComponents=5);
    %       model = model.fit(top.transform(Xcalibration), yCalibration);
    %       yHat = model.predict(top.transform(Xsecondary));
    %
    %   TransferOrthogonalProjection functions:
    %       fit          - Learn the between-instrument subspace
    %       transform    - Remove the subspace from any spectra
    %       fitTransform - Fit and project the fitted spectra
    %
    %   TransferOrthogonalProjection properties:
    %       NumComponents  - Maximum number of projected directions
    %       Loadings       - Orthonormal p-by-K between-instrument directions
    %       SingularValues - Singular values of the difference matrix
    %       SourceProvided - Whether paired source standards were fitted
    %       IsFitted       - Whether calibration has completed
    %       NumFeaturesIn  - Number of input spectral variables
    %       NumFeaturesOut - Number of output spectral variables
    %
    %   See also DynamicOrthogonalProjection, patworks.preprocessing.EPO,
    %   PiecewiseDirectStandardization

    properties (SetAccess = private)
        NumComponents = 2 % Maximum number of projected directions
        Loadings = [] % Orthonormal p-by-K between-instrument directions
        SingularValues = [] % Singular values of the difference matrix
        SourceProvided = false % Whether paired source standards were fitted
    end

    methods
        function obj = TransferOrthogonalProjection(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
            end
            obj.NumComponents = double(options.NumComponents);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata);
            obj.SourceProvided = ~isempty(source);
            obj.Loadings = zeros(size(X, 2), 0);
            obj.SingularValues = zeros(0, 1);
            if ~obj.SourceProvided
                return
            end
            if obj.NumComponents > size(X, 1)
                error('patworks:adaptation:TooManyComponents', ...
                    'NumComponents cannot exceed the number of transfer samples.');
            end
            [obj.Loadings, obj.SingularValues] = ...
                patworks.adaptation.internal.differenceBasis( ...
                source - X, obj.NumComponents);
        end

        function Y = transformCore(obj, X)
            Y = X - (X*obj.Loadings)*obj.Loadings.';
        end
    end
end
