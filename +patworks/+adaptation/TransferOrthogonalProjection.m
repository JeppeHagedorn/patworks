classdef TransferOrthogonalProjection < patworks.Transformer
    %TransferOrthogonalProjection - Remove between-instrument directions from every spectrum (TOP)
    %   OBJ = patworks.adaptation.TransferOrthogonalProjection(NumComponents=K)
    %   creates a transfer by orthogonal projection (TOP) step. FITTED =
    %   fit(OBJ,STD2,Metadata=struct('XSource',STD1)) learns the K main directions
    %   in which paired transfer standards differ between the instruments (STD2
    %   on the secondary, STD1 the same samples, row for row, on the primary).
    %   transform(FITTED,X) removes those directions from any spectrum, from
    %   either instrument. Apply it to the calibration spectra, refit the model
    %   on them, and apply it to every spectrum you predict. Use it when you
    %   prefer one model that ignores the instrument difference; use
    %   PiecewiseDirectStandardization to keep the primary model unchanged, and
    %   patworks.preprocessing.EPO when the nuisance spectra are not paired.
    %
    %   Options:
    %       NumComponents - directions removed (default 2; at most the number of
    %                       standards; numerically zero directions are dropped)
    %
    %   Properties:
    %       Loadings       - p-by-K orthonormal between-instrument directions P;
    %                        transform returns X*(I - P*P')
    %       SingularValues - singular values of the difference matrix
    %       SourceProvided - false when fit had no Metadata.XSource (identity)
    %
    %   Notes:
    %       The differences STD1 - STD2 are not centred, so a constant offset
    %       between the instruments is removed too. Analyte signal along the
    %       removed directions is lost as well.
    %       Without Metadata.XSource, fit warns (patworks:adaptation:MissingSource)
    %       and the step returns spectra unchanged.
    %       Andrew and Fearn (2004), Chemom. Intell. Lab. Syst. 72, 51-56 (here
    %       the two-instrument case). Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       tr = d.role("transfer");               % 40 tablets on both instruments
    %       top = patworks.adaptation.TransferOrthogonalProjection(NumComponents=2);
    %       top = fit(top, tr.where("Instrument", 2), Metadata=struct('XSource', tr.where("Instrument", 1).X));
    %       model = fit(patworks.regression.PLS(NumComponents=4), transform(top, d.role("calibration")));
    %       test2 = d.role("test").where("Instrument", 2);
    %       rmsep = patworks.metrics.rmse(test2.Y, predict(model, transform(top, test2)))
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
