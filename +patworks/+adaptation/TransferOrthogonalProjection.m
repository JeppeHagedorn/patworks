classdef TransferOrthogonalProjection < patworks.Transformer
    %TransferOrthogonalProjection - Remove between-instrument directions from every spectrum (TOP)
    %   OBJ = patworks.adaptation.TransferOrthogonalProjection() creates a
    %   transfer by orthogonal projection (TOP) step. FITTED =
    %   fit(OBJ,STD2,Metadata=struct('XSource',STD1)) learns the directions in
    %   which the instruments differ from transfer samples measured on both
    %   (STD2 on the secondary, STD1 on the primary). transform(FITTED,X)
    %   removes those directions from any spectrum, from either instrument.
    %   Apply it to the calibration spectra, refit the model on them, and
    %   apply it to every spectrum you predict. Use it when you prefer one
    %   model that ignores the instrument difference; use
    %   PiecewiseDirectStandardization to keep the primary model unchanged, and
    %   patworks.preprocessing.EPO when the nuisance spectra are not paired.
    %
    %   Options:
    %       Basis         - how the directions are found:
    %                       "means" (default) - Andrew and Fearn (2004): PCA of
    %                       the per-instrument mean spectra of the transfer
    %                       samples, centred over the instruments; at most
    %                       (instruments - 1) = 1 direction here, the mean
    %                       difference. Needs no pairing of rows.
    %                       "differences" - SVD of the paired differences
    %                       STD1 - STD2 (uncentred, EPO-like): up to one
    %                       direction per standard, so it also removes
    %                       sample-dependent instrument effects (the default
    %                       up to 0.18)
    %       NumComponents - directions removed (default []: all available for
    %                       "means", 2 for "differences"; at most the number of
    %                       standards; numerically zero directions are dropped)
    %
    %   Properties:
    %       XLoadings       - p-by-K orthonormal between-instrument directions P;
    %                        transform returns X*(I - P*P')
    %       SingularValues - singular values of the matrix decomposed
    %       SourceProvided - false when fit had no Metadata.XSource (identity)
    %
    %   Notes:
    %       Basis="means" follows the paper (PCA of the m-by-p matrix of mean
    %       spectra, m instruments), so with two instruments it removes only
    %       the mean instrument difference; NumComponents > 1 is an error
    %       there. Basis="differences" removes more directions, including
    %       constant offsets, and needs STD1 and STD2 paired row for row; with
    %       few standards it can also remove analyte signal.
    %       Without Metadata.XSource, fit warns (patworks:adaptation:MissingSource)
    %       and the step returns spectra unchanged.
    %       Paired standards passed as the third input instead of Metadata.XSource
    %       are an error (patworks:adaptation:SourceAsResponse), not an identity.
    %       Andrew and Fearn (2004), Chemom. Intell. Lab. Syst. 72, 51-56.
    %       Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       tr = d.role("transfer");               % 40 tablets on both instruments
    %       top = patworks.adaptation.TransferOrthogonalProjection();
    %       top = fit(top, tr.where("Instrument", 2), Metadata=struct('XSource', tr.where("Instrument", 1).X));
    %       model = fit(patworks.regression.PLS(NumComponents=4), transform(top, d.role("calibration")));
    %       test2 = d.role("test").where("Instrument", 2);
    %       rmsep = patworks.metrics.rmse(test2.Y, predict(model, transform(top, test2)))
    %
    %   See also DynamicOrthogonalProjection, patworks.preprocessing.EPO,
    %   PiecewiseDirectStandardization

    properties (SetAccess = private)
        NumComponents = [] % Maximum number of projected directions ([] = default)
        Basis = "means" % "means" (Andrew & Fearn 2004) or "differences"
        XLoadings = [] % Orthonormal p-by-K between-instrument directions
        SingularValues = [] % Singular values of the difference matrix
        SourceProvided = false % Whether paired source standards were fitted
    end

    methods
        function obj = TransferOrthogonalProjection(options)
            arguments
                options.NumComponents {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = []
                options.Basis {mustBeTextScalar, ...
                    mustBeMember(options.Basis, ["means", "differences"])} = "means"
            end
            if ~isempty(options.NumComponents) && ~isscalar(options.NumComponents)
                error('patworks:adaptation:InvalidComponents', ...
                    'NumComponents must be a positive integer scalar or empty.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.Basis = string(options.Basis);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata, y);
            obj.SourceProvided = ~isempty(source);
            obj.XLoadings = zeros(size(X, 2), 0);
            obj.SingularValues = zeros(0, 1);
            if ~obj.SourceProvided
                return
            end
            count = obj.NumComponents;
            if obj.Basis == "means"
                % Andrew & Fearn (2004): PCA of the m-by-p matrix of mean
                % spectra (one row per instrument), centred over instruments.
                % Two instruments give one direction: the mean difference.
                available = 1;
                if isempty(count)
                    count = available;
                elseif count > available
                    error('patworks:adaptation:TooManyComponents', ...
                        ['Basis="means" gives at most %d direction(s) for two ' ...
                        'instruments; use Basis="differences" for more.'], available);
                end
                means = [mean(source, 1); mean(X, 1)];
                centred = means - mean(means, 1);
                [obj.XLoadings, obj.SingularValues] = ...
                    patworks.adaptation.internal.differenceBasis(centred, count);
            else
                if isempty(count)
                    count = 2;
                end
                if count > size(X, 1)
                    error('patworks:adaptation:TooManyComponents', ...
                        'NumComponents cannot exceed the number of transfer samples.');
                end
                [obj.XLoadings, obj.SingularValues] = ...
                    patworks.adaptation.internal.differenceBasis( ...
                    source - X, count);
            end
        end

        function Y = transformCore(obj, X)
            Y = X - (X*obj.XLoadings)*obj.XLoadings.';
        end
    end
end
