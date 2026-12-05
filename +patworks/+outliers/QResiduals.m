classdef QResiduals < patworks.outliers.internal.ModelResiduals
    %QResiduals - Calculate squared original-unit reconstruction errors
    %   OBJ = QResiduals(MODEL, Confidence=0.95, Method="jackson-mudholkar")
    %   calibrates an upper Q-residual limit using "jackson-mudholkar",
    %   "chi-square", or empirical "percentile" thresholds.
    %
    %   See also DModX, HotellingT2

    properties (SetAccess = private)
        Method = "jackson-mudholkar"
    end

    methods
        function obj = QResiduals(model, options)
            arguments
                model
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0), ...
                    mustBeLessThan(options.Confidence,1)} = 0.95
                options.Method {mustBeTextScalar,mustBeMember(options.Method, ...
                    ["jackson-mudholkar","chi-square","percentile"])} = "jackson-mudholkar"
            end
            obj@patworks.outliers.internal.ModelResiduals(model,options.Confidence);
            obj.Method = string(options.Method);
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            if obj.Method == "percentile"
                obj.CriticalValue = patworks.outliers.internal.linearPercentile( ...
                    sum(residual.^2,2),obj.Confidence);
                return
            end
            % Thin singular values give the nonzero covariance eigenvalues,
            % avoiding a feature-by-feature covariance matrix for wide spectra.
            centered = residual-mean(residual,1);
            singular = svd(centered,'econ');
            eigenvalues = singular.^2/(size(residual,1)-1);
            eigenvalues = eigenvalues(eigenvalues > 1e-12);
            if obj.Method == "chi-square"
                theta1 = sum(eigenvalues);
                theta2 = sum(eigenvalues.^2);
                gain = theta2/theta1;
                degrees = theta1^2/theta2;
                obj.CriticalValue = gain* ...
                    patworks.outliers.internal.chiSquareQuantile(obj.Confidence,degrees);
            else
                obj.CriticalValue = patworks.outliers.internal.jacksonMudholkar(eigenvalues,obj.Confidence);
            end
        end

        function values = computeResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            values = sum(residual.^2,2);
        end
    end
end
