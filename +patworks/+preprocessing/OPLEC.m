classdef OPLEC < patworks.Transformer
    %OPLEC - Correct multiplicative path-length effects estimated with the response
    %   OBJ = patworks.preprocessing.OPLEC(NumComponents=J) estimates each
    %   spectrum's multiplicative path-length factor b (sample thickness,
    %   packing, particle size) as a linear function of the spectrum,
    %   b = x*V*alpha, and divides the spectrum by it (optical path-length
    %   estimation and correction, Chen, Morris and Martin 2006). V holds the
    %   first J right singular vectors of the calibration spectra; alpha is
    %   found at fit from the responses by requiring that b and b*y both lie in
    %   that J-dimensional score space. A linear model (PLS) on the corrected
    %   spectra then predicts y = (x*V*beta)/(x*V*alpha), the OPLEC model.
    %   Use it when spectra follow x = b*(c*S) with an unknown b per sample and
    %   SNV or MSC do not remove the effect because the spectra also change in
    %   shape; it needs the responses at fit.
    %
    %   Options:
    %       NumComponents - J, at least the number of absorbing species
    %                       (default 3)
    %
    %   Properties:
    %       Loadings    - p-by-J right singular vectors V of the calibration X
    %       Alpha       - J-by-1 path-length coefficients (mean calibration
    %                     factor scaled to 1)
    %       Beta        - J-by-1 coefficients of b*y on the scores
    %       PathLengths - calibration factors b (n-by-1)
    %   pathLengths(FITTED,X) returns the factor of each spectrum of X.
    %
    %   Notes:
    %       Supervised: fit it inside the cross-validation folds (Pipeline),
    %       never on the test set. It needs one response column. The spectra
    %       are not centered (the path-length model has no offset); remove
    %       offsets before, not after. A spectrum whose estimated factor is not
    %       positive becomes NaN with warning
    %       patworks:preprocessing:NonPositivePathLength.
    %       Form chosen for PATworks: the paper fits two calibration models
    %       (for b*y and b) and divides their predictions; dividing the spectra
    %       by x*V*alpha first gives the same ratio for any linear model that
    %       follows and keeps OPLEC a preprocessing step in a Pipeline.
    %       Chen ZP, Morris J, Martin E (2006), Anal. Chem. 78(22):7674.
    %
    %   Example:
    %       S = exp(-(((1:200) - [50; 100; 150])/15).^2) + 0.1;
    %       C = rand(30, 3); C = C ./ sum(C, 2);           % closed mixture
    %       X = (0.6 + rand(30, 1)) .* (C * S);             % random path lengths
    %       pipe = patworks.Pipeline({patworks.preprocessing.OPLEC(NumComponents=3), ...
    %           patworks.regression.PLS(NumComponents=3)});
    %       fitted = fit(pipe, X, C(:, 1));
    %       disp(max(abs(predict(fitted, X) - C(:, 1))))
    %
    %   See also EMSC, SNV, MSC, EISC, patworks.regression.PLS

    properties (SetAccess = private)
        NumComponents = 3
        Loadings = []
        Alpha = []
        Beta = []
        PathLengths = []
    end

    methods
        function obj = OPLEC(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 3
            end
            obj.NumComponents = double(options.NumComponents);
        end

        function b = pathLengths(obj, X)
            %pathLengths - Estimated multiplicative path-length factor of each spectrum
            X = obj.validateTransformInput(X);
            b = X * (obj.Loadings * obj.Alpha);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, Y, ~)
            Y = patworks.decomposition.internal.response(X, Y);
            if size(Y, 2) ~= 1
                error('patworks:preprocessing:ResponseSize', ...
                    'OPLEC needs a single response column.');
            end
            nComponents = obj.NumComponents;
            if nComponents >= min(size(X))
                error('patworks:preprocessing:TooManyComponents', ...
                    'NumComponents must be smaller than the number of samples and variables (%d).', min(size(X)));
            end
            [~, ~, rightVectors] = svd(X, 'econ');
            loadings = rightVectors(:, 1:nComponents);
            scores = X * loadings;
            % b = T*alpha and b.*y = T*beta: [T, -y.*T] * [beta; alpha] = 0.
            % The right singular vector of the smallest singular value is
            % the least-squares solution with unit norm.
            equations = [scores, -Y .* scores];
            if size(equations, 1) >= size(equations, 2)
                [~, ~, nullVectors] = svd(equations, 'econ');   % no n-by-n left factor
            else
                % Fewer samples than columns: only the full right factor
                % contains the null space.
                [~, ~, nullVectors] = svd(equations);
            end
            solution = nullVectors(:, end);
            beta = solution(1:nComponents);
            alpha = solution(nComponents+1:end);
            factors = scores * alpha;
            scale = mean(factors);
            if ~(abs(scale) > 0)
                error('patworks:preprocessing:SingularSystem', ...
                    'The path-length factors could not be estimated; check NumComponents and the responses.');
            end
            obj.Loadings = loadings;
            obj.Alpha = alpha / scale;
            obj.Beta = beta / scale;
            obj.PathLengths = factors / scale;
            if any(obj.PathLengths <= 0)
                warning('patworks:preprocessing:NonPositivePathLength', ...
                    '%d calibration spectra have a non-positive path-length factor.', nnz(obj.PathLengths <= 0));
            end
        end

        function Y = transformCore(obj, X)
            factors = X * (obj.Loadings * obj.Alpha);
            bad = ~(factors > 0);
            if any(bad)
                warning('patworks:preprocessing:NonPositivePathLength', ...
                    '%d spectra have a non-positive path-length factor; they are returned as NaN.', nnz(bad));
                factors(bad) = NaN;
            end
            Y = X ./ factors;
        end
    end
end
