function schema=processSchema()
    %processSchema - Build two bounded process factors for DoE tests
    schema=patworks.doe.FactorSchema(["Temperature","pH"], ...
        Bounds=[20 80;4 8],Units=["degC",""]);
end
