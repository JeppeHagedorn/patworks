function value = logImprovement(z)
    %logImprovement - Logarithm of the expected improvement of a normal variable
    %   VALUE = logImprovement(Z) returns log(phi(Z) + Z*Phi(Z)) for every
    %   element of Z, with phi and Phi the density and the distribution function
    %   of the standard normal distribution. For f normal with mean m and
    %   standard deviation s, s*exp(logImprovement((m - b)/s)) is the expected
    %   value of max(f - b, 0). The logarithm stays finite where this value is
    %   far too small for a double, so that a search still sees a slope.
    %
    %   Method: the direct formula for Z > -1. Below it with erfcx, and with the
    %   leading term -Z^2/2 - log(2*pi)/2 - 2*log(-Z) for Z <= -1e7. There the
    %   two terms agree to all digits, and between them rounding could make the
    %   argument of the logarithm negative.
    %
    %   Reference:
    %       Ament, S., Daulton, S., Eriksson, D., Balandat, M. and Bakshy, E.
    %         (2023). Unexpected improvements to expected improvement for Bayesian
    %         optimization. Advances in Neural Information Processing Systems 36,
    %         eq. 9 (the sign of Z^2/2 is minus).
    %
    %   See also noisyImprovement
    value = zeros(size(z));
    halfLog = log(2*pi)/2;
    near = z > -1;
    x = z(near);
    value(near) = log(exp(-x.^2/2 - halfLog) + x.*erfc(-x/sqrt(2))/2);
    far = z <= -1e7;
    x = z(far);
    value(far) = -x.^2/2 - halfLog - 2*log(-x);
    between = ~near & ~far;
    x = z(between);
    % 1 - exp(share) is the part of phi that is left. SHARE < 0 in exact numbers.
    share = min(log(erfcx(-x/sqrt(2)).*(-x)) + log(pi/2)/2, -realmin);
    rest = log1p(-exp(share));
    small = share > -log(2);
    rest(small) = log(-expm1(share(small)));
    value(between) = -x.^2/2 - halfLog + rest;
end
