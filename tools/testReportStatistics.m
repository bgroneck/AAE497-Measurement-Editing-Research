function tests=testReportStatistics
% Run: runtests(fullfile(pwd,'tools','testReportStatistics.m'))
tests=functiontests(localfunctions);
end

function setupOnce(tc)
tc.TestData.OldPath=path;
addpath(fileparts(fileparts(mfilename('fullpath'))));
end

function teardownOnce(tc)
path(tc.TestData.OldPath);
end

function testKnownPairedOutcomesAndExports(tc)
root=fixture(tc);
out=fullfile(root,'statistics');
r=runFixture(root,SaveOutputs=true,OutputFolder=out);
verifyEqual(tc,r.LPFContingency.FirstOnlyDiverged,2);
verifyEqual(tc,r.LPFContingency.SecondOnlyDiverged,0);
verifyEqual(tc,r.LPFContingency.BothDiverged,1);
verifyEqual(tc,r.LPFContingency.NeitherDiverged,1);
verifyEqual(tc,r.LPFContingency.ExactMcNemarP,0.5,'AbsTol',1e-12);
verifyEqual(tc,r.LPFTests.First(2),10,'AbsTol',1e-12);
verifyEqual(tc,r.LPFTests.Second(2),7.5,'AbsTol',1e-12);
verifyEqual(tc,r.LPFTests.Difference(2),-2.5,'AbsTol',1e-12);
verifyEqual(tc,r.LPFTests.Pairs(5),1);
verifyEqual(tc,r.LPFTests.Difference(5),1,'AbsTol',1e-12);
verifyEqual(tc,r.LPFTests.PValue(5),1);
verifyTrue(tc,isfile(fullfile(out,'metadata.json')));
verifyTrue(tc,isfile(fullfile(out,'LPFTests.csv')));
verifyTrue(tc,isfile(fullfile(out,'report_statistics.mat')));
verifyTrue(tc,all(strlength(r.Inputs.SHA256)==64));
verifyError(tc,@() runFixture(root,SaveOutputs=true,OutputFolder=out), ...
    'ReportStatistics:OutputExists');
end

function testReproducibleWithoutChangingGlobalRNG(tc)
root=fixture(tc);
before=rng;
a=runFixture(root); b=runFixture(root);
verifyEqual(tc,rng,before);
verifyEqual(tc,a.LPFTests,b.LPFTests);
verifyEqual(tc,a.Metadata.AnalysisSeed,b.Metadata.AnalysisSeed);
end

function testHistoricalCountsAndMismatchProtection(tc)
root=fixture(tc);
file=summaryPath(root,'LPF_PriorMeasEdit');
s=readtable(file); s(:,{'CorrectInclusions','FalsePositiveInclusions', ...
    'CorrectExclusions','FalseNegativeInclusions'})=[]; writetable(s,file);
r=runFixture(root);
verifyEqual(tc,nnz(r.PerTrial.CountSource=="HistoricalComparison"),4);
f=fullfile(root,'comparisons','LPF_PriorMeasEdit_vs_LPF_PostMeasEdit_300run_per_trial.csv');
t=readtable(f,TextType='string'); t.PositionRMSE_m(1)=12345; writetable(t,f);
verifyError(tc,@() runFixture(root),'ReportStatistics:FallbackMismatch');
end

function testDuplicateSeedsRejected(tc)
root=fixture(tc); file=summaryPath(root,'LPF_PostMeasEdit');
s=readtable(file); s=[s;s(1,:)]; writetable(s,file);
verifyError(tc,@() runFixture(root),'ReportStatistics:DuplicateSeed');
end

function testDifferentMeasurementRealizationsRejected(tc)
root=fixture(tc); file=summaryPath(root,'LPF_PostMeasEdit');
s=readtable(file); s.CorrectExclusions(1)=s.CorrectExclusions(1)+1; writetable(s,file);
verifyError(tc,@() runFixture(root),'ReportStatistics:UnmatchedInputs');
end

