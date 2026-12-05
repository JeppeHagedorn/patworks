function data=loadStudy(name)
    %loadStudy - Read the controlled synthetic study fixture for a lesson
    %   DATA = loadStudy(NAME) returns the registered test-only data.
    %
    %   See also learnstructuredtest.demoData
    data=learnstructuredtest.demoData(name);
end
