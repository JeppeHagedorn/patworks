function values = realSqrt(values)
    %realSqrt - Match NumPy real square roots for negative arguments
    values(values < 0) = NaN;
    values = sqrt(values);
end
