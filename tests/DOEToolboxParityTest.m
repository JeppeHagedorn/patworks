classdef DOEToolboxParityTest < matlab.unittest.TestCase
    %DOEToolboxParityTest - Compare the reference designs with the toolbox
    %   Where the Statistics and Machine Learning Toolbox is installed, this
    %   class compares what fracfact, ccdesign and bbdesign return with the
    %   fixture that the native generators are tested against
    %   (doetest.classicReference), row for row: the row order fixes the run
    %   IDs of a plan. It calls no PATworks code. Without the toolbox every
    %   test is skipped.
    %
    %   Everything the toolbox does is written to the test log in messages
    %   marked DOE-PARITY (search the log for that word), also when a test
    %   passes. A design that differs from the reference is logged completely
    %   (one text of "-", "0" and "+" per run, as in the fixture), so the log
    %   is enough to align the row order. An input that the toolbox refuses is
    %   logged and does not fail the test: it never produced a plan.
    properties (TestParameter)
        % Words without a sign, single letters in order.
        Fraction = struct('half3','a b ab','full3','a b c','half4','a b c abc', ...
            'quarter5','a b c ab ac','half5','a b c d abcd','quarter6','a b c d abc bcd', ...
            'otherQuarter6','a b c d bcd acd','saturated7','a b c ab ac bc abc', ...
            'sixteenth8','a b c d bcd acd abc abd','half7','a b c d e f abcdef')
        % Letters out of order, signs, dependent and repeated words.
        UnusualFraction = struct('swapped3','b a ab','rotated4','c a b abc', ...
            'generatedFirst3','ab b a','negativeHalf4','a b c -abc', ...
            'negativeMiddle5','a b -ab c abc','noSingleLetter3','ab ac bc', ...
            'repeatedWord4','a b ab ab')
        % Words the native grammar refuses.
        RefusedFraction = struct('gap','a c ac','noFirstLetter','b c bc','upperCase','A B AB')
        CompositeFactors = struct('k2',2,'k3',3,'k4',4,'k5',5,'k6',6)
        BoxBehnkenFactors = struct('k3',3,'k4',4,'k5',5,'k6',6,'k7',7,'k8',8,'k9',9, ...
            'k10',10,'k11',11,'k12',12,'k13',13,'k16',16)
        UntabulatedFactors = struct('k14',14,'k15',15,'k17',17,'k20',20)
    end
    properties (Access=private)
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
            testCase.Reference=doetest.classicReference();
        end
    end
    methods (TestMethodSetup)
        function requireToolbox(testCase)
            testCase.assumeTrue(license('test','Statistics_Toolbox') && ...
                ~isempty(which('fracfact')) && ~isempty(which('ccdesign')) && ...
                ~isempty(which('bbdesign')), ...
                "Statistics and Machine Learning Toolbox is not installed and licensed: parity is not checked.");
        end
    end
    methods (Test)
        function toolboxAnswersTheCallsUsedUntilNow(testCase)
            % No try/catch: a mistake in the calls themselves must fail here
            % instead of turning every other test into a logged refusal.
            product=ver('stats'); productVersion="unknown";
            if ~isempty(product), productVersion=string(product(1).Version); end
            logLine(testCase,"MATLAB "+string(version)+", toolbox version "+productVersion);
            testCase.verifySize(fracfact('a b ab'),[4 3]);
            testCase.verifySize(ccdesign(2,'Type','faced','Fraction',0,'Center',0),[8 2]);
            testCase.verifySize(ccdesign(2,'Type','inscribed','Fraction',0,'Center',0),[8 2]);
            testCase.verifySize(bbdesign(3,'Center',0),[12 3]);
            testCase.verifySize(bbdesign(6,'Center',0),[48 6]);
        end
        function fracfactEqualsTheReference(testCase,Fraction)
            entry=fractionEntry(testCase.Reference,Fraction);
            [refusal,values]=ask(@() fracfact(Fraction));
            compareRows(testCase,"fracfact '"+string(Fraction)+"'",refusal,values,entry.Values);
        end
        function fracfactProbesEqualTheReference(testCase,UnusualFraction)
            entry=fractionEntry(testCase.Reference,UnusualFraction);
            [refusal,values]=ask(@() fracfact(UnusualFraction));
            compareRows(testCase,"fracfact '"+string(UnusualFraction)+"'",refusal,values,entry.Values);
        end
        function fracfactInputsTheNativeGrammarRefuses(testCase,RefusedFraction)
            % Log only: shows what a user of such a string got until now.
            label="fracfact '"+string(RefusedFraction)+"' (refused by the native grammar)";
            if any(isstrprop(RefusedFraction,'upper'))
                % If the highest letter sets the size, upper case alone asks
                % for 2^28 runs. Four runs for 'b c bc' rule that out.
                [refusal,values]=ask(@() fracfact('b c bc'));
                if refusal~="" || size(values,1)~=4
                    logLine(testCase,label+": not called, 'b c bc' does not give four runs");
                    return
                end
            end
            [refusal,values]=ask(@() fracfact(RefusedFraction));
            logAnswer(testCase,label,refusal,values);
        end
        function factorCountsTheNativeDesignsRefuse(testCase)
            % Log only, as above: one composite and two Box-Behnken factors.
            [refusal,values]=ask(@() ccdesign(1,'Type','faced','Fraction',0,'Center',0));
            logAnswer(testCase,"ccdesign k=1 (refused by the native design)",refusal,values);
            [refusal,values]=ask(@() bbdesign(2,'Center',0));
            logAnswer(testCase,"bbdesign k=2 (refused by the native design)",refusal,values);
        end
        function fracfactAliasClassesEqualTheReference(testCase,Fraction)
            entry=fractionEntry(testCase.Reference,Fraction);
            label="fracfact '"+string(Fraction)+"' confounding";
            [refusal,~,confounding]=ask(@() fracfact(Fraction));
            if refusal~=""
                logLine(testCase,label+": refused by the toolbox: "+refusal);
                return
            end
            readable=iscell(confounding) && ismatrix(confounding) && size(confounding,2)==3 && ...
                all(cellfun(@(item) ischar(item) || (isstring(item) && isscalar(item)),confounding),'all');
            if ~readable
                shown=oneLine(formattedDisplayText(confounding));
                logLine(testCase,label+": not an n-by-3 cell of text: "+shown);
                testCase.verifyFail("The confounding output of fracfact is not an n-by-3 cell of text: "+shown);
                return
            end
            confounding=string(confounding);
            terms=replace(confounding(:,1),"*",":");
            isTerm=~cellfun(@isempty,regexp(cellstr(terms),'^X\d+(:X\d+)?$','once'));
            terms=terms(isTerm); chains=replace(confounding(isTerm,3),"*",":");
            differences=strings(0,1);
            for k=1:numel(terms)
                row=find(entry.Terms==terms(k),1);
                if isempty(row)
                    differences(end+1,1)=terms(k)+" is not a term of the reference"; %#ok<AGROW>
                elseif ~isequal(chainTerms(chains(k)),chainTerms(entry.Chains(row)))
                    differences(end+1,1)=terms(k)+": toolbox "+chains(k)+", reference "+entry.Chains(row); %#ok<AGROW>
                end
            end
            if numel(terms)~=numel(entry.Terms)
                differences(end+1,1)=sprintf("%d terms in the toolbox, %d in the reference", ...
                    numel(terms),numel(entry.Terms));
            end
            if isempty(differences)
                logLine(testCase,label+": alias classes equal the reference ("+numel(terms)+" terms)");
            else
                logLine(testCase,label+": differs: "+strjoin(reshape(differences,1,[]),"; "));
            end
            if ~isempty(differences) || strcmp(Fraction,'a b c ab ac')
                shown=confounding(:,1)+" | "+confounding(:,2)+" | "+confounding(:,3);
                logLine(testCase,label+" output: "+oneLine(strjoin(reshape(shown,1,[])," ; ")));
            end
            testCase.verifyEmpty(differences,strjoin(["Alias classes differ.",reshape(differences,1,[])],newline));
        end
        function ccdesignEqualsTheReference(testCase,CompositeFactors)
            p=CompositeFactors; composites=testCase.Reference.CentralComposite;
            entry=composites([composites.NumFactors]==p);
            [refusal,values]=ask(@() ccdesign(p,'Type','faced','Fraction',0,'Center',0));
            compareRows(testCase,"ccdesign k="+p,refusal,values,entry.Values);
        end
        function inscribedCompositeEqualsCcdesign(testCase,CompositeFactors)
            % The faced reference with its cube at +-1/alpha, alpha = 2^(p/4):
            % the closed form that DOEResponseSurfaceDesignsTest checks.
            p=CompositeFactors; composites=testCase.Reference.CentralComposite;
            entry=composites([composites.NumFactors]==p);
            expected=entry.Values; expected(1:2^p,:)=expected(1:2^p,:)/2^(p/4);
            label="ccdesign inscribed k="+p;
            [refusal,values]=ask(@() ccdesign(p,'Type','inscribed','Fraction',0,'Center',0));
            if refusal~=""
                logLine(testCase,label+": refused by the toolbox: "+refusal);
                return
            end
            if ~isequal(size(values),size(expected))
                summary=label+": not the design of the reference, "+shape(values)+" against "+shape(expected);
                logLine(testCase,summary); logRows(testCase,label,values);
                testCase.verifyFail(summary);
                return
            end
            deviation=max(abs(values-expected),[],'all'); equal=deviation<=1e-12;
            summary=label+": "+shape(values)+", largest difference from the reference "+ ...
                sprintf("%.3g",deviation);
            logLine(testCase,summary);
            if ~equal, logRows(testCase,label,values); end
            testCase.verifyTrue(equal,summary);
        end
        function bbdesignEqualsTheReference(testCase,BoxBehnkenFactors)
            k=BoxBehnkenFactors; boxes=testCase.Reference.BoxBehnken;
            entry=boxes([boxes.NumFactors]==k);
            [refusal,values]=ask(@() bbdesign(k,'Center',0));
            compareBlocks(testCase,"bbdesign k="+k,refusal,values,entry.Values);
        end
        function bbdesignUsesAllPairsWhereThePaperHasNoDesign(testCase,UntabulatedFactors)
            k=UntabulatedFactors; pairs=nchoosek(1:k,2);
            expected=zeros(4*size(pairs,1),k);
            for b=1:size(pairs,1)
                expected(4*(b-1)+(1:4),pairs(b,:))=[-1 -1;-1 1;1 -1;1 1];
            end
            [refusal,values]=ask(@() bbdesign(k,'Center',0));
            compareBlocks(testCase,"bbdesign k="+k,refusal,values,expected);
        end
    end
