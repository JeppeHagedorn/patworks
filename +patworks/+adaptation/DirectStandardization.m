classdef DirectStandardization < patworks.Transformer
    %DirectStandardization - Map secondary-instrument spectra onto the primary instrument (DS)
    %   OBJ = patworks.adaptation.DirectStandardization() creates a direct
    %   standardization (DS) step. FITTED = fit(OBJ,STD2,Metadata=struct('XSource',STD1))
    %   learns one global linear map from transfer standards: STD2 holds them
    %   as measured on the secondary instrument and STD1 the same samples, row
    %   for row, on the primary. transform(FITTED,X2) then maps new secondary
    %   spectra into the primary space, so the primary calibration model
    %   predicts them unchanged. Use it when you have many standards and the
    %   instruments differ across the whole spectrum; use
    %   PiecewiseDirectStandardization (the usual first choice) when the
    %   differences are local along the axis, and SpectralSpaceTransform or
    %   CanonicalCorrelationTransfer when you have few standards.
    %
    %   Options:
    %       BackgroundCorrection - false (default): X2*V*B, no intercept, nothing
    %                              centred; true: the additive background term
    %                              of Wang et al. (1991): both standard sets are
    %                              centred, the map is fitted on the centred
    %                              spectra and Bias = mean(STD1) - mean(STD2)*V*B
    %   The map is the minimum-norm least-squares solution from a thin SVD of
    %   the (centred) secondary standards; tiny singular values are dropped.
    %
    %   Properties:
    %       V              - p-by-r right singular vectors of the secondary standards
    %       B              - r-by-p primary standards in that basis; the map is
    %                        X2*V*B + Bias
    %       Bias           - 1-by-p background term (zeros unless
    %                        BackgroundCorrection=true)
    %       SourceProvided - false when fit had no Metadata.XSource (identity)
    %
    %   Notes:
    %       By default the map has no intercept, as before; a constant offset
    %       between the instruments must then be carried by V*B. With
    %       BackgroundCorrection=true the offset goes into Bias (Wang,
    %       Veltkamp and Kowalski 1991, Anal. Chem. 63, 2750-2756).
    %       Without Metadata.XSource, fit warns (patworks:adaptation:MissingSource)
    %       and the step returns spectra unchanged; XSource must have the size of X.
    %       Paired standards passed as the third input instead of Metadata.XSource
    %       are an error (patworks:adaptation:SourceAsResponse), not an identity.
    %       With fewer standards than variables the map reproduces the standards
    %       exactly; judge it on other secondary samples.
    %       Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       tr = d.role("transfer");               % 40 tablets on both instruments
    %       std1 = tr.where("Instrument", 1);
    %       std2 = tr.where("Instrument", 2);
    %       ds = fit(patworks.adaptation.DirectStandardization(), std2, Metadata=struct('XSource', std1.X));
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test2 = d.role("test").where("Instrument", 2);
    %       patworks.plot.predicted(model, test2, transform(ds, test2), Names=["instrument 2" "instrument 2 + DS"]);
    %
    %   See also PiecewiseDirectStandardization, SpectralSpaceTransform,
    %   CanonicalCorrelationTransfer, patworks.plot.transfer

    properties (SetAccess = private)
        V = [] % Right singular vectors of target standards
        B = [] % Source coefficients in the singular basis
        Bias = [] % Additive background term, 1-by-p
        BackgroundCorrection = false % Whether the map carries a background term
        SourceProvided = false % Whether paired source standards were fitted
    end

    methods
        function obj = DirectStandardization(options)
            arguments
                options.BackgroundCorrection (1,1) {mustBeA(options.BackgroundCorrection, 'logical')} = false
            end
            obj.BackgroundCorrection = options.BackgroundCorrection;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata, y);
            obj.SourceProvided = ~isempty(source);
            obj.Bias = zeros(1, size(X, 2));
            if ~obj.SourceProvided
                obj.V = zeros(size(X, 2), 0);
                obj.B = zeros(0, size(X, 2));
                return
            end
            if obj.BackgroundCorrection
                secondaryMean = mean(X, 1);
                primaryMean = mean(source, 1);
                X = X - secondaryMean;
                source = source - primaryMean;
            end
            [left, singular, obj.V] = ...
                patworks.adaptation.internal.thinSvd(X);
            tolerance = max(size(X))*max(singular)*eps;
            inverse = zeros(size(singular));
            keep = singular > tolerance;
            inverse(keep) = 1 ./ singular(keep);
            obj.B = inverse .* (left.'*source);
            if obj.BackgroundCorrection
                obj.Bias = primaryMean - (secondaryMean*obj.V)*obj.B;
            end
        end

        function Y = transformCore(obj, X)
            if obj.SourceProvided
                Y = (X*obj.V)*obj.B + obj.Bias;
            else
                Y = X;
            end
        end
    end
end
