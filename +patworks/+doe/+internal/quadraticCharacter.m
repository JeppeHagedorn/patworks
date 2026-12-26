function values = quadraticCharacter(q)
    %quadraticCharacter - Quadratic characters of all differences in a finite field
    %   VALUES = quadraticCharacter(Q) returns the Q-by-Q matrix with entry
    %   (i,j) equal to +1 when e(i)-e(j) is a nonzero square of the field with
    %   Q elements, -1 when it is not a square and 0 on the diagonal. Q is an
    %   odd prime or 9, 25, 27 or 49; the caller chooses it.
    %
    %   Element e(i) has the digits of i-1 in base p, lowest digit first, as
    %   the coefficients of a polynomial in x over the integers modulo the
    %   prime p. For Q = p that is the integer i-1 itself. The matrix is
    %   symmetric when mod(Q,4) is 1 and skew-symmetric when it is 3.
    %
    %   References:
    %       Paley, R.E.A.C. (1933). On orthogonal matrices. Journal of
    %         Mathematics and Physics 12, 311-320.
    %
    %   See also conferenceMatrix, plackettBurman
    switch q                                 % x^degree in terms of lower powers
        case 9
            p = 3; degree = 2; reduction = [2 0];      % x^2 = 2
        case 25
            p = 5; degree = 2; reduction = [2 0];      % x^2 = 2
        case 27
            p = 3; degree = 3; reduction = [1 1 0];    % x^3 = 1 + x
        case 49
            p = 7; degree = 2; reduction = [6 0];      % x^2 = 6
        otherwise
            p = q; degree = 1; reduction = 0;
    end
    weight = p.^(0:degree-1);
    elements = mod(floor((0:q-1).'./weight), p);
    character = -ones(q, 1); character(1) = 0;
    for i = 2:q                              % mark the square of every nonzero element
        product = conv(elements(i, :), elements(i, :));
        for d = numel(product):-1:degree+1
            product(d-degree:d-1) = product(d-degree:d-1) + product(d)*reduction;
        end
        character(1 + mod(product(1:degree), p)*weight.') = 1;
    end
    values = zeros(q);
    for j = 1:q
        values(:, j) = character(1 + mod(elements - elements(j, :), p)*weight.');
    end
end