end

function entry=fractionEntry(reference,generators)
    fractions=reference.FractionalFactorial;
    entry=fractions([fractions.Generators]==string(generators));
end

function [refusal,varargout]=ask(call)
    % Call the toolbox; an error becomes the text REFUSAL ("" when it answers).
    refusal=""; varargout=cell(1,nargout-1);
    try
        [varargout{:}]=call();
    catch problem
        refusal=string(problem.identifier)+": "+oneLine(problem.message);
    end
end

function compareRows(testCase,label,refusal,values,expected)
    % The toolbox design must equal EXPECTED row for row.
    if refusal~=""
        logLine(testCase,label+": refused by the toolbox: "+refusal);
        return
    end
    [values,note]=wholeLevels(values);
    [equal,sameRuns]=agreement(values,expected);
    summary=label+": "+comparison(values,expected,equal,sameRuns)+note;
    logLine(testCase,summary);
    if ~equal, logRows(testCase,label,values); end
    testCase.verifyTrue(equal,summary);
end

function compareBlocks(testCase,label,refusal,values,expected)
    % As compareRows, with a report of the Box-Behnken blocks in every case.
    if refusal~=""
        logLine(testCase,label+": refused by the toolbox: "+refusal);
        return
    end
    [values,note]=wholeLevels(values);
    [equal,sameRuns]=agreement(values,expected);
    summary=label+": "+comparison(values,expected,equal,sameRuns)+note;
    report=blockReport(values);
    logLine(testCase,summary);
    logLine(testCase,label+" blocks: "+report);
    if ~equal, logRows(testCase,label,values); end
    testCase.verifyTrue(equal,summary+newline+report);