function testNoDiscordanceAndUndefinedClassRate(tc)
root=fixture(tc);
a=readtable(summaryPath(root,'LPF_PriorMeasEdit'));
for id=["LPF_PriorMeasEdit","LPF_PostMeasEdit"]
    s=a; s.FalsePositiveInclusions(:)=0; s.CorrectExclusions(:)=0;
    writetable(s,summaryPath(root,id));
end
r=runFixture(root);
verifyEqual(tc,r.LPFContingency.ExactMcNemarP,1);
verifyEqual(tc,r.LPFTests.PValue(1),1);
verifyTrue(tc,isnan(r.LPFTests.PValue(2)));
verifyTrue(tc,isnan(r.LPFTests.CILow(2)));
verifyEqual(tc,r.LPFTests.PValue(4),1);
end

function testFailedTrialExcludedAsPair(tc)
root=fixture(tc); file=summaryPath(root,'LPF_PostMeasEdit');
s=readtable(file); s.Success(1)=0; s.PositionRMSE_m(1)=NaN; writetable(s,file);
r=runFixture(root);
verifyEqual(tc,r.Metadata.LPFExcludedFailedPairs,1);
verifyEqual(tc,r.LPFContingency.Pairs,3);
verifyEqual(tc,r.MainSummary.Failed(5),1);
verifyEqual(tc,r.LPFSummary.Failed(2),1);
end

function r=runFixture(root,varargin)
args=struct('DataRoot',string(root),'MainSeeds',(11:14)','LPFSeeds',(11:14)', ...
    'NumPermutations',200,'NumBootstraps',100,'AnalysisSeed',17,'SaveOutputs',false);
for k=1:2:numel(varargin), args.(varargin{k})=varargin{k+1}; end
pairs=namedargs2cell(args);
r=analyzeReportStatistics(pairs{:});
end

function root=fixture(tc)
root=tempname; mkdir(root);
marker=fullfile(root,'report_statistics_fixture.marker');
fid=fopen(marker,'w'); fclose(fid);
tc.addTeardown(@() cleanupFixture(root));
mkdir(fullfile(root,'comparisons'));
ids=["EKF","LPF","EKF_PriorMeasEdit","LPF_PriorMeasEdit","LPF_PostMeasEdit"];
historical=cell(2,1);
for k=1:5
    folder=fileparts(summaryPath(root,ids(k))); mkdir(folder);
    rmse=[2e7;2e7;2e7;1000]; fp=[2;1;1;0]; fn=[5;3;2;0];
    if k==5, rmse=[1000;1000;2e7;2000]; fp=[1;1;1;0]; fn=[3;2;2;0]; end
    t=table((1:4)',(11:14)',ones(4,1),rmse,ones(4,1),rmse*2, ...
        100-fn,fp,10-fp,fn,'VariableNames',{'Run','Seed','Success','PositionRMSE_m', ...
        'VelocityRMSE_mps','MaxPositionError_m','CorrectInclusions', ...
        'FalsePositiveInclusions','CorrectExclusions','FalseNegativeInclusions'});
    writetable(t,summaryPath(root,ids(k)));
    fid=fopen(fullfile(folder,'metadata.json'),'w');
    fprintf(fid,'%s',jsonencode(struct('Filter',ids(k),'StopTimeOverride','86400'))); fclose(fid);
    if k>=4, t.Filter=repmat(ids(k),4,1); historical{k-3}=t; end
end
writetable(vertcat(historical{:}),fullfile(root,'comparisons', ...
    'LPF_PriorMeasEdit_vs_LPF_PostMeasEdit_300run_per_trial.csv'));
end

function file=summaryPath(root,id)
file=fullfile(root,'filters',id,'results','monte_carlo','fixture','summary.csv');
end

function cleanupFixture(root)
resolved=string(char(java.io.File(root).getCanonicalPath()));
tempRoot=string(char(java.io.File(tempdir).getCanonicalPath()));
assert(startsWith(lower(resolved),lower(tempRoot+filesep)) && ...
    isfile(fullfile(resolved,'report_statistics_fixture.marker')), ...
    'Refusing to remove a directory outside this test''s temporary fixture.');
rmdir(resolved,'s');
end
