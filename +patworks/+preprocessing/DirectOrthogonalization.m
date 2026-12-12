classdef DirectOrthogonalization < patworks.Transformer
    %DirectOrthogonalization - Remove the largest spectral variation unrelated to the response
    %   OBJ = patworks.preprocessing.DirectOrthogonalization(NumComponents=K)
    %   regresses the centered spectra on the centered responses, takes the K
    %   main directions of the part the responses do not explain, and removes
    %   them from every spectrum (direct orthogonalization). Fit needs
    %   responses; transform needs only spectra. Use it to strip large
    %   structured variation (temperature, particle size) before PLS; OSC and
    %   OPLSFilter do the same job with other algorithms.
    %
    %   Options:
    %       NumComponents - number of directions removed (default 1)
    %
    %   Properties:
    %       MeanX, MeanY          - calibration means
    %       XLoadingsOrth         - p-by-K removed directions (orthonormal, so
    %                               XWeightsOrth, the map to scores, is equal)
    %       XScoresOrth           - calibration scores on those directions
    %       RemovedVarianceRatio  - fraction of centered calibration variance removed
    %       RetainedVarianceRatio - 1 - RemovedVarianceRatio
    %
    %   Notes:
    %       It learns from the responses: fit it inside the cross-validation
    %       folds (in a Pipeline), or the CV error is optimistic. Too many
    %       components also remove response-related variation.
    %
    %   References:
    %       Andersson, C.A. (1999). Direct orthogonalization. Chemom. Intell.
    %         Lab. Syst. 47, 51-63.
    %       It follows the paper: the directions are the leading principal
    %       components of centred X with its least-squares fit on Y removed, and
    %       the removed scores are those of X itself, so the removed part need
    %       not be exactly orthogonal to Y.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.DirectOrthogonalization(NumComponents=2), cal);
    %       disp(fitted.RemovedVarianceRatio)
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also OSC, OPLSFilter, EPO

    properties (SetAccess = private)
        NumComponents = 1
        MeanX = []
        MeanY = []
        XWeightsOrth = []
        XLoadingsOrth = []
        XScoresOrth = []
        RetainedVarianceRatio = []
        RemovedVarianceRatio = []
    end

    methods
        function obj = DirectOrthogonalization(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 1
            end
            obj.NumComponents = double(options.NumComponents);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, Y, ~)
            Y = patworks.decomposition.internal.response(X, Y);
            obj.MeanX = mean(X, 1);
            obj.MeanY = mean(Y, 1);
            Xc = X - obj.MeanX;
            Yc = Y - obj.MeanY;
            total = sum(Xc.^2, 'all');
            if total == 0
                error('patworks:preprocessing:ZeroVariance', ...
                    'X has zero variance after mean centering.');
            end
            coefficients = patworks.decomposition.internal.leastSquares(Yc, Xc);
            residual = Xc - Yc*coefficients;
            [~, ~, directions] = patworks.decomposition.internal.svdParts(residual);
            if obj.NumComponents > size(directions, 2)
                error('patworks:preprocessing:TooManyComponents', ...
                    'NumComponents cannot exceed min(number of samples, variables).');
            end
            obj.XLoadingsOrth = directions(:, 1:obj.NumComponents);
            obj.XWeightsOrth = obj.XLoadingsOrth;
            obj.XScoresOrth = Xc * obj.XLoadingsOrth;
            corrected = Xc - obj.XScoresOrth*obj.XLoadingsOrth.';
            obj.RetainedVarianceRatio = sum(corrected.^2, 'all') / total;
            obj.RemovedVarianceRatio = 1 - obj.RetainedVarianceRatio;
        end

        function Y = transformCore(obj, X)
            Xc = X - obj.MeanX;
            Y = Xc - (Xc*obj.XWeightsOrth)*obj.XLoadingsOrth.' + obj.MeanX;
        end
    end
end
