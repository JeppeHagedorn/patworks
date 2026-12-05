function result=demoData(name,value)
    %demoData - Store synthetic data for the test-only study-loader shadow
    persistent demos
    if nargin==0, demos=struct(); result=[]; return; end
    key=char(name);
    if nargin==2, demos.(key)=value; result=[];
    else, result=demos.(key); end
end
