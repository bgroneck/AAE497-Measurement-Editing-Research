function report = validateAllFilters(runSimulations)
% Check all slots and optionally run short simulations outside normal results.
% Usage: validateAllFilters(false); validateAllFilters(true);
if nargin<1, runSimulations=true; end
root=setupFilteringPaths();
entries=jsondecode(fileread(fullfile(root,'filter_registry.json')));
assert(numel(entries)==12,'Expected twelve filter slots.');
outputRoot=fullfile(root,'validation-output',char(datetime('now','Format','yyyyMMdd_HHmmss_SSS')));
mkdir(outputRoot);
Filter=string({entries.id})';
Implemented=[entries.implemented]';
Passed=false(numel(entries),1);
Details=strings(numel(entries),1);
for k=1:numel(entries)
    try
        e=allFiltersEntry(Filter(k),false);
        assert(isfolder(e.folder),'Missing filter folder.');
        assert(isfile(fullfile(e.folder,'README.md')),'Missing filter README.');
        if ~e.implemented
            assert(~isfile(e.modelFile),'Placeholder unexpectedly has a model.');
            Details(k)="Documented placeholder";
        else
            assert(isfile(e.modelFile),'Missing model.');
            assert(isfile(fullfile(e.folder,[e.className '.m'])),'Missing class.');
            assert(~isempty(which(['run' e.id])),'Missing run entry point.');
            assert(~isempty(which(['run' e.id 'MonteCarlo'])),'Missing Monte Carlo entry point.');
            assert(~isempty(which(['analyze' e.id])),'Missing analysis entry point.');
            if runSimulations
                destination=fullfile(outputRoot,e.id);
                figuresBefore=findall(groot,'Type','figure');
                allFiltersRun(Filter(k),StopTime=string(2*e.measurementPeriodSeconds+1), ...
                    ResultsFolder=destination,MakePlots=true,Seed=10000);
                assert(isfile(fullfile(destination,'csv',[e.model '_truth.csv'])),'Truth CSV not written.');
                assert(isfile(fullfile(destination,'csv',[e.model '_filtered.csv'])),'Estimate CSV not written.');
                assert(~isempty(dir(fullfile(destination,'plots','*.png'))),'Plots not written.');
                newFigures=setdiff(findall(groot,'Type','figure'),figuresBefore);
                delete(newFigures);
                Details(k)="Short simulation, CSV export, and plots passed";
            else
                Details(k)="File and entry-point checks passed; simulation skipped";
            end
        end
        Passed(k)=true;
    catch exception
        Details(k)=string(exception.message);
    end
end
report=table(Filter,Implemented,Passed,Details);
writetable(report,fullfile(outputRoot,'validation.csv'));
disp(report);
assert(all(Passed),'AllFilters:ValidationFailed','See validation report: %s',outputRoot);
end