end

function logAnswer(testCase,label,refusal,values)
    % Record what the toolbox did with an input, without a verdict.
    if refusal~=""
        logLine(testCase,label+": refused by the toolbox: "+refusal);
        return
    end
    [values,note]=wholeLevels(values);
    logLine(testCase,label+": accepted, "+shape(values)+note);
    logRows(testCase,label,values);
end

function [equal,sameRuns]=agreement(values,expected)
    % Row-for-row equality, and equality as a set of runs in any order.
    equal=isequal(values,expected);
    sameRuns=equal || (isequal(size(values),size(expected)) && ...
        isequal(sortrows(values),sortrows(expected)));
end

function text=comparison(values,expected,equal,sameRuns)
    if equal
        text="equals the reference row for row, "+shape(values);
    elseif sameRuns
        text="the same runs as the reference in another order, "+shape(values);
    else
        text="not the design of the reference, "+shape(values)+" against "+shape(expected);
    end
end

function text=shape(values)
    text=strjoin(string(size(values)),"-by-");
end

function [values,note]=wholeLevels(values)
    % Remove round-off below 1e-12 (and negative zeros) from coded levels.
    values=double(values); note=""; nearest=round(values)+0;
    deviation=max(abs(values(:)-nearest(:)));
    if isempty(values) || ~(deviation<=1e-12), return; end
    if deviation>0, note=sprintf(", levels rounded by up to %.3g",deviation); end
    values=nearest;
