function C = conferenceMatrix(order)
    %conferenceMatrix - Square matrix with zero diagonal and orthogonal +-1 columns
    %   C = conferenceMatrix(M) returns an M-by-M matrix with zeros on the
    %   diagonal, -1 or +1 elsewhere and C.'*C = (M-1)*eye(M). M is 6, 8, 10,
    %   12, 14, 16, 18, 20, 24, 26, 28, 30, 32, 38, 40, 42, 44, 48 or 50. For
    %   22 and 34 no such matrix exists, 36 and 46 are not built. The caller
    %   chooses the order (see definitiveScreening).
    %
    %   For M-1 a prime or a prime power the matrix borders the quadratic
    %   characters of the field with M-1 elements (Paley 1933). For 16 and 40
    %   it is built from the skew-symmetric matrix S of half the order as
    %   [S, S+I; S-I, -S]: with S.' = -S and S.'*S = (M/2-1)*I the off-diagonal
    %   blocks of C.'*C cancel and the diagonal ones are (M-1)*I.
    %
    %   References:
    %       Paley, R.E.A.C. (1933). On orthogonal matrices. Journal of
    %         Mathematics and Physics 12, 311-320.
    %       Xiao, L., Lin, D.K.J. and Bai, F. (2012). Constructing definitive
    %         screening designs using conference matrices. Journal of Quality
    %         Technology 44, 2-8.
    %
    %   See also quadraticCharacter, definitiveScreening
    if order == 16 || order == 40
        half = patworks.doe.internal.conferenceMatrix(order/2);
        identity = eye(order/2);
        % Not -half, which would store the zeros of its diagonal as -0.
        C = [half, half + identity; half - identity, 0 - half];
        return
    end
    q = order - 1;
    border = ones(q, 1);
    if mod(q, 4) == 3                        % skew-symmetric characters
        border = -border;
    end
    C = [0, ones(1, q); border, patworks.doe.internal.quadraticCharacter(q)];
end
