function rows = sampleUnitRows(stream, units, unitCount, drawCount)
    %sampleUnitRows - Draw training units without replacement and return row indices
    selectedUnits = randperm(stream, unitCount, drawCount);
    rows = find(ismember(units, selectedUnits));
end
