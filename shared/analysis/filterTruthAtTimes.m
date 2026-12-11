function state = filterTruthAtTimes(time, state, target)
% Cubic Hermite position and its derivative. Allow one trailing second
% when a simulation stops between truth samples (as in the EKF analysis).
target=target(:); time=time(:);
assert(all(diff(time)>0),'Truth timestamps must increase.');
assert(all(target>=time(1) & target<=time(end)+1), ...
    'Requested times fall outside truth coverage.');
if isscalar(time)
    state=repmat(state(1,:),numel(target),1); return;
end
i=interp1(time,(1:numel(time))',min(target,time(end)),'previous');
i=min(i,numel(time)-1);
h=time(i+1)-time(i); u=(target-time(i))./h;
p=state(i,1:3); q=state(i+1,1:3);
v=state(i,4:6); w=state(i+1,4:6);
position=(2*u.^3-3*u.^2+1).*p+(u.^3-2*u.^2+u).*h.*v+ ...
    (-2*u.^3+3*u.^2).*q+(u.^3-u.^2).*h.*w;
velocity=((6*u.^2-6*u).*p+(3*u.^2-4*u+1).*h.*v+ ...
    (-6*u.^2+6*u).*q+(3*u.^2-2*u).*h.*w)./h;
state=[position,velocity];
end