end

function logLine(testCase,text)
    testCase.log(matlab.unittest.Verbosity.Terse,"DOE-PARITY "+text);
end

function logRows(testCase,label,values)
    % The matrix, one text of "-", "0" and "+" per run (at most 1024 runs;
    % the largest design compared here has 760).
    values=values(1:min(size(values,1),1024),:);
    if isempty(values) || ~all(ismember(values,[-1 0 1]),'all')
        logLine(testCase,label+" values: "+oneLine(formattedDisplayText(values)));
        return
    end
    symbols='-0+'; rows=string(reshape(symbols(values+2),size(values)));
    for first=1:64:numel(rows)
        last=min(first+63,numel(rows));
        logLine(testCase,label+sprintf(" rows %d-%d: ",first,last)+ ...
            strjoin(reshape(rows(first:last),1,[])," "));
    end
end

function text=oneLine(text)
    text=strtrim(regexprep(string(text),'\s+',' '));
end

function terms=chainTerms(chain)
    % The terms of an alias chain, sorted; signs are not compared.
    terms=unique(string(regexp(char(chain),'X\d+(:X\d+)?','match')));
end

function report=blockReport(values)
    % Blocks of a Box-Behnken design in order of appearance and the order of
    % the runs inside them. A block is a run of rows that move the same
    % factors; each is listed with its slowest factor first when the first
    % block is in standard order.
    if isempty(values), report="no runs"; return; end
    moving=values~=0;
    first=find([true;any(moving(2:end,:)~=moving(1:end-1,:),2)]);
    count=diff([first;size(values,1)+1]);
    members=find(moving(1,:)); s=numel(members);
    runs=values(1:count(1),members);
    rule="other"; reverse=false; native=false;
    if isStandardOrder(runs)
        rule="standard order, first factor slowest"; native=true;
    elseif isStandardOrder(fliplr(runs))
        rule="standard order, first factor fastest"; native=true;
        reverse=true; runs=fliplr(runs);
    elseif s>1 && size(runs,1)==2^(s-1) && isscalar(unique(prod(runs,2)))
        half=prod(runs(1,:));
        rule=sprintf("other (half fraction, product %+d)",half);
        if isStandardOrder(runs(:,1:s-1))
            rule=sprintf("half fraction in standard order of the first %d factors, last = %+d * product",s-1,half);
            native=half>0;
        end
    end
    blocks=strings(1,numel(first)); shared=isscalar(unique(count));
    for b=1:numel(first)
        members=find(moving(first(b),:));
        if reverse, members=fliplr(members); end
        blocks(b)=strjoin(string(members)," ");
        shared=shared && isequal(values(first(b)+(0:count(1)-1),members),runs);
    end
    report=sprintf("%d rows; %d blocks of %s rows; first block: %s; every block has the first block's run matrix: %d; blocks (slowest factor first): %s", ...
        size(values,1),numel(first),mat2str(reshape(unique(count),1,[])),rule,shared,strjoin(blocks," | "));
    if ~native, report=report+"; run matrix of the first block: "+mat2str(runs); end
end

function standard=isStandardOrder(runs)
    % Two-level full factorial, first column slowest, -1 before +1.
    [numRuns,s]=size(runs);
    standard=numRuns==2^s && ...
        isequal(runs,2*mod(floor((0:numRuns-1).'./2.^(s-1:-1:0)),2)-1);
end
